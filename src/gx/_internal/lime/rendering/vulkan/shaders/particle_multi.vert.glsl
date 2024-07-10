#version 450

layout(location = 0) in vec2 a_positionUnit;
layout(location = 1) in vec2 a_texCoordUnit;
layout(location = 2) in vec4 a_particleBasis;
layout(location = 3) in vec4 a_particleTranslateSelector;
layout(location = 4) in vec4 a_particleLocalRect;
layout(location = 5) in vec4 a_particleUvRect;
layout(location = 6) in vec4 a_particleColor;

// Multi-sampler particle vertex shader. Its push-constant block is byte-identical
// to particle_multi.frag (and to what the CPU writes), so the single buffer pushed
// to both stages carries the same semantic in every byte range. The previous reuse
// of particle.vert here declared bytes 64-95 as vflip0/vflip1 while the fragment and
// CPU writer use them for pma2/pma3 (slots 8..15), which aliased PMA data onto the
// V-flip and flipped particle UVs.
layout(push_constant) uniform ParticlePushConstants
{
	vec4 viewport; // width, height, reserved, reserved
	vec4 params;   // texturePma, maskMode, activeTextureCount/layerCount, batchVFlip
	vec4 pma0;     // texture PMA for slots 0..3   (unused by vertex; byte-matches the fragment)
	vec4 pma1;     // texture PMA for slots 4..7   (unused by vertex)
	vec4 pma2;     // texture PMA for slots 8..11  (unused by vertex)
	vec4 pma3;     // texture PMA for slots 12..15 (unused by vertex)
} u_particle;

layout(location = 0) out vec2 v_texCoord;
layout(location = 1) out vec4 v_color;
layout(location = 2) flat out int v_textureIndex;
layout(location = 3) flat out int v_textureLayer;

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

	// Multi-sampler particle batches use a single batch-wide render-target V-flip
	// (params.w, the CPU-provided slot-0 flip). Per-slot V-flip was never written by
	// the CPU for this pipeline, so reading bytes 64-95 as V-flip read PMA data.
	float vFlip = u_particle.params.w;
	if (vFlip > 0.5)
	{
		v_texCoord.y = 1.0 - v_texCoord.y;
	}

	v_color = a_particleColor;
	gl_Position = vec4(ndcX, ndcY, 0.0, 1.0);
}
