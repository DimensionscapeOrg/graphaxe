#version 450

layout(location = 0) in vec2 v_texCoord;
layout(location = 1) in vec4 v_color;

layout(set = 0, binding = 0) uniform sampler2D u_texture;

layout(set = 0, binding = 1, std140) uniform FilterUniforms
{
	vec4 params0; // texturePma, maskMode, reserved, reserved
	vec4 params1; // center.xy, time, strength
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
	vec4 color = texture(u_texture, clamp(uv, vec2(0.0), vec2(1.0)));
	color.rgb = mix(color.rgb * color.a, color.rgb, u_filter.params0.x);
	return color;
}

void main()
{
	vec2 center = u_filter.params1.xy;
	float time = u_filter.params1.z;
	float strength = u_filter.params1.w;
	vec4 baseColor = sampleScene(v_texCoord);
	vec2 delta = v_texCoord - center;
	float distanceToCenter = length(delta);
	vec2 stepUv = delta * (0.11 * strength / 6.0);
	vec2 sampleUv = v_texCoord;
	vec3 rays = vec3(0.0);
	float illumination = 0.95;
	for (int index = 0; index < 6; index++)
	{
		sampleUv -= stepUv;
		vec4 tap = sampleScene(sampleUv);
		float radialMask = 1.0 - smoothstep(0.05, 0.78, length(sampleUv - center));
		rays += tap.rgb * tap.a * illumination * radialMask;
		illumination *= 0.76;
	}
	float shimmer = 0.8 + sin(time * 3.1 + distanceToCenter * 22.0) * 0.2;
	vec3 tint = mix(vec3(1.0, 0.62, 0.28), vec3(0.44, 0.94, 1.0), clamp(distanceToCenter * 1.2, 0.0, 1.0));
	rays *= 0.16 * strength * shimmer * (1.0 - smoothstep(0.12, 0.86, distanceToCenter));
	vec3 finalColor = baseColor.rgb + rays * tint;
	vec4 outputColor = vec4(clamp(finalColor, 0.0, 1.0), baseColor.a) * v_color;
	if (u_filter.params0.y > 0.5 && outputColor.a <= 0.001)
	{
		discard;
	}
	outColor = outputColor;
}
