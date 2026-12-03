package cases.rendering;

import gx._internal.lime.rendering.GLRenderContext;
import gx.display.BlendMode;
import gx.display.Image;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.rendering.Painter;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import lime.graphics.opengl.GL;
import utest.Assert;
import utest.Test;

/** Isolated pages must not allocate 2D copies when their neighbors disappear or the blend changes. */
@:access(lime.graphics.opengl.GL)
@:access(gx._internal.lime.rendering.GLRenderContext)
class SingleArrayPageWebGlTest extends Test {
	public function testSinglePageUsesExistingArrayAcrossBlendBoundaries():Void {
		#if (js && html5)
		var canvas = js.Browser.document.createCanvasElement(); canvas.width = 32; canvas.height = 16;
		var native:Dynamic = canvas.getContext("webgl2");
		if (native == null) { Assert.pass(); return; }
		var previous = GL.context; GL.context = cast native;
		var context = new GLRenderContext(), painter = new Painter();
		var first = Texture.fromColor(8, 8, 0xFF0000), second = Texture.fromColor(8, 8, 0x00FF00);
		var family = new TextureArrayFamily("single-array-page");
		family.addTexture(first); family.addTexture(second);
		var root = new Sprite(), a = new Image(first), b = new Image(second);
		root.addChild(a); root.addChild(b); b.x = 16;
		var target = new RenderTexture(null, 32, 16, true, true, 1);
		function cleanup():Void {
			root.dispose(); target.dispose(); first.dispose(); second.dispose(); family.dispose(); context.dispose(); GL.context = previous;
		}
		try {
			if (!context.supportsTextureArrays()) { cleanup(); Assert.pass(); return; }
			for (blend in [BlendMode.NORMAL, BlendMode.ADD]) {
				a.blendMode = blend;
				for (neighbor in [true, false, true, false]) {
					b.visible = neighbor;
					painter.renderToTarget(root, context, target.renderTarget, 32, 16, new Matrix(), 1, 0, 1, true);
					Assert.notNull(context.textureArrayHandles.get(family));
					Assert.isNull(context.textureHandles.get(first.data));
					Assert.isNull(context.textureHandles.get(second.data));
					var pixels = context.captureRenderTarget(target.renderTarget);
					Assert.equals(0xFFFF0000, pixels.getPixel32(4, 4));
					Assert.equals(neighbor ? 0xFF00FF00 : 0xFF000000, pixels.getPixel32(20, 4));
					pixels.dispose(); Assert.equals(GL.NO_ERROR, GL.getError());
				}
			}
			// A device losing array capability must still render the same family through 2D fallback.
			context.textureArraysSupported = false;
			a.blendMode = BlendMode.NORMAL; b.visible = false;
			painter.renderToTarget(root, context, target.renderTarget, 32, 16, new Matrix(), 1, 0, 1, true);
			Assert.notNull(context.textureHandles.get(first.data));
			var fallback = context.captureRenderTarget(target.renderTarget);
			Assert.equals(0xFFFF0000, fallback.getPixel32(4, 4));
			Assert.equals(0xFF000000, fallback.getPixel32(20, 4));
			fallback.dispose(); Assert.equals(GL.NO_ERROR, GL.getError());
		} catch (error:Dynamic) { cleanup(); throw error; }
		cleanup();
		#end
	}

