package gx.textures._internal;

import haxe.io.Path;
import gx.errors.ArgumentError;
import gx.textures.Texture;
import gx.textures.TextureData;
import gx.textures.TextureOptions;

/**
 * Shared helpers used by texture-book style containers.
 */
class TextureBookSupport
{
	public static function buildAnonymousFamilyId(prefix:String, pageWidth:Int, pageHeight:Int):String
	{
		return TextureArrayLayerAllocator.buildAnonymousFamilyId(prefix + "-" + pageWidth + "x" + pageHeight);
	}

	public static function cloneWholeCompressedTexture(texture:Texture, ownerName:String):Texture
	{
		if (texture == null || texture.data == null || !texture.data.isCompressed())
		{
			throw new ArgumentError(ownerName + " requires a compressed root texture.");
		}

		var sourceData = texture.data;
		var sourceOptions = sourceData.options != null ? sourceData.options.clone() : new TextureOptions(texture.scale, sourceData.usesMipMapping(), sourceData.premultipliedAlpha);
		var clone = new Texture(new TextureData(sourceData.width, sourceData.height, null, sourceData.premultipliedAlpha, null, sourceOptions, sourceData.compressed));
		clone.multiBatchPriority = sourceData.multiBatchPriority;
		return clone;
	}

	public static function isCompressedTexturePath(path:String):Bool
	{
		if (path == null || path.length == 0) return false;
		var extension = Path.extension(path).toLowerCase();
		return extension == "dds" || extension == "ktx";
	}
}
