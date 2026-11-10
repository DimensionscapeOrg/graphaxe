package gx.textures;

import haxe.ds.Vector;
import haxe.io.Bytes;

/**
 * Encodes RGBA8 pixels as BC7 at run time, for textures an app makes or cooks on the player's machine, where the
 * build's texture pipeline (Compressonator) is not available.
 *
 * `encodeDds` writes the same file the pipeline's BC7 variant is: a DDS with a DX10 header, `BC7_UNORM`, one level,
 * straight (not premultiplied) alpha. `AssetManager.loadTexture` loads it as it loads the build's, where the GPU has
 * BC7 (`RenderContext.supportsPackedTextureFamily(PackedTextureVariantFamily.BC7)`); keep the PNG for the others.
 * BC7 takes a quarter of the memory of RGBA8.
 *
 * Every block tries mode 6 (one RGBA line, 16 steps). With `Bc7Quality.BALANCED`, a block that mode 6 fits poorly
 * also tries mode 1 when it is opaque (two RGB lines over the block's best-fitting partitions) and mode 5 when its
 * alpha varies (an RGB line and an alpha line with steps of their own, for soft edges). A pixel's colour counts by how
 * much of it shows, its alpha squared, as a shader multiplies colour by alpha: the edge of a sprite, whose pixels fade
 * in alpha but keep the sprite's colour, then fits one line, and transparent pixels take that colour rather than a
 * dark one that bilinear filtering would blend into the edge. Fully transparent blocks are written directly. An encoder keeps its own scratch state: give each thread its own, and split a large image between
 * them by block rows (`encodeBlocks`).
 */
class Bc7Encoder
{
	/** Bytes per 4x4 block. */
	public static inline var BLOCK_BYTES:Int = 16;
	/** Size of the DDS header `encodeDds` writes before the blocks. */
	public static inline var DDS_HEADER_BYTES:Int = 148;

	static final WEIGHTS2:Array<Int> = [0, 21, 43, 64];
	static final WEIGHTS4:Array<Int> = [0, 4, 9, 13, 17, 21, 26, 30, 34, 38, 43, 47, 51, 55, 60, 64];
	static final WEIGHTS3:Array<Int> = [0, 9, 18, 27, 37, 46, 55, 64];
	// Which pixels (bit i is pixel i) belong to the second subset, for BC7's 64 two-subset partitions
	static final PARTITIONS2:Array<Int> = [
		0xCCCC, 0x8888, 0xEEEE, 0xECC8, 0xC880, 0xFEEC, 0xFEC8, 0xEC80, 0xC800, 0xFFEC, 0xFE80, 0xE800, 0xFFE8, 0xFF00, 0xFFF0, 0xF000,
		0xF710, 0x008E, 0x7100, 0x08CE, 0x008C, 0x7310, 0x3100, 0x8CCE, 0x088C, 0x3110, 0x6666, 0x366C, 0x17E8, 0x0FF0, 0x718E, 0x399C,
		0xAAAA, 0xF0F0, 0x5A5A, 0x33CC, 0x3C3C, 0x55AA, 0x9696, 0xA55A, 0x73CE, 0x13C8, 0x324C, 0x3BDC, 0x6996, 0xC33C, 0x9966, 0x0660,
		0x0272, 0x04E4, 0x4E40, 0x2720, 0xC936, 0x936C, 0x39C6, 0x639C, 0x9336, 0x9CC6, 0x817E, 0xE718, 0xCCF0, 0x0FCC, 0x7744, 0xEE22
	];
	// The second subset's anchor pixel, whose index drops its top bit, for each partition
	static final ANCHORS2:Array<Int> = [
		15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15, 15,
		15, 2, 8, 2, 2, 8, 8, 15, 2, 8, 2, 2, 8, 8, 2, 2,
		15, 15, 6, 8, 2, 8, 15, 15, 2, 8, 2, 2, 2, 15, 15, 6,
		6, 2, 6, 8, 15, 15, 2, 2, 15, 15, 15, 15, 15, 2, 2, 15
	];
	/** Mode 6 squared error per pixel, in colour levels, above which an opaque block also tries mode 1. */
	static inline var MODE1_THRESHOLD:Float = 8.0;
	/** The weight of a fully visible pixel's colour, and of every pixel's alpha. */
	static inline var FULL_WEIGHT:Int = 256;
	/** Partitions mode 1 encodes fully, the best-fitting by a quick estimate. */
	static inline var MODE1_CANDIDATES:Int = 6;

	/** How hard to look: `FAST` uses mode 6 only. */
	public var quality:Bc7Quality;

