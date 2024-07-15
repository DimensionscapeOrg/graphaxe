#version 450

layout(location = 0) in vec2 v_texCoord;
layout(location = 1) in vec4 v_color;

layout(set = 0, binding = 0) uniform sampler2D u_textureY;
layout(set = 0, binding = 1) uniform sampler2D u_textureUV;

layout(push_constant) uniform VideoPushConstants
{
	vec4 params; // reserved, maskMode, reserved, reserved
} u_video;

layout(location = 0) out vec4 outColor;

void main()
{
	float sampleY = texture(u_textureY, v_texCoord).r;
	vec2 sampleUV = texture(u_textureUV, v_texCoord).rg;
	float y = clamp((sampleY * 255.0 - 16.0) / 219.0, 0.0, 1.0);
	float u = (sampleUV.r * 255.0 - 128.0) / 224.0;
	float v = (sampleUV.g * 255.0 - 128.0) / 224.0;
	float r = y + 1.5748 * v;
	float g = y - 0.1873 * u - 0.4681 * v;
	float b = y + 1.8556 * u;
	vec4 outputColor = vec4(r, g, b, 1.0) * v_color;
	if (u_video.params.y > 0.5 && outputColor.a <= 0.001)
	{
		discard;
	}
	outColor = outputColor;
}
