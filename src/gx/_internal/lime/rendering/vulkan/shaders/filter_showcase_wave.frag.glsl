#version 450

layout(location = 0) in vec2 v_texCoord;
layout(location = 1) in vec4 v_color;

layout(set = 0, binding = 0) uniform sampler2D u_texture;

layout(set = 0, binding = 1, std140) uniform FilterUniforms
{
	vec4 params0; // texturePma, maskMode, reserved, reserved
	vec4 params1; // time, strength, reserved, reserved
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
	vec4 color = texture(u_texture, clamp(uv, vec2(0.001), vec2(0.999)));
	color.rgb = mix(color.rgb * color.a, color.rgb, u_filter.params0.x);
	return color;
}

void main()
{
	vec2 uv = v_texCoord;
	float time = u_filter.params1.x;
	float strength = u_filter.params1.y;
	float surfaceMask = smoothstep(0.12, 0.92, uv.y);
	float swellA = sin(uv.y * 10.0 - time * 1.6 + sin(uv.x * 4.2 + time * 0.55) * 1.1);
	float swellB = sin(uv.y * 18.0 + time * 1.1 + uv.x * 6.8);
	float swellC = sin(uv.x * 8.0 - time * 0.8 + sin(uv.y * 7.0 - time * 0.45) * 0.9);
	vec2 displacement = vec2(
		(swellA * 0.55 + swellB * 0.3 + swellC * 0.15) * 0.010,
		(swellC * 0.6 + swellB * 0.4) * 0.004
	) * strength * surfaceMask;
	vec4 baseColor = sampleScene(uv + displacement);
	float crest = max(0.0, swellA * 0.55 + swellB * 0.45);
	float shimmer = max(0.0, sin(uv.x * 22.0 + time * 1.7 + swellC * 2.0));
	baseColor.rgb += vec3(0.04, 0.10, 0.14) * crest * 0.10 * strength * surfaceMask;
	baseColor.rgb += vec3(0.10, 0.22, 0.26) * shimmer * 0.05 * strength * surfaceMask;
	vec4 outputColor = vec4(clamp(baseColor.rgb, 0.0, 1.0), baseColor.a) * v_color;
	if (u_filter.params0.y > 0.5 && outputColor.a <= 0.001)
	{
		discard;
	}
	outColor = outputColor;
}
