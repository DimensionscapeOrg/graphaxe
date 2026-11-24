package support;

import gx.display.DisplayObject;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.rendering.Painter;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import gx.textures.TextureOptions;
import haxe.io.Bytes;

/** Small pictures whose every pixel is different, so a wrong crop, flip or place always shows. */
class PictureFixture {
	public final width:Int;
	public final height:Int;
	public final pixels:Bytes;

	public function new(width:Int, height:Int, ?pixels:Bytes) {
		this.width = width;
		this.height = height;
		this.pixels = pixels != null ? pixels : Bytes.alloc(width * height * 4);
	}

	/** `width` by `height`, opaque inside `art` and clear outside it. No two opaque pixels are the same. **/
	public static function numbered(width:Int, height:Int, ?art:Rectangle, seed:Int = 1):PictureFixture {
		var picture = new PictureFixture(width, height);
		if (art == null) art = new Rectangle(0, 0, width, height);
		for (y in Std.int(art.y)...Std.int(art.bottom)) for (x in Std.int(art.x)...Std.int(art.right))
			picture.pixels.setInt32((y * width + x) * 4, 0xFF000000 | ((seed * 40 & 255) << 16) | ((y * 16 + 8 & 255) << 8) | (x * 16 + 8 & 255));
		return picture;
	}

	public function mirrored(flipX:Bool, flipY:Bool):PictureFixture {
		var picture = new PictureFixture(width, height);
		for (y in 0...height) for (x in 0...width)
			picture.set(x, y, get(flipX ? width - 1 - x : x, flipY ? height - 1 - y : y));
		return picture;
	}

	public function cut(x:Int, y:Int, w:Int, h:Int):PictureFixture {
		var picture = new PictureFixture(w, h);
		for (row in 0...h) picture.pixels.blit(row * w * 4, pixels, ((y + row) * width + x) * 4, w * 4);
		return picture;
	}

	/** Copies `other` in at (`x`, `y`). **/
	public function paste(other:PictureFixture, x:Int, y:Int):PictureFixture {
		for (row in 0...other.height) pixels.blit(((y + row) * width + x) * 4, other.pixels, row * other.width * 4, other.width * 4);
		return this;
	}

	public inline function get(x:Int, y:Int):Int return pixels.getInt32((y * width + x) * 4);

	public inline function set(x:Int, y:Int, value:Int):Void pixels.setInt32((y * width + x) * 4, value);

	public function texture():Texture return Texture.fromPixels(width, height, pixels.sub(0, pixels.length), new TextureOptions(1, false, false));

	/** What `node` draws in a `width` by `height` target, as hex, a row to a line. **/
	public static function drawn(painter:Painter, context:gx._internal.lime.rendering.GLRenderContext, node:DisplayObject, width:Int, height:Int):String {
		var root = new Sprite(), target = new RenderTexture(null, width, height, true, true, 1);
		root.addChild(node);
		painter.renderToTarget(root, context, target.renderTarget, width, height, new Matrix(), 1, 0, 1, true);
		var capture = context.captureRenderTarget(target.renderTarget), rows = [];
		for (y in 0...height) rows.push([for (x in 0...width) StringTools.hex(capture.getPixel32(x, y) & 0xFFFFFF, 6)].join(" "));
		capture.dispose();
		root.removeChild(node);
		root.dispose();
		target.dispose();
		return rows.join("\n");
	}
}
