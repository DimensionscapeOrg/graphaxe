#version 450

layout(location = 0) in vec2 v_texCoord;
layout(location = 1) in vec4 v_color;

layout(set = 0, binding = 0) uniform sampler2D u_texture;

layout(set = 0, binding = 1, std140) uniform ShaderMaterialUniforms
{
	vec4 u_graphaxeCore; // texturePma, vertexColorPma, maskMode, reserved
	float u_time;
	float u_strength;
	vec4 u_waveA;
	vec4 u_waveB;
	vec4 u_originA;
	vec4 u_originB;
};

layout(location = 0) out vec4 outColor;

vec4 graphaxeSamplePrimaryTexture(vec2 uv, float textureIndex)
{
	vec4 texColor = texture(u_texture, uv);
	texColor.rgb = mix(texColor.rgb * texColor.a, texColor.rgb, u_graphaxeCore.x);
	return texColor;
}

vec2 radialWave(vec2 uv, vec4 source, vec4 originData)
{
	vec2 delta = uv - originData.xy;
	delta.x *= originData.z;
	float distanceFromOrigin = length(delta);
	if (distanceFromOrigin <= 0.0001)
	{
		return vec2(0.0, 0.0);
	}

	vec2 direction = delta / distanceFromOrigin;
	float radialDistance = distanceFromOrigin * source.y;
	float phase = radialDistance + u_time * source.w;
	float wave = sin(phase);
	vec2 offset = direction * (wave * source.x);

	if (originData.w > 0.0)
	{
		float attenuation = clamp(originData.w * u_time - radialDistance, 0.0, 1.0);
		offset *= attenuation;
	}

	return offset;
}

void main()
{
	vec4 sampledColor = graphaxeSamplePrimaryTexture(v_texCoord, 0.0);
	vec4 vertexColor = v_color;
	vertexColor.rgb = mix(vertexColor.rgb * vertexColor.a, vertexColor.rgb, u_graphaxeCore.y);
	vec2 offset = (radialWave(v_texCoord, u_waveA, u_originA) + radialWave(v_texCoord, u_waveB, u_originB)) * u_strength;
	vec2 displacedUv = clamp(v_texCoord + offset, vec2(0.001, 0.001), vec2(0.999, 0.999));
	vec4 color = graphaxeSamplePrimaryTexture(displacedUv, 0.0);
	vec4 outputColor = color * vertexColor;
	if (u_graphaxeCore.z > 0.5 && outputColor.a <= 0.001)
	{
		discard;
	}
	outColor = outputColor;
}
