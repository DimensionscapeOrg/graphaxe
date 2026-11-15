package cases.rendering;

import gx._internal.lime.rendering.GLRenderContext;
import gx.display.Image;
import gx.display.MeshBatch;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.rendering.Painter;
import gx.rendering.TextureUploadSpec;
import gx.textures.Bc7Encoder;
import gx.textures.IRegionSource;
import gx.assets.PackedTextureVariantFamily;
import gx.textures.TextureOptions;
import gx.textures.RegionCache;
import gx.textures.RenderTexture;
import gx.textures.SubTexture;
import gx.textures.Texture;
import haxe.io.Bytes;
import lime.graphics.opengl.GL;
import utest.Assert;
import utest.Test;

/**
	`RegionCache` on WebGL2 with RGBA8 storage (exact pixels): a managed texture draws its fallback until its region is
	written, then the cache's copy; least recently drawn regions make room, recently drawn ones never do; the byte budget
	holds; a mesh batch re-adding a moved texture's quad picks up the move; context loss and removal restore fallbacks.
**/
@:access(lime.graphics.opengl.GL)
@:access(gx._internal.lime.rendering.GLRenderContext)
class RegionCacheWebGlTest extends Test {
	static inline final RED = 0xFFFF0000;
	static inline final BLACK = 0xFF000000;

	#if (js && html5)
	var previous:Dynamic;
	var context:GLRenderContext;
	var painter:Painter;
	var target:RenderTexture;
	var root:Sprite;
	var page:Texture;

	function setupGl(width:Int, height:Int):Bool {
		var canvas = js.Browser.document.createCanvasElement();
		canvas.width = width;
		canvas.height = height;
		var native:Dynamic = canvas.getContext("webgl2");
		if (native == null) return false;
		previous = GL.context;
		GL.context = cast native;
		context = new GLRenderContext();
		painter = new Painter();
		target = new RenderTexture(null, width, height, true, true, 1);
		root = new Sprite();
		// Every managed texture's fallback is a red page
		page = Texture.fromColor(64, 64, 0xFF0000);
		return true;
	}

	function cleanupGl():Void {
		root.dispose();
		target.dispose();
		page.dispose();
		context.dispose();
		GL.context = previous;
	}

	function render(w:Int, h:Int):Void {
		painter.renderToTarget(root, context, target.renderTarget, w, h, new Matrix(), 1, 0, 1, true);
	}

	function pixel(x:Int, y:Int):Int {
		var pixels = context.captureRenderTarget(target.renderTarget);
		var value = pixels.getPixel32(x, y);
		pixels.dispose();
		return value;
	}

	/** `actual` within BC7's quantization (a few steps a channel) of `expected`. **/
	function near(expected:Int, actual:Int, label:String):Void {
		var ok = true;
		for (shift in [0, 8, 16, 24]) if (Math.abs(((expected >>> shift) & 255) - ((actual >>> shift) & 255)) > 4) ok = false;
		Assert.isTrue(ok, '$label: expected ${StringTools.hex(expected, 8)}, got ${StringTools.hex(actual, 8)}');
	}

	/** A 16x16 texture on the red page, whose cached copy is `color`. **/
	function managed(cache:RegionCache, source:SolidSource, color:Int):Texture {
		var texture = new SubTexture(page.data, new Rectangle(0, 0, 16, 16));
		cache.add(texture, source, source.add(16, 16, color), 16, 16, 0, 0);
		return texture;
	}
	#end

	public function testFallbackThenResidentThenEviction():Void {
		#if (js && html5)
		if (!setupGl(48, 16)) { Assert.pass(); return; }
		var source = new SolidSource();
		// Room for two 16x16 slots
		var cache = new RegionCache(context, new TextureUploadSpec(32, 16));
		cache.attach(painter);
		var green = managed(cache, source, 0xFF00FF00), blue = managed(cache, source, 0xFF0000FF), white = managed(cache, source, 0xFFFFFFFF);
		var a = new Image(green), b = new Image(blue), c = new Image(white);
		b.x = 16;
		c.x = 32;
		root.addChild(a);
		root.addChild(b);
		root.addChild(c);
		try {
			c.visible = false;
			render(48, 16);
			Assert.equals(RED, pixel(4, 4), "a region draws its fallback until written");
			cache.update();
			Assert.equals(2, cache.lastUploads);
			Assert.isTrue(cache.isResident(green) && cache.isResident(blue));
			render(48, 16);
			Assert.equals(0xFF00FF00, pixel(4, 4), "then the cache's copy");
			Assert.equals(0xFF0000FF, pixel(20, 4));

			// White is drawn now, green and blue not: once they've gone two frames undrawn, the oldest makes room
			a.visible = b.visible = false;
			c.visible = true;
			render(48, 16);
			cache.update();
			Assert.isFalse(cache.isResident(white), "regions drawn this frame are kept");
			render(48, 16);
			cache.update();
			Assert.isFalse(cache.isResident(white), "and last frame");
			render(48, 16);
			cache.update();
			Assert.isTrue(cache.isResident(white));
			Assert.equals(1, cache.lastEvictions);
			render(48, 16);
			Assert.equals(0xFFFFFFFF, pixel(36, 4));

			// An evicted texture draws its fallback again
			var evicted = cache.isResident(green) ? b : a;
			evicted.visible = true;
			render(48, 16);
			Assert.equals(RED, pixel(Std.int(evicted.x) + 4, 4));
			Assert.equals(GL.NO_ERROR, GL.getError());
		} catch (error:Dynamic) {
			Assert.fail(Std.string(error));
		}
		cache.detach();
		cleanupGl();
		#else
		Assert.pass();
		#end
	}

