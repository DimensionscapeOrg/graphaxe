#version 450

layout(location = 0) in vec2 v_texCoord;
layout(location = 1) in vec4 v_color;
layout(location = 2) flat in int v_textureIndex;

layout(set = 0, binding = 0) uniform sampler2D u_texture0;
layout(set = 0, binding = 1) uniform sampler2D u_texture1;
layout(set = 0, binding = 2) uniform sampler2D u_texture2;
layout(set = 0, binding = 3) uniform sampler2D u_texture3;
layout(set = 0, binding = 4) uniform sampler2D u_texture4;
layout(set = 0, binding = 5) uniform sampler2D u_texture5;
layout(set = 0, binding = 6) uniform sampler2D u_texture6;
layout(set = 0, binding = 7) uniform sampler2D u_texture7;
layout(set = 0, binding = 8) uniform sampler2D u_texture8;
layout(set = 0, binding = 9) uniform sampler2D u_texture9;
layout(set = 0, binding = 10) uniform sampler2D u_texture10;
layout(set = 0, binding = 11) uniform sampler2D u_texture11;
layout(set = 0, binding = 12) uniform sampler2D u_texture12;
layout(set = 0, binding = 13) uniform sampler2D u_texture13;
layout(set = 0, binding = 14) uniform sampler2D u_texture14;
layout(set = 0, binding = 15) uniform sampler2D u_texture15;

layout(push_constant) uniform ParticlePushConstants
{
	vec4 viewport; // width, height, reserved, reserved
	vec4 params;   // texturePma, maskMode, activeTextureCount/layerCount, singleVFlip
	vec4 pma0;     // texture PMA for slots 0..3
	vec4 pma1;     // texture PMA for slots 4..7
	vec4 pma2;     // texture PMA for slots 8..11
	vec4 pma3;     // texture PMA for slots 12..15
} u_particle;

layout(location = 0) out vec4 outColor;

float texturePmaForIndex(int index)
{
	if (index == 0) return u_particle.pma0.x;
	if (index == 1) return u_particle.pma0.y;
	if (index == 2) return u_particle.pma0.z;
	if (index == 3) return u_particle.pma0.w;
	if (index == 4) return u_particle.pma1.x;
	if (index == 5) return u_particle.pma1.y;
	if (index == 6) return u_particle.pma1.z;
	if (index == 7) return u_particle.pma1.w;
	if (index == 8) return u_particle.pma2.x;
	if (index == 9) return u_particle.pma2.y;
	if (index == 10) return u_particle.pma2.z;
	if (index == 11) return u_particle.pma2.w;
	if (index == 12) return u_particle.pma3.x;
	if (index == 13) return u_particle.pma3.y;
	if (index == 14) return u_particle.pma3.z;
	return u_particle.pma3.w;
}

vec4 sampleTexture(int index, vec2 uv)
{
	if (index == 0) return texture(u_texture0, uv);
	if (index == 1) return texture(u_texture1, uv);
	if (index == 2) return texture(u_texture2, uv);
	if (index == 3) return texture(u_texture3, uv);
	if (index == 4) return texture(u_texture4, uv);
	if (index == 5) return texture(u_texture5, uv);
	if (index == 6) return texture(u_texture6, uv);
	if (index == 7) return texture(u_texture7, uv);
	if (index == 8) return texture(u_texture8, uv);
	if (index == 9) return texture(u_texture9, uv);
	if (index == 10) return texture(u_texture10, uv);
	if (index == 11) return texture(u_texture11, uv);
	if (index == 12) return texture(u_texture12, uv);
	if (index == 13) return texture(u_texture13, uv);
	if (index == 14) return texture(u_texture14, uv);
	return texture(u_texture15, uv);
}

void main()
{
	int activeTextureCount = max(int(u_particle.params.z + 0.5), 1);
	int textureIndex = clamp(v_textureIndex, 0, activeTextureCount - 1);
	vec4 texColor = sampleTexture(textureIndex, v_texCoord);
	texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, texturePmaForIndex(textureIndex));
	vec4 outputColor = texColor * v_color;
	if (u_particle.params.y > 0.5 && outputColor.a <= 0.001)
	{
		discard;
	}
	outColor = outputColor;
}
