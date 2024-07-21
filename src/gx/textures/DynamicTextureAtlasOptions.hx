package gx.textures;

import gx.errors.ArgumentError;

/**
 * Construction options for {@link DynamicTextureAtlas}.
 */
class DynamicTextureAtlasOptions
{
	/** Upload strategy used when atlas pages are built or updated. */
	public var buildMode:DynamicTextureAtlasBuildMode;
	/** CPU page alpha representation. Keep matching sources to avoid interpolation changes. */
	public var premultipliedAlpha:Bool = false;
	/** Empty padding around each packed entry inside its page. */
	public var padding:Int;
	/** Native atlas page height in pixels. */
	public var pageHeight:Int;
	/** Native atlas page width in pixels. */
	public var pageWidth:Int;
	/** Logical content scale applied to atlas pages. */
	public var scale:Float;

	/**
	 * Creates a new dynamic-texture-atlas options bag.
	 */
	public function new(pageWidth:Int = 1024, pageHeight:Int = -1, padding:Int = 1, scale:Float = 1.0, buildMode:DynamicTextureAtlasBuildMode = CPU)
	{
		if (pageWidth <= 0) throw new ArgumentError("DynamicTextureAtlasOptions pageWidth must be positive.");
		if (pageHeight == 0) throw new ArgumentError("DynamicTextureAtlasOptions pageHeight must be positive when specified.");
		if (padding < 0) throw new ArgumentError("DynamicTextureAtlasOptions padding must be zero or greater.");
		if (scale <= 0.0 || Math.isNaN(scale)) throw new ArgumentError("DynamicTextureAtlasOptions scale must be positive.");
		this.pageWidth = pageWidth;
		this.pageHeight = pageHeight > 0 ? pageHeight : pageWidth;
		this.padding = padding;
		this.scale = scale;
		this.buildMode = buildMode != null ? buildMode : DynamicTextureAtlasBuildMode.CPU;
	}

	/** @return A deep copy of this options bag. */
	public function clone():DynamicTextureAtlasOptions
	{
		var result = new DynamicTextureAtlasOptions(pageWidth, pageHeight, padding, scale, buildMode);
		result.premultipliedAlpha=premultipliedAlpha; return result;
	}
}
