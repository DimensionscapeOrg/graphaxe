package showcase.core;

import gx.rendering.ShaderEffect;

@:graphaxeVulkanFragment("showcase/core/vulkan/shaders/showcase_water_wave.frag.spv.b64")
class ShowcaseWaterWaveEffect extends ShaderEffect
{
	public function new(key:String)
	{
		super(key);
	}

	public override function getFragmentSource():String
	{
		return "
uniform float u_time;
uniform float u_strength;
uniform vec4 u_waveA;
uniform vec4 u_waveB;
uniform vec4 u_originA;
uniform vec4 u_originB;

vec2 radialWave(vec2 uv, vec4 source, vec4 originData) {
	vec2 delta = uv - originData.xy;
	delta.x *= originData.z;
	float distanceFromOrigin = length(delta);
	if (distanceFromOrigin <= 0.0001) {
		return vec2(0.0, 0.0);
	}

	vec2 direction = delta / distanceFromOrigin;
	float radialDistance = distanceFromOrigin * source.y;
	float phase = radialDistance + u_time * source.w;
	float wave = sin(phase);
	vec2 offset = direction * (wave * source.x);

	if (originData.w > 0.0) {
		float attenuation = clamp(originData.w * u_time - radialDistance, 0.0, 1.0);
		offset *= attenuation;
	}

	return offset;
}

vec4 graphaxeEffectFragment(vec2 texCoord, vec4 vertexColor, vec4 sampledColor, float textureIndex) {
	vec2 offset = (radialWave(texCoord, u_waveA, u_originA) + radialWave(texCoord, u_waveB, u_originB)) * u_strength;
	vec2 displacedUv = clamp(texCoord + offset, vec2(0.001, 0.001), vec2(0.999, 0.999));
	vec4 color = graphaxeSamplePrimaryTexture(displacedUv, textureIndex);
	return color * vertexColor;
}";
	}
}
