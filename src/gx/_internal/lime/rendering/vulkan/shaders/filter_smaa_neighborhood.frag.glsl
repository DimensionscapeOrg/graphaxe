#version 450

layout(location = 0) in vec2 v_texCoord;
layout(location = 1) in vec4 v_color;

layout(set = 0, binding = 0) uniform sampler2D u_texture;
layout(set = 0, binding = 2) uniform sampler2D u_secondaryTexture;

layout(set = 0, binding = 1, std140) uniform FilterUniforms
{
	vec4 params0; // texturePma, maskMode, blendTexturePma, reserved
	vec4 params1; // texelStep.xy, reserved, reserved
	vec4 params2;
	vec4 params3;
	vec4 params4;
	vec4 params5;
	vec4 params6;
	vec4 params7;
} u_filter;

layout(location = 0) out vec4 outColor;

vec4 sampleScene(vec2 uv)
{
	vec4 color = texture(u_texture, uv);
	float safeAlpha = max(color.a, 0.0001);
	color.rgb = mix(color.rgb, color.rgb / safeAlpha, u_filter.params0.x);
	return color;
}

void main()
{
	vec2 texelStep = u_filter.params1.xy;
	vec4 center = sampleScene(v_texCoord);
	vec4 weights = texture(u_secondaryTexture, v_texCoord);
	float total = weights.r + weights.g + weights.b + weights.a;
	vec4 outputColor = center * v_color;
	if (total > 0.0001)
	{
		vec4 accum = center;
		if (weights.r > 0.0) accum += sampleScene(v_texCoord - vec2(texelStep.x, 0.0)) * weights.r;
		if (weights.g > 0.0) accum += sampleScene(v_texCoord - vec2(0.0, texelStep.y)) * weights.g;
		if (weights.b > 0.0) accum += sampleScene(v_texCoord + vec2(texelStep.x, 0.0)) * weights.b;
		if (weights.a > 0.0) accum += sampleScene(v_texCoord + vec2(0.0, texelStep.y)) * weights.a;
		outputColor = (accum / (1.0 + total)) * v_color;
	}

	if (u_filter.params0.y > 0.5 && outputColor.a <= 0.001)
	{
		discard;
	}
	outColor = outputColor;
}
