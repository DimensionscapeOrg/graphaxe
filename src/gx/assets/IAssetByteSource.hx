package gx.assets;

import haxe.io.Bytes;

/**
 * An owned, seekable encoded asset. Reads fill caller-owned buffers without allocating a copy.
 * Sources are not shared between jobs or threads. The caller must close them on every path.
 */
interface IAssetByteSource
{
	/** Encoded size; this version supports assets smaller than 2 GiB. */
	var length(get, never):Int;
	/** Whether reads access the source without retaining the complete encoded asset in RAM. */
	var streaming(get, never):Bool;
	/** Reads exactly `count` bytes, or throws. Offsets and ranges must be nonnegative and in bounds. */
	function readAt(offset:Int, destination:Bytes, destinationOffset:Int, count:Int):Void;
	/** Idempotently releases this source. Subsequent reads throw. */
	function close():Void;
}