	var pixels:Vector<Int> = new Vector(64);
	/** Each pixel's colour weight: its alpha squared, scaled to 1..256, so a transparent pixel's colour barely counts. */
	var colourWeights:Vector<Int> = new Vector(16);
	var indices:Vector<Int> = new Vector(16);
	var bestIndices:Vector<Int> = new Vector(16);
	var low:Vector<Float> = new Vector(4);
	var high:Vector<Float> = new Vector(4);
	var quantLow:Vector<Int> = new Vector(4);
	var quantHigh:Vector<Int> = new Vector(4);
	var bestQuantLow:Vector<Int> = new Vector(4);
	var bestQuantHigh:Vector<Int> = new Vector(4);
	var palette:Vector<Int> = new Vector(64);
	var mean:Vector<Float> = new Vector(4);
	var axis:Vector<Float> = new Vector(4);
	var next:Vector<Float> = new Vector(4);
	var covariance:Vector<Float> = new Vector(16);
	var block:Bytes = Bytes.alloc(BLOCK_BYTES);
	var bitPosition:Int = 0;
	// Mode 1
	var members:Vector<Int> = new Vector(16);
	var subsetLow:Vector<Int> = new Vector(6);
	var subsetHigh:Vector<Int> = new Vector(6);
	var subsetPbits:Vector<Int> = new Vector(2);
	var bestSubsetLow:Vector<Int> = new Vector(6);
	var bestSubsetHigh:Vector<Int> = new Vector(6);
	var bestSubsetPbits:Vector<Int> = new Vector(2);
	var mode1Indices:Vector<Int> = new Vector(16);
	var candidateErrors:Vector<Float> = new Vector(64);
	// Mode 5
	var alphaIndices:Vector<Int> = new Vector(16);
	var bestAlphaIndices:Vector<Int> = new Vector(16);
	var bestPixelPbits:Int = 0;

	public function new(quality:Bc7Quality = Bc7Quality.BALANCED)
	{
		this.quality = quality;
	}

	/**
	 * A DDS file of `rgba` (`width` x `height` pixels, 4 bytes each, rows top first, straight alpha): the same layout
	 * as the build pipeline's BC7 variant.
	 */
	public static function encodeDds(rgba:Bytes, width:Int, height:Int, quality:Bc7Quality = Bc7Quality.BALANCED):Bytes
	{
		var out = Bytes.alloc(DDS_HEADER_BYTES + blockBytes(width, height));
		writeDdsHeader(out, width, height);
		new Bc7Encoder(quality).encodeBlocks(rgba, width, height, out, DDS_HEADER_BYTES);
		return out;
	}

	/**
	 * A KTX2 file of `rgba`, as `encodeDds` but in KTX2 (`Ktx2Writer.bc7`): with `zlibLevel` 1 to 9 supercompressed,
	 * with 0 stored plain. Threaded where the target has threads (`threads` 0: one per processor).
	 */
	public static function encodeKtx2(rgba:Bytes, width:Int, height:Int, quality:Bc7Quality = Bc7Quality.BALANCED, zlibLevel:Int = 6,
			threads:Int = 0):Bytes
	{
		var blocks = Bytes.alloc(blockBytes(width, height));
		#if target.threaded
		encodeBlocksThreaded(rgba, width, height, blocks, 0, quality, threads);
		#else
		new Bc7Encoder(quality).encodeBlocks(rgba, width, height, blocks, 0);
		#end
		return Ktx2Writer.bc7(blocks, width, height, zlibLevel);
	}

	#if target.threaded
	/**
	 * As `encodeDds`, with the image's block rows split between `threads` threads, each with an encoder of its own
	 * (the processor count when 0). A whole cooked game is minutes of work on one thread.
	 */
	public static function encodeDdsThreaded(rgba:Bytes, width:Int, height:Int, quality:Bc7Quality = Bc7Quality.BALANCED, threads:Int = 0):Bytes
	{
		var out = Bytes.alloc(DDS_HEADER_BYTES + blockBytes(width, height));
		writeDdsHeader(out, width, height);
		encodeBlocksThreaded(rgba, width, height, out, DDS_HEADER_BYTES, quality, threads);
		return out;
	}

