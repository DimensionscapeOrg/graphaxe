package cases.text;

import gx.rendering.Painter;
import gx.text.BitmapFont;
import gx.text.TextField;
import gx.text.TextFormat;
import gx.textures.Texture;
import gx.textures.TextureOptions;
import gx.textures.TextureSmoothing;
import gx.utils.Align;
import haxe.io.Bytes;
import lime.graphics.opengl.GL;
import support.CountingContext;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** A field draws a bitmap font as the font says to, unless the field was told otherwise. */
@:access(gx.text.TextField)
@:access(gx.display.MeshBatch)
class BitmapFontSmoothingTest extends Test
{
	private static inline final SIZE:Int = 40;

	private var font:BitmapFont;
	private var texture:Texture;

	public function setup():Void
	{
		// An O, as thin at the top and bottom as letters are: less than two of its pixels.
		var pixels = Bytes.alloc(SIZE * SIZE * 4);
		for (y in 0...SIZE) for (x in 0...SIZE)
		{
			var dx = x + 0.5 - SIZE / 2, dy = y + 0.5 - SIZE / 2;
			var outside = 1 - Math.sqrt(dx * dx / 196 + dy * dy / 289), inside = 1 - Math.sqrt(dx * dx / 100 + dy * dy / 237);
			pixels.set((y * SIZE + x) * 4 + 3, outside >= 0 && inside <= 0 ? 255 : 0);
			for (c in 0...3) pixels.set((y * SIZE + x) * 4 + c, 255);
		}
		texture = Texture.fromPixels(SIZE, SIZE, pixels, new TextureOptions(1, true, false));
		font = new BitmapFont(texture, '<font><info face="ring" size="$SIZE"/><common lineHeight="$SIZE" base="$SIZE"/><chars count="1">'
			+ '<char id="79" x="0" y="0" width="$SIZE" height="$SIZE" xoffset="0" yoffset="0" xadvance="$SIZE"/></chars></font>');
		TextField.registerBitmapFont(font, "ring");
	}

	public function teardown():Void
	{
		TextField.unregisterBitmapFont("ring");
		texture.dispose();
	}

	private static function field(size:Float = 16):TextField
	{
		var f = new TextField(64, 64, "O", new TextFormat("ring", size, 0xFFFFFF, Align.LEFT, Align.TOP));
		f.setRequiresRecomposition();
		return f;
	}

	private static function smoothingOf(f:TextField):TextureSmoothing
		return f._renderer.primaryContentBatch.textureSmoothing;

	public function testAFieldDrawsAFontAsTheFontSays():Void
	{
		for (smoothing in [TextureSmoothing.NONE, TextureSmoothing.BILINEAR, TextureSmoothing.TRILINEAR])
		{
			font.smoothing = smoothing;
			var f = field();
			Assert.equals(smoothing, smoothingOf(f));
			f.text = "OO";
			Assert.equals(smoothing, smoothingOf(f));
			f.dispose();
		}
	}

	public function testAFieldThatIsToldIsDrawnAsItIsTold():Void
	{
		font.smoothing = TextureSmoothing.TRILINEAR;
		var f = field();
		f.textureSmoothing = TextureSmoothing.NONE;
		Assert.equals(TextureSmoothing.NONE, smoothingOf(f));
		f.text = "OO";
		Assert.equals(TextureSmoothing.NONE, smoothingOf(f));
		f.textureSmoothing = TextureSmoothing.BILINEAR;
		Assert.equals(TextureSmoothing.BILINEAR, smoothingOf(f));
		f.dispose();
	}

	public function testTheFontThatComesWithGraphaxeIsPixels():Void
	{
		var f = new TextField(64, 64, "O", new TextFormat(BitmapFont.MINI, 16, 0xFFFFFF, Align.LEFT, Align.TOP));
		f.setRequiresRecomposition();
		Assert.equals(TextureSmoothing.NONE, smoothingOf(f));
		f.dispose();
	}

	/** Drawn at less than half the size it's kept at, picking the nearest pixel of it leaves thin strokes out. */
	public function testLettersDrawnSmallAreWhole():Void
	{
		#if (js && html5)
		var broken = 0;
		for (size in [16, 17, 18, 22, 30]) for (place in [8.0, 8.3, 8.5, 8.8])
		{
			Assert.isTrue(isWhole(drawn(size, place, TextureSmoothing.BILINEAR)), '$size at $place, bilinear');
			Assert.isTrue(isWhole(drawn(size, place, TextureSmoothing.TRILINEAR)), '$size at $place, trilinear');
			if (!isWhole(drawn(size, place, TextureSmoothing.NONE))) broken++;
		}
		Assert.isTrue(broken > 2, '$broken broken to the nearest pixel, as all were drawn');
		#end
		Assert.pass();
	}

	#if (js && html5)
	private function drawn(size:Float, place:Float, smoothing:TextureSmoothing):Array<Array<Int>>
	{
		font.smoothing = smoothing;
		var canvas = js.Browser.document.createCanvasElement();
		canvas.width = canvas.height = 64;
		var previous = @:privateAccess GL.context;
		@:privateAccess GL.context = cast canvas.getContext("webgl");
		var context = new CountingContext(0), f = field(size);
		f.x = f.y = place;
		var picture = PictureFixture.drawn(new Painter(), context, f, 64, 64);
		f.dispose();
		context.dispose();
		@:privateAccess GL.context = previous;
		return [for (row in picture.split("\n")) [for (pixel in row.split(" ")) Std.parseInt("0x" + pixel.substr(0, 2))]];
	}

	/** Whether a ring has no way in from outside: nothing in it darker than a fifth of what it could be. */
	private static function isWhole(picture:Array<Array<Int>>):Bool
	{
		var left = 64, top = 64, right = 0, bottom = 0;
		for (y in 0...64) for (x in 0...64) if (picture[y][x] > 51)
		{
			if (x < left) left = x;
			if (x > right) right = x;
			if (y < top) top = y;
			if (y > bottom) bottom = y;
		}
		if (right <= left) return false;
		var middleX = (left + right) >> 1, middleY = (top + bottom) >> 1;
		var seen = new Map<Int, Bool>(), next = [0];
		while (next.length > 0)
		{
			var at = next.pop(), x = at % 64, y = Std.int(at / 64);
			if (seen.exists(at)) continue;
			seen.set(at, true);
			if (picture[y][x] > 51) continue;
			if (x == middleX && y == middleY) return false;
			if (x > 0) next.push(at - 1);
			if (x < 63) next.push(at + 1);
			if (y > 0) next.push(at - 64);
			if (y < 63) next.push(at + 64);
		}
		return true;
	}
	#end
}