	public function testRecentlyDrawnRegionsAreNeverEvicted():Void {
		#if (js && html5)
		if (!setupGl(32, 16)) { Assert.pass(); return; }
		var source = new SolidSource();
		// Room for one slot only
		var cache = new RegionCache(context, new TextureUploadSpec(16, 16));
		cache.attach(painter);
		var green = managed(cache, source, 0xFF00FF00), blue = managed(cache, source, 0xFF0000FF);
		var a = new Image(green), b = new Image(blue);
		b.x = 16;
		root.addChild(a);
		root.addChild(b);
		try {
			for (_ in 0...4) {
				render(32, 16);
				cache.update();
			}
			// Both drawn every frame: the first in stays, the other draws its fallback
			Assert.equals(1, cache.residentCount);
			Assert.equals(0, cache.totalEvictions);
			Assert.equals(1, cache.pendingCount);
			render(32, 16);
			Assert.isTrue(pixel(4, 4) == RED || pixel(20, 4) == RED);
		} catch (error:Dynamic) {
			Assert.fail(Std.string(error));
		}
		cache.detach();
		cleanupGl();
		#else
		Assert.pass();
		#end
	}

	public function testBudgetWritesAtLeastOneRegionAFrame():Void {
		#if (js && html5)
		if (!setupGl(48, 16)) { Assert.pass(); return; }
		var source = new SolidSource();
		var cache = new RegionCache(context, new TextureUploadSpec(64, 16), 1);
		cache.attach(painter);
		for (i in 0...3) {
			var image = new Image(managed(cache, source, 0xFF00FF00));
			image.x = i * 16;
			root.addChild(image);
		}
		try {
			render(48, 16);
			cache.update();
			Assert.equals(1, cache.lastUploads, "a 1-byte budget still writes one region");
			render(48, 16);
			cache.update();
			render(48, 16);
			cache.update();
			Assert.equals(3, cache.totalUploads);
			Assert.equals(0, cache.pendingCount);
		} catch (error:Dynamic) {
			Assert.fail(Std.string(error));
		}
		cache.detach();
		cleanupGl();
		#else
		Assert.pass();
		#end
	}

