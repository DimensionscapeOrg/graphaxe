package gx.textures;

import haxe.io.Bytes;

/**
 * Regions stored back to back in one file, located by an index of byte offsets and lengths (a cook's region store). The
 * file stays open while the source lives; each read seeks and reads one region.
 */
class FileRegionSource implements IRegionSource
{
	final path:String;
	final offsets:Array<Int>;
	final lengths:Array<Int>;
	#if sys
	var input:sys.io.FileInput;
	#end

	/** `offsets[i]` and `lengths[i]` locate region `i` in the file at `path`. */
	public function new(path:String, offsets:Array<Int>, lengths:Array<Int>)
	{
		if (offsets == null || lengths == null || offsets.length != lengths.length)
			throw new gx.errors.ArgumentError("Region offsets and lengths must pair up.");
		this.path = path;
		this.offsets = offsets;
		this.lengths = lengths;
	}

	public function byteLength(index:Int):Int
	{
		return lengths[index];
	}

	public function read(index:Int, into:Bytes):Int
	{
		#if sys
		if (input == null) input = sys.io.File.read(path, true);
		var length = lengths[index];
		input.seek(offsets[index], sys.io.FileSeek.SeekBegin);
		input.readFullBytes(into, 0, length);
		return length;
		#else
		throw new gx.errors.StateError("File region sources need a sys target.");
		#end
	}

	public function close():Void
	{
		#if sys
		if (input != null) input.close();
		input = null;
		#end
	}
}
