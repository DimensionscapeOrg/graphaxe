package cases.build;

import gx.assets.BytesAssetSource;
import gx.assets.IAssetByteSource;
import gx.assets.PackedTextureVariantFamily;
import gx.textures.Ktx2Reader;
import haxe.io.Bytes;
import support.Ktx2Fixture;
import utest.Assert;
import utest.Test;

class Ktx2ReaderTest extends Test
{
	public function testReadsOnlyMetadataThenSelectedRows():Void
	{
		var source = new CountingSource(Ktx2Fixture.rgba(1024, 512, 11));
		var reader = new Ktx2Reader(source);
		Assert.equals(1024, reader.width); Assert.equals(512, reader.height);
		Assert.equals(11, reader.levelCount); Assert.equals(PackedTextureVariantFamily.RAW, reader.family);
		Assert.equals(80 + 11 * 24 + 92, source.readBytes);
		var before = source.readBytes;
		var small = reader.readLevel(10);
		Assert.equals(4, small.length); Assert.equals(4, source.readBytes - before);
		var staging = Bytes.alloc(4096);
		before = source.readBytes;
		reader.readRows(0, 1, 1, staging);
		Assert.equals(4096, source.readBytes - before);
		for (i in 0...staging.length) Assert.equals(i & 255, staging.get(i));
		source.close(); source.close();
		Assert.raises(function() reader.readLevel(0));
	}

	public function testCompressedBlocksAndPremultipliedAlpha():Void
	{
		var bytes = Ktx2Fixture.rgba(8, 4, 4, 146);
		bytes.set(80 + 4 * 24 + 15, 1);
		var source = new CountingSource(bytes); var reader = new Ktx2Reader(source);
		Assert.equals(PackedTextureVariantFamily.BC7, reader.family); Assert.equals(0x8E8D, reader.internalFormat);
		Assert.isTrue(reader.premultipliedAlpha);
		Assert.equals(32, reader.readLevel(0).length);
		Assert.equals(16, reader.readLevel(3).length);
		var blockRow = Bytes.alloc(32); reader.readRows(0, 0, 1, blockRow);
		Assert.equals(1, blockRow.get(1));
		source.close();
	}

	public function testAllLdrAstcLayoutsMapToTheExpectedGlFormat():Void
	{
		var dimensions = [4,4, 5,4, 5,5, 6,5, 6,6, 8,5, 8,6, 8,8, 10,5, 10,6, 10,8, 10,10, 12,10, 12,12];
		for (i in 0...28)
		{
			var bytes = Ktx2Fixture.rgba(1, 1, 1, 145); var dfd = 104;
			bytes.setInt32(12, 157 + i); bytes.set(dfd + 12, 162);
			bytes.set(dfd + 14, (i & 1) == 0 ? 1 : 2);
			bytes.set(dfd + 16, dimensions[(i >> 1) * 2] - 1);
			bytes.set(dfd + 17, dimensions[(i >> 1) * 2 + 1] - 1);
			var reader = new Ktx2Reader(new BytesAssetSource(bytes));
			Assert.equals((i & 1) == 0 ? 0x93B0 + (i >> 1) : 0x93D0 + (i >> 1), reader.internalFormat);
			Assert.equals(dimensions[(i >> 1) * 2], reader.blockWidth);
			Assert.equals(dimensions[(i >> 1) * 2 + 1], reader.blockHeight);
			Assert.equals(16, reader.readLevel(0).length);
		}
	}

	public function testRejectsMalformedAndUnsupportedBeforePayloadReads():Void
	{
		var mutations:Array<Bytes->Void> = [
			function(b) b.set(0, 0), function(b) b.setInt32(16, 4), function(b) b.setInt32(20, 0),
			function(b) b.setInt32(20, -1), function(b) b.setInt32(28, 1), function(b) b.setInt32(32, 1),
			function(b) b.setInt32(36, 6), function(b) b.setInt32(40, 0), function(b) b.setInt32(40, 32),
			function(b) b.setInt32(44, 2), function(b) b.setInt32(12, 0), function(b) b.setInt32(12, 43),
			function(b) b.setInt32(48, 80), function(b) b.setInt32(52, 1048576),
			function(b) b.setInt32(84, 1), function(b) b.setInt32(88, 1), function(b) b.setInt32(96, 1),
			function(b) b.setInt32(80, 4), function(b) b.setInt32(104, b.getInt32(80)),
			function(b) b.set(80 + 96 + 14, 2), function(b) b.set(80 + 96 + 15, 2),
			function(b) b.set(80 + 96 + 16, 1), function(b) b.set(80 + 96 + 31, 1)
		];
		for (mutation in mutations)
		{
			var bytes = Ktx2Fixture.rgba(); mutation(bytes);
			Assert.raises(function() new Ktx2Reader(new BytesAssetSource(bytes)));
		}
		var bytes = Ktx2Fixture.rgba();
		for (length in [0, 12, 79, 103, bytes.length - 1])
			Assert.raises(function() new Ktx2Reader(new BytesAssetSource(bytes.sub(0, length))));
	}

