#version 450

layout(location = 0) in vec2 v_texCoord;
layout(location = 1) in vec4 v_color;
layout(location = 2) flat in int v_textureLayer;

layout(set = 0, binding = 0) uniform sampler2DArray u_textureArray;

layout(push_constant) uniform TextureArrayPushConstants
{
	vec4 params; // texturePma, maskMode, layerCount, reserved
} u_array;

layout(location = 0) out vec4 outColor;

void main()
{
	int layerCount = max(int(u_array.params.z + 0.5), 1);
	int layer = clamp(v_textureLayer, 0, layerCount - 1);
	vec4 texColor = texture(u_textureArray, vec3(v_texCoord, float(layer)));
	texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, u_array.params.x);
	vec4 outputColor = texColor * v_color;
	if (u_array.params.y > 0.5 && outputColor.a <= 0.001)
	{
		discard;
	}
	outColor = outputColor;
}
