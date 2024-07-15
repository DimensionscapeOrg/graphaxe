#version 450

layout(location = 0) in vec2 v_texCoord;
layout(location = 1) in vec4 v_color;

layout(set = 0, binding = 0) uniform sampler2D u_texture;

layout(push_constant) uniform QuadPushConstants
{
	vec4 params; // texturePma, maskMode, reserved, reserved
} u_quad;

layout(location = 0) out vec4 outColor;

void main()
{
	vec4 texColor = texture(u_texture, v_texCoord);
	texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, u_quad.params.x);
	vec4 outputColor = texColor * v_color;
	if (u_quad.params.y > 0.5 && outputColor.a <= 0.001)
	{
		discard;
	}
	outColor = outputColor;
}