	/** `encodeBlocks` with the block rows split between threads, each with an encoder of its own. */
	static function encodeBlocksThreaded(rgba:Bytes, width:Int, height:Int, out:Bytes, offset:Int, quality:Bc7Quality, threads:Int):Void
	{
		var rows = (height + 3) >> 2;
		var count = threads > 0 ? threads : processorCount();
		if (count > rows) count = rows;
		if (count <= 1)
		{
			new Bc7Encoder(quality).encodeBlocks(rgba, width, height, out, offset);
			return;
		}
		var finished = new sys.thread.Lock(), guard = new sys.thread.Mutex();
		var failure:Dynamic = null;
		var perThread = Math.ceil(rows / count);
		for (index in 0...count)
		{
			var first = index * perThread;
			var share = first + perThread > rows ? rows - first : perThread;
			sys.thread.Thread.create(function()
			{
				// Threads write disjoint ranges of `out`
				try
				{
					if (share > 0) new Bc7Encoder(quality).encodeBlocks(rgba, width, height, out, offset, first, share);
				}
				catch (error:Dynamic)
				{
					guard.acquire();
					if (failure == null) failure = error;
					guard.release();
				}
				finished.release();
			});
		}
		for (_ in 0...count) finished.wait();
		if (failure != null) throw failure;
	}

	static function processorCount():Int
	{
		var count = Std.parseInt(Sys.getEnv("NUMBER_OF_PROCESSORS"));
		if (count == null)
		{
			try
			{
				var cpuinfo = sys.io.File.getContent("/proc/cpuinfo");
				count = ("\n" + cpuinfo).split("\nprocessor").length - 1;
			}
			catch (_:Dynamic) {}
		}
		return count == null || count < 1 ? 4 : (count > 32 ? 32 : count);
	}
	#end

	#if lime
	/**
	 * A file of `image` in `container`: DDS as `encodeDds`, or KTX2, plain or supercompressed, as `encodeKtx2`. Its
	 * pixels are read as straight RGBA whatever its own format, so a premultiplied image is encoded as the build
	 * pipeline encodes a PNG.
	 */
	public static function encodeImage(image:lime.graphics.Image, quality:Bc7Quality = Bc7Quality.BALANCED, threads:Int = 0,
			container:Bc7Container = Bc7Container.DDS):Bytes
	{
		var rgba:Bytes = image.getPixels(new lime.math.Rectangle(0, 0, image.width, image.height), lime.graphics.PixelFormat.RGBA32);
		if (container != Bc7Container.DDS)
			return encodeKtx2(rgba, image.width, image.height, quality, container == Bc7Container.KTX2_ZLIB ? 6 : 0, threads);
		#if target.threaded
		return encodeDdsThreaded(rgba, image.width, image.height, quality, threads);
		#else
		return encodeDds(rgba, image.width, image.height, quality);
		#end
	}
	#end

	/** Bytes of BC7 blocks for an image of `width` x `height`: 16 per 4x4 block, partial blocks counted whole. */
	public static inline function blockBytes(width:Int, height:Int):Int
	{
		return ((width + 3) >> 2) * ((height + 3) >> 2) * BLOCK_BYTES;
	}

	/** Writes the DDS header for a BC7 image of `width` x `height` at the start of `out` (`DDS_HEADER_BYTES` long). */
	public static function writeDdsHeader(out:Bytes, width:Int, height:Int):Void
	{
		out.fill(0, DDS_HEADER_BYTES, 0);
		out.setInt32(0, 0x20534444); // "DDS "
		out.setInt32(4, 124);
		// caps, height, width, pixel format, linear size
		out.setInt32(8, 0x1 | 0x2 | 0x4 | 0x1000 | 0x80000);
		out.setInt32(12, height);
		out.setInt32(16, width);
		out.setInt32(20, blockBytes(width, height));
		out.setInt32(28, 1);
		out.setInt32(76, 32);
		out.setInt32(80, 0x4); // four-character code
		out.setInt32(84, 0x30315844); // "DX10"
		out.setInt32(108, 0x1000); // texture
		out.setInt32(128, 98); // DXGI_FORMAT_BC7_UNORM
		out.setInt32(132, 3); // 2D texture
		out.setInt32(140, 1); // array size
	}

	/**
	 * Encodes the blocks of `rgba` into `out` from `offset`, in rows of blocks top first. `firstBlockRow` and
	 * `blockRowCount` (all rows by default) encode part of the image, so several encoders can share one.
	 */
	public function encodeBlocks(rgba:Bytes, width:Int, height:Int, out:Bytes, offset:Int = 0, firstBlockRow:Int = 0, blockRowCount:Int = -1):Void
	{
		if (width <= 0 || height <= 0) return;
		if (rgba.length < width * height * 4) throw "rgba holds fewer than width * height pixels";
		var blocksWide = (width + 3) >> 2, blocksHigh = (height + 3) >> 2;
		var lastRow = blockRowCount < 0 ? blocksHigh : firstBlockRow + blockRowCount;
		if (lastRow > blocksHigh) lastRow = blocksHigh;
		if (out.length < offset + blocksWide * blocksHigh * BLOCK_BYTES) throw "out is too small for the blocks";
		for (blockY in firstBlockRow...lastRow)
		{
			for (blockX in 0...blocksWide)
			{
				load(rgba, width, height, blockX << 2, blockY << 2);
				encodeBlock();
				out.blit(offset + (blockY * blocksWide + blockX) * BLOCK_BYTES, block, 0, BLOCK_BYTES);
			}
		}
	}

