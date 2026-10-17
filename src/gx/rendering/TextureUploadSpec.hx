package gx.rendering;

import gx.errors.ArgumentError;
import gx.textures.TextureOptions;

/** Single-level RGBA8 storage description. No source pixels or scheduling policy. */
class TextureUploadSpec
{
	public var width(default, null):Int;
	public var height(default, null):Int;
	public var byteLength(default, null):Int;
	private var creationOptions:TextureOptions;
	public function new(width:Int, height:Int, ?options:TextureOptions)
	{
		var bytes = width * 1.0 * height * 4;
		if (width <= 0 || height <= 0 || bytes > 2147483647.0)
			throw new ArgumentError("Invalid RGBA8 upload dimensions.");
		creationOptions = options != null ? options.clone() : new TextureOptions();
		if (!Math.isFinite(creationOptions.scale)) throw new ArgumentError("Upload scale must be finite.");
		if (creationOptions.mipMapping || creationOptions.repeat || creationOptions.forcePotTexture || creationOptions.optimizeForRenderToTexture)
			throw new ArgumentError("Strip uploads require single-level, clamped, non-render-target storage.");
		this.width = width; this.height = height; byteLength = Std.int(bytes);
	}
	/** Independent copy; modifying it cannot change an in-flight session. */
	public function options():TextureOptions return creationOptions.clone();
}