	public function testMeshBatchAndContextLossAndRemoval():Void {
		#if (js && html5)
		if (!setupGl(16, 16)) { Assert.pass(); return; }
		var source = new SolidSource();
		var cache = new RegionCache(context, new TextureUploadSpec(32, 32));
		cache.attach(painter);
		var green = managed(cache, source, 0xFF00FF00);
		// A part quad merged into a batch, as an Animate player draws its parts
		var quad = new Image(green), batch = new MeshBatch();
		batch.addMesh(quad, new Matrix());
		root.addChild(batch);
		try {
			render(16, 16);
			Assert.equals(RED, pixel(4, 4));
			// The batch reports only its material's texture; owners touch the parts themselves
			cache.touch(green);
			cache.update();
			Assert.isTrue(cache.isResident(green));
			batch.clear();
			batch.addMesh(quad, new Matrix());
			render(16, 16);
			Assert.equals(0xFF00FF00, pixel(4, 4), "re-adding the quad picks up the moved texture");

			// Context loss: everything back on its fallback until drawn again
			context.contextGeneration++;
			cache.update();
			Assert.isFalse(cache.isResident(green));
			batch.clear();
			batch.addMesh(quad, new Matrix());
			render(16, 16);
			Assert.equals(RED, pixel(4, 4));
			cache.touch(green);
			cache.update();
			Assert.isTrue(cache.isResident(green));

			cache.remove(green);
			Assert.isFalse(cache.manages(green));
			batch.clear();
			batch.addMesh(quad, new Matrix());
			render(16, 16);
			Assert.equals(RED, pixel(4, 4), "a removed texture is back on its fallback");
			Assert.equals(GL.NO_ERROR, GL.getError());
		} catch (error:Dynamic) {
			Assert.fail(Std.string(error));
		}
		cache.detach();
		cleanupGl();
		#else
		Assert.pass();
		#end
	}
	public function testGrowsUnderPressureAndTrimsBack():Void {
		#if (js && html5)
		if (!setupGl(32, 16)) { Assert.pass(); return; }
		var source = new SolidSource();
		// One slot, growable to two: both regions drawn every frame can't fit until it grows
		var cache = new RegionCache(context, new TextureUploadSpec(16, 16), 1 << 20, 32, 16);
		cache.attach(painter);
		var green = managed(cache, source, 0xFF00FF00), blue = managed(cache, source, 0xFF0000FF);
		var a = new Image(green), b = new Image(blue);
		b.x = 16;
		root.addChild(a);
		root.addChild(b);
		try {
			for (_ in 0...130) {
				render(32, 16);
				cache.update();
			}
			Assert.equals(1, cache.growths);
			Assert.equals(32, cache.width);
			Assert.equals(2, cache.residentCount, "both fit once it grew");
			render(32, 16);
			Assert.equals(0xFF00FF00, pixel(4, 4));
			Assert.equals(0xFF0000FF, pixel(20, 4));
			cache.trim();
			Assert.equals(16, cache.width);
			Assert.equals(0, cache.residentCount, "trimming puts everything back on its fallback");
			render(32, 16);
			Assert.equals(RED, pixel(4, 4));
			Assert.equals(GL.NO_ERROR, GL.getError());
		} catch (error:Dynamic) {
			Assert.fail(Std.string(error));
		}
		cache.detach();
		cleanupGl();
		#else
		Assert.pass();
		#end
	}

	public function testBc7RegionsAreWrittenBlockAligned():Void {
		#if (js && html5)
		if (!setupGl(32, 16)) { Assert.pass(); return; }
		var spec = new TextureUploadSpec(32, 16, new TextureOptions(1, false, false), PackedTextureVariantFamily.BC7, 0x8E8C);
		// Compressed support is known once the context is initialized
		context.prepareTextureUploads();
		if (!context.supportsTextureUpload(spec)) {
			cleanupGl();
			trace("Skipping the BC7 region cache check: BPTC unavailable.");
			Assert.pass();
			return;
		}
		var source = new SolidSource();
		source.bc7 = true;
		var cache = new RegionCache(context, spec);
		cache.attach(painter);
		var green = managed(cache, source, 0xFF00FF00), blue = managed(cache, source, 0xFF0000FF);
		var a = new Image(green), b = new Image(blue);
		b.x = 16;
		root.addChild(a);
		root.addChild(b);
		try {
			render(32, 16);
			cache.update();
			Assert.equals(2, cache.residentCount);
			render(32, 16);
			near(0xFF00FF00, pixel(8, 8), "a BC7 region at x 0");
			near(0xFF0000FF, pixel(24, 8), "and one at x 16 of the same row of blocks");
			Assert.equals(GL.NO_ERROR, GL.getError());
		} catch (error:Dynamic) {
			Assert.fail(Std.string(error));
		}
		cache.detach();
		cleanupGl();
		#else
		Assert.pass();
		#end
	}
}

/** Solid-colour regions held in memory, as RGBA8 rows (or BC7 blocks). **/
private class SolidSource implements IRegionSource {
	final regions:Array<Bytes> = [];
	public var bc7 = false;

	public function new() {}

	public function add(width:Int, height:Int, argb:Int):Int {
		var bytes = Bytes.alloc(width * height * 4);
		for (i in 0...width * height) {
			bytes.set(i * 4, (argb >> 16) & 255);
			bytes.set(i * 4 + 1, (argb >> 8) & 255);
			bytes.set(i * 4 + 2, argb & 255);
			bytes.set(i * 4 + 3, (argb >>> 24) & 255);
		}
		if (bc7) {
			var blocks = Bytes.alloc(Std.int(width / 4) * Std.int(height / 4) * Bc7Encoder.BLOCK_BYTES);
			new Bc7Encoder().encodeBlocks(bytes, width, height, blocks);
			bytes = blocks;
		}
		regions.push(bytes);
		return regions.length - 1;
	}

	public function byteLength(index:Int):Int {
		return regions[index].length;
	}

	public function read(index:Int, into:Bytes):Int {
		into.blit(0, regions[index], 0, regions[index].length);
		return regions[index].length;
	}

	public function close():Void {}
}
