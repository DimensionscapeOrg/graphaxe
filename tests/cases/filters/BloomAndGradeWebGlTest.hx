package cases.filters;

import gx.GraphaxeConfig;
import gx._internal.lime.rendering.GLRenderContext;
import gx.display.BitmapData;
import gx.display.Quad;
import gx.display.Sprite;
import gx.filters.BloomFilter;
import gx.filters.ColorGradeFilter;
import gx.filters.FragmentFilter;
import gx.runtime.GraphaxeRuntime;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import lime.graphics.opengl.GL;
import utest.Assert;
import utest.Test;

/**
	BloomFilter and ColorGradeFilter on a 40x40 square at (20, 20) on an 80x80 target: bloom glows past a bright edge and
	not past a dark one, and leaves the picture alone at no intensity; a grade from a neutral table leaves colours as
	they were, from an inverting one inverts them, and blends by `amount`.
**/
@:access(lime.graphics.opengl.GL)
class BloomAndGradeWebGlTest extends Test
{
	public function testBloomGlowsPastABrightEdge():Void
	{
		forEachApi(function(render) {
			var plain = render(null, 0xFFFFFF);
			var bloomed = render(new BloomFilter(0.6, 0.1, 1.0, 2.0, 2), 0xFFFFFF);
			Assert.equals(0.0, alphaAt(plain, 63, 40), "nothing outside without bloom");
			Assert.isTrue(alphaAt(bloomed, 63, 40) > 0.05, "light just past the edge: " + alphaAt(bloomed, 63, 40));
			Assert.isTrue(alphaAt(bloomed, 63, 40) > alphaAt(bloomed, 70, 40), "fading with distance");
			Assert.equals(0xFFFFFFFF, bloomed.getPixel32(40, 40), "the white square stays white");
		});
	}

	public function testNothingBelowTheThresholdGlows():Void
	{
		forEachApi(function(render) {
			var plain = render(null, 0x404040);
			var bloomed = render(new BloomFilter(0.7, 0.1, 1.0, 2.0, 2), 0x404040);
			Assert.equals(0.0, alphaAt(bloomed, 63, 40), "a dark square doesn't glow");
			Assert.equals(plain.getPixel32(40, 40), bloomed.getPixel32(40, 40), "or change");
		});
	}

	public function testNoIntensityIsThePictureAsItWas():Void
	{
		forEachApi(function(render) {
			var plain = render(null, 0xFFFFFF);
			var bloomed = render(new BloomFilter(0.6, 0.1, 0.0, 2.0, 2), 0xFFFFFF);
			for (point in [[40, 40], [63, 40], [10, 10]])
				Assert.equals(plain.getPixel32(point[0], point[1]), bloomed.getPixel32(point[0], point[1]), 'at ${point[0]},${point[1]}');
		});
	}

	public function testANeutralTableLeavesColoursAlone():Void
	{
		forEachApi(function(render) {
			var plain = render(null, 0x3080C0);
			var graded = render(new ColorGradeFilter(table(16, c -> c), 16), 0x3080C0);
			assertClose(plain.getPixel32(40, 40), graded.getPixel32(40, 40), 3, "neutral");
		});
	}

	public function testAnInvertingTableInverts():Void
	{
		forEachApi(function(render) {
			var graded = render(new ColorGradeFilter(table(16, c -> [1 - c[0], 1 - c[1], 1 - c[2]]), 16), 0x3080C0);
			assertClose(0xFFCF7F3F, graded.getPixel32(40, 40), 4, "inverted");
			var half = render(new ColorGradeFilter(table(16, c -> [1 - c[0], 1 - c[1], 1 - c[2]]), 16, 0.0), 0x3080C0);
			assertClose(0xFF3080C0, half.getPixel32(40, 40), 2, "amount 0 is the original");
		});
	}

	/** A `size`-step table as a strip: blue slices left to right, red across each, green down. **/
	static function table(size:Int, grade:Array<Float>->Array<Float>):Texture
	{
		var strip = new BitmapData(size * size, size, true, 0);
		for (b in 0...size) for (g in 0...size) for (r in 0...size)
		{
			var out = grade([r / (size - 1), g / (size - 1), b / (size - 1)]);
			inline function byte(v:Float):Int return Std.int(Math.max(0, Math.min(255, Math.round(v * 255))));
			strip.setPixel32(b * size + r, g, 0xFF000000 | byte(out[0]) << 16 | byte(out[1]) << 8 | byte(out[2]));
		}
		return Texture.fromBitmapData(strip);
	}

	static function assertClose(expected:Int, actual:Int, tolerance:Int, what:String):Void
	{
		for (shift in [24, 16, 8, 0])
		{
			var e = (expected >>> shift) & 0xFF, a = (actual >>> shift) & 0xFF;
			Assert.isTrue(Math.abs(e - a) <= tolerance, '$what: expected ${StringTools.hex(expected, 8)}, got ${StringTools.hex(actual, 8)}');
		}
	}

	static function alphaAt(pixels:BitmapData, x:Int, y:Int):Float
	{
		return Math.round(((pixels.getPixel32(x, y) >>> 24) & 0xFF) / 255 * 1000) / 1000;
	}

	/** Calls `test` with a renderer for WebGL 1 and 2: the square in `color` with `filter` (or none), read back. **/
	static function forEachApi(test:(Null<FragmentFilter>->Int->BitmapData)->Void):Void
	{
		#if (js && html5)
		for (api in ["webgl", "webgl2"])
		{
			var canvas = js.Browser.document.createCanvasElement();
			canvas.width = 80;
			canvas.height = 80;
			var native:Dynamic = canvas.getContext(api);
			if (native == null)
			{
				Assert.pass();
				continue;
			}
			var previous = GL.context, previousRuntime = GraphaxeRuntime.current;
			GL.context = cast native;
			var context = new GLRenderContext(), root = new Sprite();
			var runtime = new GraphaxeRuntime(new GraphaxeConfig(80, 80), function() return root, context);
			var target = new RenderTexture(null, 80, 80, true, false, 1);
			var images:Array<BitmapData> = [];
			try
			{
				test(function(filter:Null<FragmentFilter>, color:Int):BitmapData {
					root.removeChildren();
					var subject = new Sprite();
					var square = new Quad(40, 40, color);
					square.x = square.y = 20;
					subject.addChild(square);
					subject.filter = filter;
					root.addChild(subject);
					runtime.renderToTexture(target, root, null, 1, true, 0x000000, 0);
					var image = context.captureRenderTarget(target.renderTarget);
					images.push(image);
					return image;
				});
			}
			catch (error:Dynamic)
			{
				Assert.fail('$api: $error');
			}
			for (image in images) image.dispose();
			target.dispose();
			runtime.dispose();
			@:privateAccess GraphaxeRuntime.__setCurrentRuntime(previousRuntime);
			GL.context = previous;
		}
		#else
		Assert.pass();
		#end
	}
}