	/** Copies a 4x4 block, repeating the last row and column past the image's edge. */
	inline function load(rgba:Bytes, width:Int, height:Int, x0:Int, y0:Int):Void
	{
		for (y in 0...4)
		{
			var sy = y0 + y < height ? y0 + y : height - 1;
			for (x in 0...4)
			{
				var sx = x0 + x < width ? x0 + x : width - 1;
				var source = (sy * width + sx) << 2, target = (y * 4 + x) << 2;
				pixels[target] = rgba.get(source);
				pixels[target + 1] = rgba.get(source + 1);
				pixels[target + 2] = rgba.get(source + 2);
				pixels[target + 3] = rgba.get(source + 3);
				var alpha = pixels[target + 3];
				colourWeights[y * 4 + x] = Std.int((alpha * alpha + 255) / 255);
			}
		}
	}

	function encodeBlock():Void
	{
		var transparent = true, opaque = true;
		for (i in 0...16)
		{
			var alpha = pixels[(i << 2) + 3];
			if (alpha != 0) transparent = false;
			if (alpha != 255) opaque = false;
		}
		if (transparent)
		{
			// Mode 6, both endpoints black and clear: what a shader reads where nothing is drawn
			block.fill(0, BLOCK_BYTES, 0);
			block.set(0, 0x40);
			return;
		}
		var error = encodeMode6();
		if (quality == Bc7Quality.FAST || error <= MODE1_THRESHOLD * 16 * FULL_WEIGHT) return;
		if (opaque) tryMode1(error);
		else tryMode5(error);
	}

	// Mode 6: one RGBA line, endpoints of 7 bits and a parity bit each, 4-bit indices

	function encodeMode6():Float
	{
		principalLine(4, 0xFFFF);
		var bestError = Math.POSITIVE_INFINITY;
		for (round in 0...3)
		{
			var improved = false;
			for (pbits in 0...4)
			{
				var error = fitMode6(pbits & 1, pbits >> 1);
				if (error < bestError)
				{
					bestError = error;
					bestPixelPbits = pbits;
					for (c in 0...4)
					{
						bestQuantLow[c] = quantLow[c];
						bestQuantHigh[c] = quantHigh[c];
					}
					for (i in 0...16) bestIndices[i] = indices[i];
					improved = true;
				}
			}
			if (!improved || bestError == 0 || round == 2) break;
			// Least squares: the endpoints that best fit the chosen steps, then quantise and choose again
			if (!refine(bestIndices, WEIGHTS4, 4, 0xFFFF)) break;
		}
		writeMode6(bestQuantLow, bestQuantHigh, bestPixelPbits & 1, bestPixelPbits >> 1, bestIndices);
		return bestError;
	}

	/** Quantises `low`/`high` with parity bits `p0`/`p1`, chooses each pixel's step and returns the squared error. */
	function fitMode6(p0:Int, p1:Int):Float
	{
		for (c in 0...4)
		{
			quantLow[c] = quantise7(low[c], p0);
			quantHigh[c] = quantise7(high[c], p1);
		}
		for (step in 0...16)
		{
			var w = WEIGHTS4[step];
			for (c in 0...4)
			{
				var e0 = (quantLow[c] << 1) | p0, e1 = (quantHigh[c] << 1) | p1;
				palette[(step << 2) + c] = ((64 - w) * e0 + w * e1 + 32) >> 6;
			}
		}
		var total = 0.0;
		for (i in 0...16)
		{
			var best = 0, bestDistance = 0x7FFFFFFF;
			var p = i << 2;
			for (step in 0...16)
			{
				var q = step << 2;
				var dr = pixels[p] - palette[q], dg = pixels[p + 1] - palette[q + 1];
				var db = pixels[p + 2] - palette[q + 2], da = pixels[p + 3] - palette[q + 3];
				var distance = colourWeights[i] * (dr * dr + dg * dg + db * db) + FULL_WEIGHT * da * da;
				if (distance < bestDistance)
				{
					bestDistance = distance;
					best = step;
				}
			}
			indices[i] = best;
			total += bestDistance;
		}
		return total;
	}

