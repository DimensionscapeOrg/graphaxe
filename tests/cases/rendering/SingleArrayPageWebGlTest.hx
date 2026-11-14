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
}
