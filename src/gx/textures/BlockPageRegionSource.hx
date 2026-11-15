package gx.textures;

import haxe.io.Bytes;

/**
 * Regions read straight out of a single-level block-compressed page file (a BC7 DDS, say): each region is a
 * block-aligned rectangle of the page, read a row of blocks at a time, so a cache can take an atlas's frames from the
 * page it was cooked as with no second copy on disk. The block data is the file's last
 * `pageWidth / blockWidth * pageHeight / blockHeight * blockBytes` bytes (whatever header comes first), row-major.
 * The file opens on the first read and stays open until `close`.
 */
class BlockPageRegionSource implements IRegionSource
{
	public final path:String;
	final pageBlocksX:Int;
	final pageBlocksY:Int;
	final blockWidth:Int;
	final blockHeight:Int;
	final blockBytes:Int;
	/** `[blockX, blockY, blocksWide, blocksHigh]` per region. */
	final regions:Array<Int> = [];
	var dataOffset:Int = -1;
	#if sys
	var input:sys.io.FileInput;
	#end

	public function new(path:String, pageWidth:Int, pageHeight:Int, blockWidth:Int = 4, blockHeight:Int = 4, blockBytes:Int = 16)
	{
		if (pageWidth % blockWidth != 0 || pageHeight % blockHeight != 0) throw new gx.errors.ArgumentError("The page must be whole blocks.");
		this.path = path;
		this.blockWidth = blockWidth;
		this.blockHeight = blockHeight;
		this.blockBytes = blockBytes;
		pageBlocksX = Std.int(pageWidth / blockWidth);
		pageBlocksY = Std.int(pageHeight / blockHeight);
	}

	/** Adds the block-aligned rectangle (`x`, `y`, `width`, `height`) of the page as a region; returns its index. */
	public function add(x:Int, y:Int, width:Int, height:Int):Int
	{
		if (x % blockWidth != 0 || y % blockHeight != 0 || width % blockWidth != 0 || height % blockHeight != 0 || width <= 0 || height <= 0
			|| x + width > pageBlocksX * blockWidth || y + height > pageBlocksY * blockHeight)
			throw new gx.errors.ArgumentError('Region ($x, $y, $width, $height) is not whole blocks inside the page.');
		regions.push(Std.int(x / blockWidth));
		regions.push(Std.int(y / blockHeight));
		regions.push(Std.int(width / blockWidth));
		regions.push(Std.int(height / blockHeight));
		return Std.int(regions.length / 4) - 1;
	}

	public function byteLength(index:Int):Int
	{
		return regions[index * 4 + 2] * regions[index * 4 + 3] * blockBytes;
	}

	public function read(index:Int, into:Bytes):Int
	{
		#if sys
		if (input == null) {
			var size = sys.FileSystem.stat(path).size;
			dataOffset = size - pageBlocksX * pageBlocksY * blockBytes;
			if (dataOffset < 0) throw new gx.errors.StateError('$path is smaller than its page.');
			input = sys.io.File.read(path, true);
		}
		var bx = regions[index * 4], by = regions[index * 4 + 1], wide = regions[index * 4 + 2], high = regions[index * 4 + 3];
		var rowBytes = wide * blockBytes, at = 0;
		for (row in 0...high) {
			input.seek(dataOffset + ((by + row) * pageBlocksX + bx) * blockBytes, sys.io.FileSeek.SeekBegin);
			input.readFullBytes(into, at, rowBytes);
			at += rowBytes;
		}
		return at;
		#else
		throw new gx.errors.StateError("Page region sources need a sys target.");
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
