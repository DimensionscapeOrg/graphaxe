#version 450

layout(location = 0) in vec2 v_texCoord;
layout(location = 1) in vec4 v_color;

layout(set = 0, binding = 0) uniform sampler2D u_texture;
layout(set = 0, binding = 2) uniform sampler2D u_secondaryTexture;

layout(set = 0, binding = 1, std140) uniform FilterUniforms
{
	vec4 params0; // texturePma, maskMode, secondaryTexturePma, reserved
	vec4 params1;
	vec4 params2; // glowColor.rgb, glowAlpha
	vec4 params3; // glowStrength, reserved, reserved, reserved
	vec4 params4;
	vec4 params5;
	vec4 params6;
	vec4 params7;
} u_filter;

layout(location = 0) out vec4 outColor;

vec4 sampleColor(sampler2D image, vec2 uv, float texturePma)
{
	vec4 texelColor = texture(image, uv);
	texelColor.rgb = mix(texelColor.rgb * texelColor.a, texelColor.rgb, texturePma);
	return texelColor;
}

void main()
{
	vec4 glowSample = sampleColor(u_texture, v_texCoord, u_filter.params0.x);
	vec4 baseSample = sampleColor(u_secondaryTexture, v_texCoord, u_filter.params0.z);
	float glowAlphaValue = clamp(glowSample.a * u_filter.params2.w * u_filter.params3.x, 0.0, 1.0);
	vec4 glow = vec4(u_filter.params2.rgb * glowAlphaValue, glowAlphaValue);
	vec4 outputColor = clamp((baseSample + glow * (1.0 - baseSample.a)) * v_color, 0.0, 1.0);
	if (u_filter.params0.y > 0.5 && outputColor.a <= 0.001)
	{
		discard;
	}
	outColor = outputColor;
}
