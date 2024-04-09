package gx.rendering;

import gx.filters.FragmentFilter;
import gx.textures.Texture;
import gx.textures.TextureData;

/**
 * Shared helpers that derive backend-neutral descriptors from live Graphaxe
 * materials and textures without committing to a specific GPU backend.
 */
@:dox(hide)
class RenderDescriptorTools
{
	public static function describeMaterial(material:Material, ?fallbackKey:String = "gx.rendering.Material.standard"):ShaderDescriptor
	{
		if (material == null)
		{
			return new ShaderDescriptor(fallbackKey, "", "", VertexDataFormat.STANDARD);
		}

		var shaderMaterial:ShaderMaterial = material.isShaderMaterial() ? cast material : null;
		if (shaderMaterial != null)
		{
			var effect = shaderMaterial.effect != null ? shaderMaterial.effect : new ShaderEffect("gx.rendering.ShaderMaterial.default");
			return new ShaderDescriptor(
				effect.programKey,
				effect.getVertexSource() != null ? effect.getVertexSource() : "",
				effect.getFragmentSource(),
				shaderMaterial.getVertexFormat(),
				shaderMaterial.texture != null || shaderMaterial.getReservedTextureSlotCount() > 0,
				shaderMaterial.usesPremultipliedVertexColor()
			);
		}

		var sdfMaterial:SDFMaterial = material.isSdfMaterial() ? cast material : null;
		if (sdfMaterial != null)
		{
			return new ShaderDescriptor(
				RenderProgramKeyTools.getDistanceFieldProgramKey(TextureBatchMode.SINGLE, sdfMaterial.mode, sdfMaterial.multiChannel, 1, 0),
				"",
				"",
				sdfMaterial.getVertexFormat(),
				sdfMaterial.texture != null,
				sdfMaterial.usesPremultipliedVertexColor()
			);
		}

		return new ShaderDescriptor(
			fallbackKey + ":" + material.getVertexFormat().signature,
			"",
			"",
			material.getVertexFormat(),
			material.texture != null,
			material.usesPremultipliedVertexColor()
		);
	}

	public static function describeFilter(filter:FragmentFilter):ShaderDescriptor
	{
		if (filter == null)
		{
			return new ShaderDescriptor("gx.filters.FragmentFilter", "", "", VertexDataFormat.STANDARD);
		}

		return new ShaderDescriptor(
			RenderProgramKeyTools.getFilterProgramKey(filter),
			filter.usesDefaultVertexShaderSource() ? "" : filter.getVertexShaderSource(),
			filter.getFragmentShaderSource(),
			VertexDataFormat.STANDARD
		);
	}

	public static function describeTexture(texture:Texture, ?fallbackKey:String = "texture"):GPUResourceDescriptor
	{
		return describeTextureData(texture != null ? texture.data : null, fallbackKey);
	}

	public static function describeTextureData(data:TextureData, ?fallbackKey:String = "texture"):GPUResourceDescriptor
	{
		if (data == null)
		{
			return new GPUResourceDescriptor(fallbackKey + ":null", 0, 0, false, false, 1);
		}

		var key = (data.renderTarget != null ? "renderTarget" : fallbackKey)
			+ ":" + Std.string(data)
			+ ":" + data.width + "x" + data.height
			+ ":" + (data.premultipliedAlpha ? "pma" : "straight");
		var layerCount = data.arrayFamily != null ? data.arrayFamily.layerCount : 1;
		return new GPUResourceDescriptor(key, data.width, data.height, data.renderTarget != null, data.usesMipMapping(), layerCount);
	}
}
