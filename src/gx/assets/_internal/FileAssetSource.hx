package gx.assets._internal;

#if sys
import gx.assets.IWorkerAssetByteSource;
import gx.errors.AssetError;
import haxe.io.Bytes;
import sys.io.FileInput;

/** Independent file descriptor; no whole-file buffer. */
@:dox(hide)
class FileAssetSource implements IWorkerAssetByteSource
{
	private var input:FileInput;
	private var size:Int;
	public var length(get, never):Int;
	private function get_length():Int return size;
	public var streaming(get, never):Bool;
	private function get_streaming():Bool return true;
	public function new(path:String)
	{
		var fileSize:Float = sys.FileSystem.stat(path).size;
		if (fileSize < 0 || fileSize > 2147483647.0) throw new AssetError("Asset source exceeds the supported 2 GiB range.");
		size = Std.int(fileSize);
		input = sys.io.File.read(path, true);
	}
	public function readAt(offset:Int, destination:Bytes, destinationOffset:Int, count:Int):Void
	{
		if (input == null || destination == null || offset < 0 || count < 0 || destinationOffset < 0
			|| offset > size - count || destinationOffset > destination.length - count)
			throw new AssetError("Asset source is closed or read range is invalid.");
		input.seek(offset, sys.io.FileSeek.SeekBegin);
		input.readFullBytes(destination, destinationOffset, count);
	}
	public function close():Void
	{
		if (input == null) return;
		var previous = input;
		input = null;
		previous.close();
	}
}
#end
