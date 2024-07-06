#version 450

layout(location = 0) in vec2 v_texCoord;
layout(location = 1) in vec4 v_color;

layout(set = 0, binding = 0) uniform sampler2D u_texture;

layout(set = 0, binding = 1, std140) uniform ColorMatrixUniforms
{
	vec4 row0;
	vec4 row1;
	vec4 row2;
	vec4 row3;
	vec4 offset;
	vec4 params; // texturePma, reserved, reserved, reserved
} u_filter;

layout(location = 0) out vec4 outColor;

void main()
{
	vec4 texColor = texture(u_texture, v_texCoord);
	float safeAlpha = max(texColor.a, 0.0001);
	texColor.rgb = mix(texColor.rgb, texColor.rgb / safeAlpha, u_filter.params.x);
	vec4 color = texColor;
	vec4 result = clamp(vec4(
		dot(color, u_filter.row0),
		dot(color, u_filter.row1),
		dot(color, u_filter.row2),
		dot(color, u_filter.row3)
	) + u_filter.offset, 0.0, 1.0);
	result.rgb = mix(result.rgb, result.rgb * result.a, u_filter.params.x);
	vec4 outputColor = result * v_color;
	if (outputColor.a <= 0.001)
	{
		discard;
	}
	outColor = outputColor;
}