	static inline function quantise7(value:Float, pbit:Int):Int
	{
		var q = Math.round((value - pbit) / 2);
		return q < 0 ? 0 : (q > 127 ? 127 : q);
	}

	function writeMode6(q0:Vector<Int>, q1:Vector<Int>, p0:Int, p1:Int, steps:Vector<Int>):Void
	{
		// The first pixel's index is stored without its top bit, so it must be below 8: swap the ends if not
		var swap = steps[0] >= 8;
		block.fill(0, BLOCK_BYTES, 0);
		bitPosition = 0;
		putBits(1 << 6, 7);
		for (c in 0...4)
		{
			putBits(swap ? q1[c] : q0[c], 7);
			putBits(swap ? q0[c] : q1[c], 7);
		}
		putBits(swap ? p1 : p0, 1);
		putBits(swap ? p0 : p1, 1);
		for (i in 0...16)
		{
			var step = swap ? 15 - steps[i] : steps[i];
			putBits(step, i == 0 ? 3 : 4);
		}
	}

	// Mode 1: two subsets, RGB endpoints of 6 bits with a parity bit shared per subset, 3-bit indices, opaque

	function tryMode1(mode6Error:Float):Void
	{
		// Rank the partitions by how far their pixels lie from each subset's own line
		for (partition in 0...64)
		{
			var mask = PARTITIONS2[partition];
			candidateErrors[partition] = lineResidual(~mask & 0xFFFF) + lineResidual(mask);
		}
		var bestError = mode6Error, bestPartition = -1;
		for (_ in 0...MODE1_CANDIDATES)
		{
			var partition = 0, lowest = Math.POSITIVE_INFINITY;
			for (p in 0...64)
			{
				if (candidateErrors[p] < lowest)
				{
					lowest = candidateErrors[p];
					partition = p;
				}
			}
			if (lowest == Math.POSITIVE_INFINITY || lowest > bestError) break;
			candidateErrors[partition] = Math.POSITIVE_INFINITY;
			var error = fitMode1(partition);
			if (error < bestError)
			{
				bestError = error;
				bestPartition = partition;
				for (i in 0...6)
				{
					bestSubsetLow[i] = subsetLow[i];
					bestSubsetHigh[i] = subsetHigh[i];
				}
				bestSubsetPbits[0] = subsetPbits[0];
				bestSubsetPbits[1] = subsetPbits[1];
				for (i in 0...16) bestIndices[i] = mode1Indices[i];
			}
		}
		if (bestPartition >= 0) writeMode1(bestPartition);
	}

	/** Squared distance of the pixels in `mask` from their principal line, in RGB. */
	function lineResidual(mask:Int):Float
	{
		var count = principalLine(3, mask);
		if (count < 2) return 0.0;
		var trace = covariance[0] + covariance[5] + covariance[10];
		// The variance along the axis is axis . C . axis
		var along = 0.0;
		for (r in 0...3)
		{
			var row = 0.0;
			for (c in 0...3) row += covariance[r * 4 + c] * axis[c];
			along += axis[r] * row;
		}
		var residual = trace - along;
		return residual < 0 ? 0 : residual;
	}

	/** Fits both subsets of `partition`; returns the block's squared error, with endpoints and indices kept. */
	function fitMode1(partition:Int):Float
	{
		var mask = PARTITIONS2[partition];
		var total = 0.0;
		for (subset in 0...2)
		{
			var subsetMask = subset == 0 ? ~mask & 0xFFFF : mask;
			principalLine(3, subsetMask);
			var bestError = Math.POSITIVE_INFINITY;
			for (round in 0...3)
			{
				var improved = false;
				for (pbit in 0...2)
				{
					var error = fitSubset(subset, subsetMask, pbit);
					if (error < bestError)
					{
						bestError = error;
						improved = true;
						subsetPbits[subset] = pbit;
						for (c in 0...3)
						{
							subsetLow[subset * 3 + c] = quantLow[c];
							subsetHigh[subset * 3 + c] = quantHigh[c];
						}
						for (i in 0...16) if ((subsetMask >> i) & 1 != 0) mode1Indices[i] = indices[i];
					}
				}
				if (!improved || bestError == 0 || round == 2) break;
				if (!refine(mode1Indices, WEIGHTS3, 3, subsetMask)) break;
			}
			total += bestError;
		}
		return total;
	}

