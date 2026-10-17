package gx.assets;

import haxe.io.Bytes;
import gx.errors.AssetError;

/** Whole-byte compatibility source. Closing releases its reference, not the caller's bytes. */
class BytesAssetSource implements IAssetByteSource
{
	private var bytes:Bytes;
	public var length(get, never):Int;
	private function get_length():Int return bytes != null ? bytes.length : 0;
	public var streaming(get, never):Bool;
	private function get_streaming():Bool return false;
	public function new(bytes:Bytes)
	{
		if (bytes == null) throw new AssetError("Asset source requires bytes.");
		this.bytes = bytes;
	}
	public function readAt(offset:Int, destination:Bytes, destinationOffset:Int, count:Int):Void
	{
		if (bytes == null || destination == null || offset < 0 || count < 0 || destinationOffset < 0
			|| offset > bytes.length - count || destinationOffset > destination.length - count)
			throw new AssetError("Asset source is closed or read range is invalid.");
		destination.blit(destinationOffset, bytes, offset, count);
	}
	public function close():Void bytes = null;
}