	public function testReadBoundsAndBudget():Void
	{
		// Must reject before native Int multiplication wraps a 16 GiB payload size to zero.
		var oversized = Ktx2Fixture.rgba(1, 1, 1).sub(0, 196);
		oversized.setInt32(20, 65536); oversized.setInt32(24, 65536);
		oversized.setInt32(88, 0); oversized.setInt32(96, 0);
		Assert.raises(function() new Ktx2Reader(new BytesAssetSource(oversized)));
		var source = new BytesAssetSource(Ktx2Fixture.rgba()); var reader = new Ktx2Reader(source);
		Assert.isFalse(source.streaming);
		Assert.raises(function() new Ktx2Reader(source, 104));
		Assert.raises(function() reader.level(-1)); Assert.raises(function() reader.level(4));
		Assert.raises(function() reader.readRows(0, -1, 1, Bytes.alloc(32)));
		Assert.raises(function() reader.readRows(0, 0, 5, Bytes.alloc(256)));
		Assert.raises(function() reader.readRows(0, 0, 1, Bytes.alloc(31)));
		Assert.raises(function() source.readAt(2147483647, Bytes.alloc(4), 0, 4));
		Assert.raises(function() source.readAt(0, Bytes.alloc(4), -1, 4));
		source.close();
	}

	public function testOrientationSwizzleAndDuplicateKeys():Void
	{
		for (value in ["rd", "ru", "ld"])
		{
			var bytes = withKeys(["KTXorientation"], [value]);
			if (value == "rd") Assert.equals(8, new Ktx2Reader(new BytesAssetSource(bytes)).width);
			else Assert.raises(function() new Ktx2Reader(new BytesAssetSource(bytes)));
		}
		Assert.raises(function() new Ktx2Reader(new BytesAssetSource(withKeys(["KTXswizzle"], ["bgra"]))));
		Assert.equals(8, new Ktx2Reader(new BytesAssetSource(withKeys(["KTXswizzle"], ["rgba"]))).width);
		Assert.raises(function() new Ktx2Reader(new BytesAssetSource(withKeys(["KTXswizzle", "KTXswizzle"], ["rgba", "rgba"]))));
	}

	private static function withKeys(keys:Array<String>, values:Array<String>):Bytes
	{
		var original = Ktx2Fixture.rgba();
		var end = 80 + 96 + 92;
		var data = new haxe.io.BytesOutput();
		for (i in 0...keys.length)
		{
			var bytes = Bytes.ofString(keys[i] + "\x00" + values[i] + "\x00");
			data.writeInt32(bytes.length); data.write(bytes);
			while ((data.length & 3) != 0) data.writeByte(0);
		}
		var extra = data.getBytes(); var result = Bytes.alloc(original.length + extra.length);
		result.blit(0, original, 0, end); result.blit(end, extra, 0, extra.length);
		result.blit(end + extra.length, original, end, original.length - end);
		result.setInt32(56, end); result.setInt32(60, extra.length);
		for (i in 0...4) result.setInt32(80 + i * 24, original.getInt32(80 + i * 24) + extra.length);
		return result;
	}
}

private class CountingSource implements IAssetByteSource
{
	private var source:BytesAssetSource;
	public var readBytes:Int = 0;
	public var length(get, never):Int;
	private function get_length():Int return source.length;
	public var streaming(get, never):Bool;
	private function get_streaming():Bool return true;
	public function new(bytes:Bytes) source = new BytesAssetSource(bytes);
	public function readAt(offset:Int, destination:Bytes, destinationOffset:Int, count:Int):Void
	{
		readBytes += count; source.readAt(offset, destination, destinationOffset, count);
	}
	public function close():Void source.close();
}
