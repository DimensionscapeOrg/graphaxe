package gx.rendering;

import haxe.ds.StringMap;

/**
 * Registry for build-time Vulkan shader artifacts used by ShaderMaterial.
 */
class VulkanShaderRegistry
{
	private static var artifacts:StringMap<VulkanShaderArtifact> = new StringMap();

	public static function register(programKey:String, artifact:VulkanShaderArtifact):Void
	{
		if (programKey == null || programKey.length == 0 || artifact == null) return;
		artifacts.set(programKey, artifact);
	}

	public static function get(programKey:String):VulkanShaderArtifact
	{
		return programKey != null ? artifacts.get(programKey) : null;
	}

	public static function clear(programKey:String):Void
	{
		if (programKey != null) artifacts.remove(programKey);
	}
}
