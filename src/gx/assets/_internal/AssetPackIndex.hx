package gx.assets._internal;

import gx.assets.IAssetByteSource;
import gx.errors.AssetError;
import haxe.crypto.Sha256;
import haxe.io.Bytes;

/** Shared on-disk layout for Graphaxe's seekable shipping packs. */
@:dox(hide)
class AssetPackIndex
{
	public static inline final MAGIC = "GXPACK01";
	public static inline final HEADER_SIZE = 16;
	public static inline final RECORD_SIZE = 16;
	public static inline final MAX_ENTRIES = 1048576;
	public static inline final MAX_SIZE:Float = 2147483647.0;

	private final ranges:Map<String, AssetPackRange> = new Map();
	public final fileLength:Int;

	public static function key(runtimePath:String):String
	{
		return Sha256.encode(runtimePath).substr(0, 16);
	}

	/** Reads just the index. The caller retains ownership of the source. */
	public function new(source:IAssetByteSource)
	{
		fileLength = source.length;
		if (fileLength < HEADER_SIZE) throw new AssetError("Truncated Graphaxe asset pack header.");
		var header = Bytes.alloc(HEADER_SIZE);
		source.readAt(0, header, 0, header.length);
		var count = header.getInt32(8);
		if (header.getString(0, 8) != MAGIC || header.getInt32(12) != fileLength || count <= 0
			|| count > MAX_ENTRIES || count > Std.int((fileLength - HEADER_SIZE) / RECORD_SIZE))
			throw new AssetError("Invalid Graphaxe asset pack header or version.");

		var previousEnd = HEADER_SIZE + count * RECORD_SIZE;
		var index = Bytes.alloc(count * RECORD_SIZE);
		source.readAt(HEADER_SIZE, index, 0, index.length);
		for (record in 0...count)
		{
			var at = record * RECORD_SIZE;
			var id = index.sub(at, 8).toHex();
			var offset = index.getInt32(at + 8);
			var length = index.getInt32(at + 12);
			if (length < 0 || offset < previousEnd || offset > fileLength - length || (offset & 15) != 0 || ranges.exists(id))
				throw new AssetError("Invalid or overlapping Graphaxe asset pack entry.");
			ranges.set(id, new AssetPackRange(offset, length));
			previousEnd = offset + length;
		}
	}

	public function open(source:IAssetByteSource, runtimePath:String, ?release:Void->Void):IAssetByteSource
	{
		var range = ranges.get(key(runtimePath));
		if (source.length != fileLength || range == null)
			throw new AssetError("Asset pack does not match the build catalog for `" + runtimePath + "`.");
		return new AssetPackSlice(source, range, release != null ? release : source.close);
	}
}

private class AssetPackRange
{
	public final offset:Int;
	public final length:Int;

	public function new(offset:Int, length:Int)
	{
		this.offset = offset;
		this.length = length;
	}
}

private class AssetPackSlice implements IAssetByteSource
{
	private var source:IAssetByteSource;
	private final range:AssetPackRange;
	private final release:Void->Void;
	public var length(get, never):Int;
	public var streaming(get, never):Bool;

	public function new(source:IAssetByteSource, range:AssetPackRange, release:Void->Void)
	{
		this.source = source;
		this.range = range;
		this.release = release;
	}

	private function get_length():Int return range.length;
	private function get_streaming():Bool return source != null && source.streaming;

	public function readAt(offset:Int, destination:Bytes, destinationOffset:Int, count:Int):Void
	{
		if (source == null || destination == null || offset < 0 || count < 0 || offset > length - count
			|| destinationOffset < 0 || destinationOffset > destination.length - count)
			throw new AssetError("Asset pack entry is closed or its read range is invalid.");
		source.readAt(range.offset + offset, destination, destinationOffset, count);
	}

	public function close():Void
	{
		if (source == null) return;
		source = null;
		release();
	}
}