	/** A family too small for its array (`TextureArrayFamily.minimumLayers`), as a font's few pages are, takes the memory of its pages. */
	public function testAFamilyTooSmallForItsArrayGetsNone():Void {
		#if (js && html5)
		var canvas = js.Browser.document.createCanvasElement(); canvas.width = 32; canvas.height = 16;
		var native:Dynamic = canvas.getContext("webgl2");
		if (native == null) { Assert.pass(); return; }
		var previous = GL.context; GL.context = cast native;
		var context = new GLRenderContext(), painter = new Painter(), root = new Sprite();
		var pages = [for (color in [0xFF0000, 0x00FF00, 0x0000FF]) Texture.fromColor(8, 8, color)], family = new TextureArrayFamily("font");
		var target = new RenderTexture(null, 32, 16, true, true, 1);
		function draw(expected:Array<Int>):Void {
			painter.renderToTarget(root, context, target.renderTarget, 32, 16, new Matrix(), 1, 0, 1, true);
			var pixels = context.captureRenderTarget(target.renderTarget);
			Assert.same(expected, [for (i in 0...expected.length) pixels.getPixel32(i * 10 + 4, 4) & 0xFFFFFF]);
			pixels.dispose(); Assert.equals(GL.NO_ERROR, GL.getError());
		}
		family.minimumLayers = 3;
		if (context.supportsTextureArrays()) {
			family.addTexture(pages[0]);
			// Two of it are a batch, where one by itself is drawn from its picture anyway
			for (i in 0...2) root.addChild(new Image(pages[0])).x = i * 10;
			draw([0xFF0000, 0xFF0000]);
			Assert.isNull(context.textureArrayHandles.get(family));
			Assert.equals(8 * 8 * 4, context.getTextureMemoryStats().texture2DBytes);
			Assert.equals(0, context.getTextureMemoryStats().textureArrayBytes);
			// Once there are enough they have an array, which one of them by itself uses too
			family.addTexture(pages[1]); family.addTexture(pages[2]);
			root.removeChildren();
			for (i in 0...3) root.addChild(new Image(pages[i])).x = i * 10;
			draw([0xFF0000, 0x00FF00, 0x0000FF]);
			Assert.notNull(context.textureArrayHandles.get(family));
			root.removeChildren();
			family.minimumLayers = 5;
			for (i in 0...2) root.addChild(new Image(pages[2])).x = i * 10;
			draw([0x0000FF, 0x0000FF]);
			Assert.isNull(context.textureHandles.get(pages[2].data));
		} else Assert.pass();
		root.dispose(); target.dispose(); for (page in pages) page.dispose(); family.dispose(); context.dispose(); GL.context = previous;
		#end
	}

	/** Pages that went from the end of a family before it had an array take no memory in it. */
	public function testANewArrayHasNoLayersForWhatWent():Void {
		#if (js && html5)
		var canvas = js.Browser.document.createCanvasElement(); canvas.width = 32; canvas.height = 16;
		var native:Dynamic = canvas.getContext("webgl2");
		if (native == null) { Assert.pass(); return; }
		var previous = GL.context; GL.context = cast native;
		var context = new GLRenderContext(), painter = new Painter(), root = new Sprite();
		var pages = [for (color in [0xFF0000, 0x00FF00, 0x0000FF, 0xFFFFFF]) Texture.fromColor(8, 8, color)], family = new TextureArrayFamily("went");
		var target = new RenderTexture(null, 40, 16, true, true, 1);
		function draw(shown:Array<Int>, layers:Int):Void {
			root.removeChildren(0, -1, true);
			for (i in 0...shown.length) root.addChild(new Image(pages[shown[i]])).x = i * 10;
			painter.renderToTarget(root, context, target.renderTarget, 40, 16, new Matrix(), 1, 0, 1, true);
			var pixels = context.captureRenderTarget(target.renderTarget);
			Assert.same([for (page in shown) [0xFF0000, 0x00FF00, 0x0000FF, 0xFFFFFF][page]], [for (i in 0...shown.length) pixels.getPixel32(i * 10 + 4, 4) & 0xFFFFFF]);
			pixels.dispose(); Assert.equals(GL.NO_ERROR, GL.getError());
			Assert.equals(layers * 8 * 8 * 4, context.getTextureMemoryStats().textureArrayBytes);
		}
		if (context.supportsTextureArrays()) {
			for (page in pages) family.addTexture(page);
			family.removeTexture(pages[3]); family.removeTexture(pages[1]);
			// What went from between the others keeps its layer, for theirs would be other ones
			draw([0, 2], 3);
			// An array that is there stays as it is
			family.removeTexture(pages[2]);
			draw([0], 3);
			family.addTexture(pages[2]);
			draw([0, 2], 3);
		} else Assert.pass();
		root.dispose(); target.dispose(); for (page in pages) page.dispose(); family.dispose(); context.dispose(); GL.context = previous;
		#end
	}
}
