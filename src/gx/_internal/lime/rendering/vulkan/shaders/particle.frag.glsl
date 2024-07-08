#version 450

layout(location = 0) in vec2 v_texCoord;
layout(location = 1) in vec4 v_color;

layout(set = 0, binding = 0) uniform sampler2D u_texture;

layout(push_constant) uniform ParticlePushConstants
{
	vec4 viewport; // width, height, reserved, reserved
	vec4 params;   // texturePma, maskMode, activeTextureCount/layerCount, singleVFlip
	vec4 pma0;
	vec4 pma1;
	vec4 vflip0;
	vec4 vflip1;
} u_particle;

layout(location = 0) out vec4 outColor;

void main()
{
	vec4 texColor = texture(u_texture, v_texCoord);
	texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, u_particle.params.x);
	vec4 outputColor = texColor * v_color;
	if (u_particle.params.y > 0.5 && outputColor.a <= 0.001)
	{
		discard;
	}
	outColor = outputColor;
}