	function fitSubset(subset:Int, mask:Int, pbit:Int):Float
	{
		for (c in 0...3)
		{
			quantLow[c] = quantise6(low[c], pbit);
			quantHigh[c] = quantise6(high[c], pbit);
		}
		for (step in 0...8)
		{
			var w = WEIGHTS3[step];
			for (c in 0...3)
			{
				var e0 = expand7((quantLow[c] << 1) | pbit), e1 = expand7((quantHigh[c] << 1) | pbit);
				palette[(step << 2) + c] = ((64 - w) * e0 + w * e1 + 32) >> 6;
			}
		}
		var total = 0.0;
		for (i in 0...16)
		{
			if ((mask >> i) & 1 == 0) continue;
			var best = 0, bestDistance = 0x7FFFFFFF;
			var p = i << 2;
			for (step in 0...8)
			{
				var q = step << 2;
				var dr = pixels[p] - palette[q], dg = pixels[p + 1] - palette[q + 1], db = pixels[p + 2] - palette[q + 2];
				var distance = FULL_WEIGHT * (dr * dr + dg * dg + db * db);
				if (distance < bestDistance)
				{
					bestDistance = distance;
					best = step;
				}
			}
			indices[i] = best;
			total += bestDistance;
		}
		return total;
	}

	static inline function quantise6(value:Float, pbit:Int):Int
	{
		// Seven bits with the parity bit last, then widened to eight by repeating the top bit
		var q = Math.round((value * 127 / 255 - pbit) / 2);
		return q < 0 ? 0 : (q > 63 ? 63 : q);
	}

	static inline function expand7(value:Int):Int
	{
		return (value << 1) | (value >> 6);
	}

	function writeMode1(partition:Int):Void
	{
		var mask = PARTITIONS2[partition], anchor = ANCHORS2[partition];
		// Each subset's anchor index is stored without its top bit: swap that subset's ends if it is set
		var swap0 = bestIndices[0] >= 4, swap1 = bestIndices[anchor] >= 4;
		block.fill(0, BLOCK_BYTES, 0);
		bitPosition = 0;
		putBits(1 << 1, 2);
		putBits(partition, 6);
		for (c in 0...3)
		{
			for (subset in 0...2)
			{
				var swap = subset == 0 ? swap0 : swap1;
				var first = bestSubsetLow[subset * 3 + c], second = bestSubsetHigh[subset * 3 + c];
				putBits(swap ? second : first, 6);
				putBits(swap ? first : second, 6);
			}
		}
		putBits(bestSubsetPbits[0], 1);
		putBits(bestSubsetPbits[1], 1);
		for (i in 0...16)
		{
			var second = (mask >> i) & 1 != 0;
			var swap = second ? swap1 : swap0;
			var step = swap ? 7 - bestIndices[i] : bestIndices[i];
			putBits(step, i == 0 || i == anchor ? 2 : 3);
		}
	}

	// Mode 5: an RGB line with 7-bit endpoints and an alpha line with 8-bit ones, each with 2-bit indices of its own

	function tryMode5(mode6Error:Float):Void
	{
		principalLine(3, 0xFFFF);
		var colourError = Math.POSITIVE_INFINITY;
		for (round in 0...3)
		{
			var error = fitMode5Colour();
			if (error >= colourError) break;
			colourError = error;
			for (c in 0...3)
			{
				bestQuantLow[c] = quantLow[c];
				bestQuantHigh[c] = quantHigh[c];
			}
			for (i in 0...16) bestIndices[i] = indices[i];
			if (error == 0 || round == 2 || !refine(bestIndices, WEIGHTS2, 3, 0xFFFF)) break;
		}
		if (colourError >= mode6Error) return;
		var lowest = 255, highest = 0;
		for (i in 0...16)
		{
			var alpha = pixels[(i << 2) + 3];
			if (alpha < lowest) lowest = alpha;
			if (alpha > highest) highest = alpha;
		}
		low[3] = lowest;
		high[3] = highest;
		var alphaError = Math.POSITIVE_INFINITY;
		for (round in 0...3)
		{
			var error = fitMode5Alpha();
			if (error >= alphaError) break;
			alphaError = error;
			bestQuantLow[3] = quantLow[3];
			bestQuantHigh[3] = quantHigh[3];
			for (i in 0...16) bestAlphaIndices[i] = alphaIndices[i];
			if (error == 0 || round == 2 || !refineAlpha(bestAlphaIndices)) break;
		}
		if (colourError + alphaError < mode6Error) writeMode5();
	}

