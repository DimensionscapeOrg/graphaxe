package cases.rendering;

import gx._internal.lime.rendering.GLRenderContext;
import gx.display.Image;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.rendering.Painter;
import gx.textures.Bc7Encoder;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureSmoothing;
import lime.graphics.opengl.GL;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** An array of pictures in blocks (BC7) is made when it is first drawn, with nothing prepared, and made larger as more join. */
@:access(lime.graphics.opengl.GL)
@:access(gx._internal.lime.rendering.GLRenderContext)
class CompressedArrayWebGlTest extends Test {
	public function testItIsMadeAsItIsDrawn():Void {
		#if (js && html5)
		var canvas = js.Browser.document.createCanvasElement();
		canvas.width = 48;
		canvas.height = 16;
		var native:Dynamic = canvas.getContext("webgl2");
		if (native == null) {
			Assert.pass();
			return;
		}
		var previous = GL.context;
		GL.context = cast native;
		var context = new GLRenderContext(), painter = new Painter(), root = new Sprite(), target = new RenderTexture(null, 48, 16, true, true, 1);
		var family = new TextureArrayFamily("blocks"), colors = [0xFF0000, 0x00FF00, 0x0000FF], textures = [];
		for (color in colors) {
			var art = new PictureFixture(16, 16);
			// The bytes are red, green, blue and alpha
			for (y in 0...16) for (x in 0...16) art.set(x, y, 0xFF000000 | ((color & 0xFF) << 16) | (color & 0xFF00) | (color >> 16));
			textures.push(Texture.fromCompressedBytes(Bc7Encoder.encodeDds(art.pixels, 16, 16), "art.dds"));
		}
		context.prepareTextureUploads();
		if (context.supportsTextureArrays() && context.supportsPackedTextureFamily(textures[0].data.compressed.family)) {
			for (i => texture in textures) {
				family.addTexture(texture);
				var image = new Image(texture);
				image.textureSmoothing = TextureSmoothing.NONE;
				image.x = i * 16;
				root.addChild(image);
				if (i == 0) continue;
				painter.renderToTarget(root, context, target.renderTarget, 48, 16, new Matrix(), 1, 0, 1, true);
				Assert.notNull(context.textureArrayHandles.get(family));
				Assert.equals(1, painter.stats.drawCalls);
				var seen = context.captureRenderTarget(target.renderTarget);
				// Blocks keep a color to a step or two
				for (j in 0...i + 1) Assert.equals(colors[j] & 0xF8F8F8, seen.getPixel32(j * 16 + 8, 8) & 0xF8F8F8, 'picture $j of ${i + 1}: ' + StringTools.hex(seen.getPixel32(j * 16 + 8, 8)));
				seen.dispose();
			}
		} else Assert.pass();
		Assert.equals(GL.NO_ERROR, GL.getError());
		root.dispose();
		target.dispose();
		for (texture in textures) texture.dispose();
		family.dispose();
		context.dispose();
		GL.context = previous;
		#end
	}
}
