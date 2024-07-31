package gx.textures;

import gx.errors.ArgumentError;
import gx.runtime.GraphaxeRuntime;

/**
 * Shared construction options for whole-texture books and texture trees.
 *
 * Keep one book per logical texture scale and per native page dimension. Compatible pages can then
 * share the same batching domain and optional texture-array family.
 */
class TextureBookOptions
{
	/** Optional stable texture-array family id used when advanced batching is enabled. */
	public var familyId:String;
	/** Requested batching mode for the book. */
	public var mode:TextureBatchMode;
	/** Native page height shared by pages in the book. */
	public var pageHeight:Int;
	/** Native page width shared by pages in the book. */
	public var pageWidth:Int;
	/** Logical content scale expected from every page texture. */
	public var scale:Float;

	public function new(pageWidth:Int = 1024, pageHeight:Int = -1, scale:Float = 1.0, ?familyId:String, mode:TextureBatchMode = STANDARD)
	{
		if (pageWidth <= 0) throw new ArgumentError("TextureBookOptions pageWidth must be positive.");
		if (pageHeight == 0) throw new ArgumentError("TextureBookOptions pageHeight must be positive when specified.");
		if (scale <= 0.0 || Math.isNaN(scale)) throw new ArgumentError("TextureBookOptions scale must be positive.");
		this.pageWidth = pageWidth;
		this.pageHeight = pageHeight > 0 ? pageHeight : pageWidth;
		this.scale = scale;
		this.familyId = familyId;
		this.mode = mode != null ? mode : TextureBatchMode.STANDARD;
	}

	/** @return A deep copy of this options bag. */
	public function clone():TextureBookOptions
	{
		return new TextureBookOptions(pageWidth, pageHeight, scale, familyId, mode);
	}

	/** @return `true` when the active runtime can honor advanced texture-array batching. */
	public function supportsAdvanced(?runtime:GraphaxeRuntime):Bool
	{
		return runtime != null && runtime.supportsTextureArrays();
	}

	/** Resolves the effective batching mode for the current runtime. */
	public function resolveMode(?runtime:GraphaxeRuntime):TextureBatchMode
	{
		return switch (mode)
		{
			case ADVANCED:
				supportsAdvanced(runtime) ? TextureBatchMode.ADVANCED : TextureBatchMode.STANDARD;

			default:
				TextureBatchMode.STANDARD;
		}
	}

	/** @return `true` when the resolved mode uses a shared `TextureArrayFamily`. */
	public inline function usesTextureArray(?runtime:GraphaxeRuntime):Bool
	{
		return resolveMode(runtime) == TextureBatchMode.ADVANCED;
	}
}