	function fitMode5Colour():Float
	{
		for (c in 0...3)
		{
			var q = Math.round(low[c] * 127 / 255);
			quantLow[c] = q < 0 ? 0 : (q > 127 ? 127 : q);
			q = Math.round(high[c] * 127 / 255);
			quantHigh[c] = q < 0 ? 0 : (q > 127 ? 127 : q);
		}
		for (step in 0...4)
		{
			var w = WEIGHTS2[step];
			for (c in 0...3) palette[(step << 2) + c] = ((64 - w) * expand7(quantLow[c]) + w * expand7(quantHigh[c]) + 32) >> 6;
		}
		var total = 0.0;
		for (i in 0...16)
		{
			var best = 0, bestDistance = 0x7FFFFFFF;
			var p = i << 2;
			for (step in 0...4)
			{
				var q = step << 2;
				var dr = pixels[p] - palette[q], dg = pixels[p + 1] - palette[q + 1], db = pixels[p + 2] - palette[q + 2];
				var distance = colourWeights[i] * (dr * dr + dg * dg + db * db);
				if (distance < bestDistance)
				{
					bestDistance = distance;
					best = step;
				}
			}
			indices[i] = best;
			total += bestDistance;
		}
		return total;
	}

	function fitMode5Alpha():Float
	{
		var a0 = Math.round(low[3]), a1 = Math.round(high[3]);
		quantLow[3] = a0 < 0 ? 0 : (a0 > 255 ? 255 : a0);
		quantHigh[3] = a1 < 0 ? 0 : (a1 > 255 ? 255 : a1);
		var total = 0.0;
		for (i in 0...16)
		{
			var alpha = pixels[(i << 2) + 3];
			var best = 0, bestDistance = 0x7FFFFFFF;
			for (step in 0...4)
			{
				var w = WEIGHTS2[step];
				var d = alpha - (((64 - w) * quantLow[3] + w * quantHigh[3] + 32) >> 6);
				if (d * d < bestDistance)
				{
					bestDistance = d * d;
					best = step;
				}
			}
			alphaIndices[i] = best;
			total += FULL_WEIGHT * bestDistance;
		}
		return total;
	}

	/** Least squares for the alpha line alone. */
	function refineAlpha(steps:Vector<Int>):Bool
	{
		var aa = 0.0, ab = 0.0, bb = 0.0, first = 0.0, second = 0.0;
		for (i in 0...16)
		{
			var t = WEIGHTS2[steps[i]] / 64.0, s = 1.0 - t, alpha = pixels[(i << 2) + 3];
			aa += s * s;
			ab += s * t;
			bb += t * t;
			first += s * alpha;
			second += t * alpha;
		}
		var determinant = aa * bb - ab * ab;
		if (Math.abs(determinant) < 1e-9) return false;
		low[3] = clamp((first * bb - second * ab) / determinant);
		high[3] = clamp((second * aa - first * ab) / determinant);
		return true;
	}

	function writeMode5():Void
	{
		// Each index set's first index is stored without its top bit: swap that line's ends if it is set
		var swapColour = bestIndices[0] >= 2, swapAlpha = bestAlphaIndices[0] >= 2;
		block.fill(0, BLOCK_BYTES, 0);
		bitPosition = 0;
		putBits(1 << 5, 6);
		putBits(0, 2); // no channel rotation
		for (c in 0...3)
		{
			putBits(swapColour ? bestQuantHigh[c] : bestQuantLow[c], 7);
			putBits(swapColour ? bestQuantLow[c] : bestQuantHigh[c], 7);
		}
		putBits(swapAlpha ? bestQuantHigh[3] : bestQuantLow[3], 8);
		putBits(swapAlpha ? bestQuantLow[3] : bestQuantHigh[3], 8);
		for (i in 0...16) putBits(swapColour ? 3 - bestIndices[i] : bestIndices[i], i == 0 ? 1 : 2);
		for (i in 0...16) putBits(swapAlpha ? 3 - bestAlphaIndices[i] : bestAlphaIndices[i], i == 0 ? 1 : 2);
	}

	// Shared fitting

