#version 450

layout(location = 0) in vec2 v_texCoord;
layout(location = 1) in vec4 v_color;

layout(set = 0, binding = 0) uniform sampler2D u_texture;

layout(set = 0, binding = 1, std140) uniform FilterUniforms
{
	vec4 params0; // texturePma, maskMode, reserved, reserved
	vec4 params1; // center.xy, time, radius
	vec4 params2; // strength, reserved, reserved, reserved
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
	float radius = u_filter.params1.w;
	float strength = u_filter.params2.x;
	vec2 delta = v_texCoord - center;
	float distanceToCenter = length(delta);
	vec2 direction = distanceToCenter > 0.0001 ? delta / distanceToCenter : vec2(0.0);
	float outerMask = 1.0 - smoothstep(radius * 0.28, radius, distanceToCenter);
	float innerMask = 1.0 - smoothstep(0.0, radius * 0.2, distanceToCenter);
	float ringMask = smoothstep(radius * 0.16, radius * 0.42, distanceToCenter)
		* (1.0 - smoothstep(radius * 0.42, radius * 0.88, distanceToCenter));
	float swirl = sin(distanceToCenter * 52.0 - time * 3.1) * 0.0018 * strength * ringMask;
	float lens = outerMask * outerMask * (0.016 + ringMask * 0.01) * strength;
	vec2 tangential = vec2(-direction.y, direction.x) * swirl;
	vec2 warpedUv = v_texCoord - direction * lens + tangential;
	float chroma = 0.0018 * outerMask * strength;
	vec4 baseColor = sampleScene(warpedUv);
	vec3 displaced;
	displaced.r = sampleScene(warpedUv - direction * chroma).r;
	displaced.g = baseColor.g;
	displaced.b = sampleScene(warpedUv + direction * chroma).b;
	float halo = ringMask * (0.08 + 0.04 * sin(time * 2.1 - distanceToCenter * 26.0));
	vec3 finalColor = displaced + vec3(0.08, 0.16, 0.24) * halo * strength;
	finalColor *= 1.0 - innerMask * 0.92;
	vec4 outputColor = vec4(clamp(finalColor, 0.0, 1.0), baseColor.a) * v_color;
	if (u_filter.params0.y > 0.5 && outputColor.a <= 0.001)
	{
		discard;
	}
	outColor = outputColor;
}
