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
	private static inline var DEFAULT_FAMILY_BYTES:Int = 4194304;

	/** Optional stable texture-array family id used when advanced batching is enabled. A second family has `#2` after it. */
	public var familyId:String;
	/**
	 * How many pages each texture array has room for when advanced batching is enabled, from 1 to 256. The room is taken from
	 * the graphics card's memory with the array's first page, and one more array is made when all are full. `0`, the
	 * default, is as many as make 4 MB, from 2 to 16: 2 pages of 1024 by 1024, 4 of 512 by 512, 16 of 256 by 256.
	 */
	public var layersPerFamily(default, set):Int = 0;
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
		var result = new TextureBookOptions(pageWidth, pageHeight, scale, familyId, mode);
		result.layersPerFamily = layersPerFamily;
		return result;
	}

	/** @return How many pages an array has room for: {@link layersPerFamily}, or what that is by default. */
	public function resolveLayersPerFamily():Int
	{
		if (layersPerFamily > 0) return layersPerFamily;
		var layers = Std.int(DEFAULT_FAMILY_BYTES / (pageWidth * 4.0 * pageHeight));
		return layers < 2 ? 2 : layers > 16 ? 16 : layers;
	}

	private function set_layersPerFamily(value:Int):Int
	{
		// Every graphics card that has texture arrays has 256 layers
		if (value < 0 || value > 256) throw new ArgumentError("TextureBookOptions layersPerFamily must be from 0 to 256.");
		return layersPerFamily = value;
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
