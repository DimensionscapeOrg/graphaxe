package support;

/** An effect whose shader is one string, which is compiled for Vulkan as the class is. */
class NamedEffect extends gx.rendering.ShaderEffect {
	public function new()
		super();

	override public function getFragmentSource():String
		return "vec4 graphaxeEffectFragment(vec2 texCoord, vec4 vertexColor, vec4 sampledColor, float textureIndex) { return sampledColor; }";
}
