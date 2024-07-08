#version 450

layout(location = 0) in vec2 a_positionUnit;
layout(location = 1) in vec2 a_texCoordUnit;
layout(location = 2) in vec4 a_particleBasis;
layout(location = 3) in vec4 a_particleTranslateSelector;
layout(location = 4) in vec4 a_particleLocalRect;
layout(location = 5) in vec4 a_particleUvRect;
layout(location = 6) in vec4 a_particleColor;

layout(push_constant) uniform ParticlePushConstants
{
	vec4 viewport; // width, height, reserved, reserved
	vec4 params;   // texturePma, maskMode, activeTextureCount/layerCount, singleVFlip
	vec4 pma0;     // texture PMA for slots 0..3
	vec4 pma1;     // texture PMA for slots 4..7
	vec4 vflip0;   // render-target V flip for slots 0..3
	vec4 vflip1;   // render-target V flip for slots 4..7
} u_particle;

layout(location = 0) out vec2 v_texCoord;
layout(location = 1) out vec4 v_color;
layout(location = 2) flat out int v_textureIndex;
layout(location = 3) flat out int v_textureLayer;

float textureVFlipForIndex(int index)
{
	if (index == 0) return u_particle.vflip0.x;
	if (index == 1) return u_particle.vflip0.y;
	if (index == 2) return u_particle.vflip0.z;
	if (index == 3) return u_particle.vflip0.w;
	if (index == 4) return u_particle.vflip1.x;
	if (index == 5) return u_particle.vflip1.y;
	if (index == 6) return u_particle.vflip1.z;
	return u_particle.vflip1.w;
}

void main()
{
	vec2 localPosition = a_particleLocalRect.xy + a_positionUnit * a_particleLocalRect.zw;
	float stageX = a_particleBasis.x * localPosition.x + a_particleBasis.z * localPosition.y + a_particleTranslateSelector.x;
	float stageY = a_particleBasis.y * localPosition.x + a_particleBasis.w * localPosition.y + a_particleTranslateSelector.y;
	float ndcX = u_particle.viewport.x != 0.0 ? (stageX / u_particle.viewport.x) * 2.0 - 1.0 : 0.0;
	float ndcY = u_particle.viewport.y != 0.0 ? 1.0 - (stageY / u_particle.viewport.y) * 2.0 : 0.0;

	v_textureIndex = int(a_particleTranslateSelector.z + 0.5);
	v_textureLayer = int(a_particleTranslateSelector.w + 0.5);
	v_texCoord = a_particleUvRect.xy + a_texCoordUnit * a_particleUvRect.zw;

	int activeTextureCount = int(u_particle.params.z + 0.5);
	float vFlip = activeTextureCount > 1 ? textureVFlipForIndex(clamp(v_textureIndex, 0, activeTextureCount - 1)) : u_particle.params.w;
	if (vFlip > 0.5)
	{
		v_texCoord.y = 1.0 - v_texCoord.y;
	}

	v_color = a_particleColor;
	gl_Position = vec4(ndcX, ndcY, 0.0, 1.0);
}
