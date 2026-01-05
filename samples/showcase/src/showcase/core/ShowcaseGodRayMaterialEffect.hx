package showcase.core;

import gx.rendering.ShaderEffect;

@:graphaxeVulkanFragment("showcase/core/vulkan/shaders/showcase_godray.frag.spv.b64")
@:graphaxeVulkanVertex("showcase/core/vulkan/shaders/showcase_godray.vert.spv.b64")
@:graphaxeVulkanUsesDefaultVertex(false)
class ShowcaseGodRayMaterialEffect extends ShaderEffect
{
	public function new(key:String)
	{
		super(key);
	}

	public override function getVertexSource():String
	{
		return "
varying vec3 v_settings;

void graphaxeEffectVertex(inout vec2 position, inout vec2 texCoord, inout vec4 color, inout float textureIndex) {
	v_settings = a_settings;
}";
	}

	public override function getFragmentSource():String
	{
		return "
varying vec3 v_settings;

vec4 graphaxeEffectFragment(vec2 texCoord, vec4 vertexColor, vec4 sampledColor, float textureIndex) {
	float v = v_settings.x;
	float u = texCoord.x / max(0.02, 1.0 + texCoord.y * v_settings.y);
	float intensity = graphaxeSamplePrimaryTexture(vec2(u, v), textureIndex).r;
	intensity = max(0.0, (1.0 - v_settings.z) + intensity * v_settings.z);
	vec3 tint = vertexColor.a > 0.0001 ? vertexColor.rgb / vertexColor.a : vec3(0.0);
	float alpha = intensity * vertexColor.a;
	vec3 rgb = tint * intensity;
	rgb *= alpha;
	return vec4(rgb, alpha);
}";
	}
}
