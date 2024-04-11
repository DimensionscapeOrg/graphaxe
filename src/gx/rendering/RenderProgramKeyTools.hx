package gx.rendering;

import gx.filters.FragmentFilter;

/**
 * Shared cache-key helpers for backend program and pipeline lookup.
 *
 * Keeping these keys centralized lets GL and Vulkan agree on the same shader
 * identity without duplicating string assembly in each backend.
 */
@:dox(hide)
class RenderProgramKeyTools
{
	public static function getDistanceFieldProgramKey(mode:TextureBatchMode, distanceMode:String, multiChannel:Bool, textureCount:Int, arrayShaderFlavor:Int):String
	{
		var resolvedTextureCount = textureCount < 1 ? 1 : textureCount;
		return Std.string(mode) + ":" + distanceMode + ":" + (multiChannel ? "1" : "0") + ":" + resolvedTextureCount + ":" + arrayShaderFlavor;
	}

	public static function getShaderMaterialProgramKey(mode:TextureBatchMode, effect:ShaderEffect, format:VertexDataFormat, primaryTextureCount:Int,
			reservedTextureSlots:Int, arrayShaderFlavor:Int):String
	{
		var resolvedEffect = effect != null ? effect : new ShaderEffect("gx.rendering.ShaderMaterial.default");
		var resolvedFormat = format != null ? format : VertexDataFormat.STANDARD;
		var resolvedPrimaryTextureCount = primaryTextureCount < 1 ? 1 : primaryTextureCount;
		var hasVertexHook = resolvedEffect.getVertexSource() != null;
		return Std.string(mode) + ":" + resolvedEffect.programKey + ":" + resolvedFormat.signature + ":" + (hasVertexHook ? "1" : "0") + ":"
			+ resolvedPrimaryTextureCount + ":" + reservedTextureSlots + ":" + arrayShaderFlavor;
	}

	public static function getFilterProgramKey(filter:FragmentFilter):String
	{
		return filter != null ? filter.getProgramKey() : "gx.filters.FragmentFilter";
	}
}
