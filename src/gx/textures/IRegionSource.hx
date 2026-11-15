package gx.textures;

import haxe.io.Bytes;

/**
 * Where a `RegionCache` reads its regions' texels: each region's bytes as the cache texture stores them (RGBA8 rows, or
 * whole block rows of its compressed format), by index.
 */
interface IRegionSource
{
	/** Region `index`'s byte length. */
	function byteLength(index:Int):Int;

	/** Reads region `index` into `into` from offset 0 and returns its byte length; `into` holds at least that many. */
	function read(index:Int, into:Bytes):Int;

	/** Releases the source (its open file); later reads fail. */
	function close():Void;
}
