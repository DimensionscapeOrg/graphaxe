#version 450

layout(location = 0) in vec2 v_texCoord;
layout(location = 1) in vec4 v_color;

layout(set = 0, binding = 0) uniform sampler2D u_texture;

layout(set = 0, binding = 1, std140) uniform FilterUniforms
{
	vec4 params0; // texturePma, maskMode, reserved, reserved
	vec4 params1; // offset1.xy, offset2.xy
	vec4 params2; // weights.xyz, reserved
	vec4 params3;
	vec4 params4;
	vec4 params5;
	vec4 params6;
	vec4 params7;
} u_filter;

layout(location = 0) out vec4 outColor;

vec4 sampleColor(vec2 uv)
{
	vec4 texelColor = texture(u_texture, uv);
	texelColor.rgb = mix(texelColor.rgb * texelColor.a, texelColor.rgb, u_filter.params0.x);
	return texelColor;
}

void main()
{
	vec2 offset1 = u_filter.params1.xy;
	vec2 offset2 = u_filter.params1.zw;
	vec3 weights = u_filter.params2.xyz;
	vec4 color = sampleColor(v_texCoord) * weights.x;
	color += sampleColor(v_texCoord + offset1) * weights.y;
	color += sampleColor(v_texCoord - offset1) * weights.y;
	color += sampleColor(v_texCoord + offset2) * weights.z;
	color += sampleColor(v_texCoord - offset2) * weights.z;
	vec4 outputColor = clamp(color * v_color, 0.0, 1.0);
	if (u_filter.params0.y > 0.5 && outputColor.a <= 0.001)
	{
		discard;
	}
	outColor = outputColor;
}
