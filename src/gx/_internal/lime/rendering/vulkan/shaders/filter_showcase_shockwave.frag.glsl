#version 450

layout(location = 0) in vec2 v_texCoord;
layout(location = 1) in vec4 v_color;

layout(set = 0, binding = 0) uniform sampler2D u_texture;

layout(set = 0, binding = 1, std140) uniform FilterUniforms
{
	vec4 params0; // texturePma, maskMode, reserved, reserved
	vec4 params1; // center.xy, radius, width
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
	float radius = u_filter.params1.z;
	float width = u_filter.params1.w;
	float strength = u_filter.params2.x;
	vec2 delta = v_texCoord - center;
	float distanceToCenter = length(delta);
	vec2 direction = distanceToCenter > 0.0001 ? delta / distanceToCenter : vec2(0.0);
	float halfWidth = max(width * 0.5, 0.0001);
	float ring = 1.0 - smoothstep(0.0, halfWidth, abs(distanceToCenter - radius));
	float falloff = 1.0 - smoothstep(0.0, 1.0, radius + halfWidth);
	float displacement = ring * falloff * strength;
	vec4 baseColor = sampleScene(v_texCoord + direction * displacement);
	float highlight = ring * 0.18 * strength;
	baseColor.rgb += vec3(0.16, 0.24, 0.28) * highlight;
	vec4 outputColor = vec4(clamp(baseColor.rgb, 0.0, 1.0), baseColor.a) * v_color;
	if (u_filter.params0.y > 0.5 && outputColor.a <= 0.001)
	{
		discard;
	}
	outColor = outputColor;
}
