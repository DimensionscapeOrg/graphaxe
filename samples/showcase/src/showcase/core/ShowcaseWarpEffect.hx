package showcase.core;

import gx.rendering.ShaderEffect;

@:graphaxeVulkanFragment("showcase/core/vulkan/shaders/showcase_warp.frag.spv.b64")
class ShowcaseWarpEffect extends ShaderEffect
{
	public function new(key:String)
	{
		super(key);
	}

	public override function getFragmentSource():String
	{
		return "
uniform float u_time;
uniform float u_intensity;

vec4 graphaxeEffectFragment(vec2 texCoord, vec4 vertexColor, vec4 sampledColor, float textureIndex) {
	float wave = sin((texCoord.y * 18.0) + u_time * 2.4) * 0.012 * u_intensity;
	float band = 0.92 + sin((texCoord.y * 160.0) + u_time * 7.0) * 0.08 * u_intensity;
            vec4 color = graphaxeSamplePrimaryTexture(texCoord + vec2(wave, 0.0), textureIndex);
	color.rgb *= band;
	return color * vertexColor;
}";
	}
}