	/**
	 * The principal axis of the pixels in `mask` over `channels` channels, by power iteration, and in `low`/`high`
	 * the ends of their spread along it. Pixels count by their colour weight, so the line follows what shows.
	 * Returns how many pixels there are.
	 */
	function principalLine(channels:Int, mask:Int):Int
	{
		var count = 0, total = 0.0;
		for (c in 0...4) mean[c] = 0;
		for (i in 0...16)
		{
			if ((mask >> i) & 1 == 0) continue;
			count++;
			var weight = colourWeights[i];
			total += weight;
			for (c in 0...channels) mean[c] += weight * pixels[(i << 2) + c];
		}
		if (count == 0)
		{
			for (c in 0...4) low[c] = high[c] = 0;
			return 0;
		}
		for (c in 0...channels) mean[c] /= total;
		for (k in 0...16) covariance[k] = 0;
		for (i in 0...16)
		{
			if ((mask >> i) & 1 == 0) continue;
			var weight = colourWeights[i] / FULL_WEIGHT;
			for (r in 0...channels)
			{
				var dr = (pixels[(i << 2) + r] - mean[r]) * weight;
				for (c in r...channels) covariance[r * 4 + c] += dr * (pixels[(i << 2) + c] - mean[c]);
			}
		}
		for (r in 0...channels) for (c in 0...r) covariance[r * 4 + c] = covariance[c * 4 + r];
		// Start from the largest variance's channel, which never starts orthogonal to a real spread
		var start = 0;
		for (c in 1...channels) if (covariance[c * 5] > covariance[start * 5]) start = c;
		for (c in 0...4) axis[c] = c == start ? 1.0 : 0.0;
		for (_ in 0...6)
		{
			var length = 0.0;
			for (r in 0...channels)
			{
				var sum = 0.0;
				for (c in 0...channels) sum += covariance[r * 4 + c] * axis[c];
				next[r] = sum;
				length += sum * sum;
			}
			if (length <= 1e-12) break;
			length = Math.sqrt(length);
			for (c in 0...channels) axis[c] = next[c] / length;
		}
		var lowest = Math.POSITIVE_INFINITY, highest = Math.NEGATIVE_INFINITY;
		for (i in 0...16)
		{
			if ((mask >> i) & 1 == 0) continue;
			var t = 0.0;
			for (c in 0...channels) t += (pixels[(i << 2) + c] - mean[c]) * axis[c];
			if (t < lowest) lowest = t;
			if (t > highest) highest = t;
		}
		for (c in 0...4)
		{
			if (c >= channels)
			{
				low[c] = high[c] = 255;
				continue;
			}
			low[c] = clamp(mean[c] + lowest * axis[c]);
			high[c] = clamp(mean[c] + highest * axis[c]);
		}
		return count;
	}

	/**
	 * Least squares: the endpoints in `low`/`high` that best fit the pixels in `mask` at the steps `steps` chose.
	 * False when the steps cannot tell the ends apart (all the same).
	 */
	function refine(steps:Vector<Int>, weights:Array<Int>, channels:Int, mask:Int):Bool
	{
		// Colour and alpha are fitted apart: colour by each pixel's weight, alpha by all alike
		var aa = 0.0, ab = 0.0, bb = 0.0, alphaAa = 0.0, alphaAb = 0.0, alphaBb = 0.0;
		for (c in 0...4)
		{
			next[c] = 0;
			mean[c] = 0;
		}
		for (i in 0...16)
		{
			if ((mask >> i) & 1 == 0) continue;
			var t = weights[steps[i]] / 64.0, s = 1.0 - t;
			var weight = colourWeights[i] / FULL_WEIGHT;
			aa += weight * s * s;
			ab += weight * s * t;
			bb += weight * t * t;
			alphaAa += s * s;
			alphaAb += s * t;
			alphaBb += t * t;
			for (c in 0...channels)
			{
				var value = pixels[(i << 2) + c] * (c == 3 ? 1.0 : weight);
				next[c] += s * value;
				mean[c] += t * value;
			}
		}
		var determinant = aa * bb - ab * ab, alphaDeterminant = alphaAa * alphaBb - alphaAb * alphaAb;
		if (Math.abs(determinant) < 1e-9 || (channels > 3 && Math.abs(alphaDeterminant) < 1e-9)) return false;
		for (c in 0...channels)
		{
			if (c == 3)
			{
				low[c] = clamp((next[c] * alphaBb - mean[c] * alphaAb) / alphaDeterminant);
				high[c] = clamp((mean[c] * alphaAa - next[c] * alphaAb) / alphaDeterminant);
			}
			else
			{
				low[c] = clamp((next[c] * bb - mean[c] * ab) / determinant);
				high[c] = clamp((mean[c] * aa - next[c] * ab) / determinant);
			}
		}
		return true;
	}

	static inline function clamp(value:Float):Float
	{
		return value < 0 ? 0 : (value > 255 ? 255 : value);
	}

	inline function putBits(value:Int, count:Int):Void
	{
		for (bit in 0...count)
		{
			if ((value >> bit) & 1 != 0)
			{
				var at = bitPosition + bit;
				block.set(at >> 3, block.get(at >> 3) | (1 << (at & 7)));
			}
		}
		bitPosition += count;
	}
}
