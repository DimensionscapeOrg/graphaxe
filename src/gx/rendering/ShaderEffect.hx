package gx.rendering;

import haxe.io.Bytes;

/**
 * Programmable shader effect descriptor used by {@link ShaderMaterial}.
 */
@:autoBuild(gx.rendering.macros.VulkanShaderEffectMacro.build())
class ShaderEffect
{
	private static var nextAutoId:Int = 0;

	/** Stable key used to cache compiled shader programs. */
	public var programKey(default, null):String;

	/**
	 * Creates a shader effect.
	 *
	 * @param programKey Optional stable cache key. When omitted, Graphaxe creates a unique key.
	 */
	public function new(?programKey:String)
	{
		if (programKey == null || programKey.length == 0)
		{
			nextAutoId++;
			programKey = "gx.rendering.ShaderEffect#" + nextAutoId;
		}

		this.programKey = programKey;
	}

	/**
	 * Returns the fragment helper source for the effect.
	 *
	 * Override this in subclasses to provide custom shader behavior. Graphaxe uses
	 * this GLSL as the single authoring source for GL, WebGL, and Vulkan. Vulkan
	 * support is generated at build time when the source is static and a
	 * GLSL-to-SPIR-V compiler is available.
	 */
	public function getFragmentSource():String
	{
		return DEFAULT_FRAGMENT_SOURCE;
	}

	/**
	 * Returns optional custom vertex shader source.
	 *
	 * Returning `null` uses Graphaxe's default vertex path.
	 */
	public function getVertexSource():Null<String>
	{
		return null;
	}

	/**
	 * Returns an optional precompiled Vulkan shader artifact for this effect.
	 *
	 * Most effects should not override this. Static GLSL returned by
	 * {@link getFragmentSource} is compiled into an artifact by Graphaxe's build
	 * macro when Vulkan shader compilation is available. Advanced users can
	 * override this or register with {@link VulkanShaderRegistry} to supply
	 * precompiled SPIR-V explicitly.
	 */
	public function getVulkanShaderArtifact():VulkanShaderArtifact
	{
		return VulkanShaderRegistry.get(programKey);
	}

	/**
	 * Convenience helper for effects that embed SPIR-V bytes directly.
	 */
	public static inline function decodeVulkanSpirvBase64(encoded:String):Bytes
	{
		return haxe.crypto.Base64.decode(encoded);
	}

	private static inline var DEFAULT_FRAGMENT_SOURCE:String = "
vec4 graphaxeEffectFragment(vec2 texCoord, vec4 vertexColor, vec4 sampledColor, float textureIndex) {
	return sampledColor * vertexColor;
}";
}
