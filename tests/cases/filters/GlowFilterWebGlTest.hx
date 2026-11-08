package cases.filters;

import gx.GraphaxeConfig;
import gx._internal.lime.rendering.GLRenderContext;
import gx.display.BitmapData;
import gx.display.CacheMode;
import gx.display.DisplayObject;
import gx.display.Quad;
import gx.display.Sprite;
import gx.filters.BlurFilter;
import gx.filters.GlowFilter;
import gx.rendering.RenderContext;
import gx.runtime.GraphaxeRuntime;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import lime.graphics.opengl.GL;
import utest.Assert;
import utest.Test;

/**
	GlowFilter against OpenFL's: the glow's edge where OpenFL draws filters on the CPU (as a text field
	gets them), strength and alpha as OpenFL's GPU glow uses them, inner and knockout glows, a glow kept in a source cache and one inside a filtered object.
	The subject is a 40x40 white square at (20, 20) on a transparent 80x80 target; its right edge is at x = 60.
**/
@:access(lime.graphics.opengl.GL)
class GlowFilterWebGlTest extends Test
{
	public function testOuterGlowMatchesOpenFLAtFivePixelsMediumQuality():Void
	{
		var blur = BlurFilter.blurForOpenFL(5, 2);
		var reference = openFLEdge(5, 2);
		forEachApi(function(render) {
			var pixels = render(new GlowFilter(0xFFFFFF, 1, blur, blur, 1));
			for (d in 0...4)
			{
				var alpha = alphaAt(pixels, 60 + d, 40);
				Assert.isTrue(Math.abs(alpha - reference[d]) <= 0.035, '${d + 1} px out: $alpha, OpenFL ${reference[d]}');
			}
			Assert.equals(0.0, alphaAt(pixels, 66, 40), "nothing past the blur");
			Assert.equals(0xFFFFFFFF, pixels.getPixel32(40, 40), "the object over its glow");
		});
	}

	public function testStrengthMakesASolidOutlineAndAlphaCapsIt():Void
	{
		var blur = BlurFilter.blurForOpenFL(5, 2);
		forEachApi(function(render) {
			var solid = render(new GlowFilter(0x00CCFF, 1, blur, blur, 210));
			for (x in 60...63) Assert.equals(0xFF00CCFF, solid.getPixel32(x, 40), 'solid at x $x');
			var capped = render(new GlowFilter(0x00CCFF, 0.5, blur, blur, 210));
			Assert.isTrue(Math.abs(alphaAt(capped, 61, 40) - 0.5) <= 0.01, "alpha caps the glow: " + alphaAt(capped, 61, 40));
		});
	}

	public function testInnerGlowStaysInsideOverTheObject():Void
	{
		var blur = BlurFilter.blurForOpenFL(5, 2);
		forEachApi(function(render) {
			var pixels = render(new GlowFilter(0xFF0000, 1, blur, blur, 1, true));
			Assert.equals(0xFFFFFFFF, pixels.getPixel32(40, 40), "the middle is untouched");
			var edge = pixels.getPixel32(59, 40);
			Assert.isTrue(edge >>> 24 == 0xFF && (edge & 0xFF) < 0xD0 && (edge >> 16) & 0xFF == 0xFF, "red inside the edge: " + StringTools.hex(edge, 8));
			Assert.equals(0.0, alphaAt(pixels, 61, 40), "nothing outside");
		});
	}

	public function testKnockoutLeavesOnlyTheGlow():Void
	{
		var blur = BlurFilter.blurForOpenFL(5, 1);
		forEachApi(function(render) {
			// The week label's: a dark inner glow, the label itself knocked out
			var inner = render(new GlowFilter(0x1A1C24, 1, blur, blur, 3.13, true, true));
			Assert.equals(0.0, alphaAt(inner, 40, 40), "the middle is knocked out");
			Assert.isTrue(alphaAt(inner, 59, 40) > 0.5, "the inner edge glows: " + alphaAt(inner, 59, 40));
			Assert.equals(0x1A1C24, inner.getPixel32(59, 40) & 0xFFFFFF, "in the glow's colour");
			Assert.equals(0.0, alphaAt(inner, 61, 40), "nothing outside");
			var outer = render(new GlowFilter(0xFFFFFF, 1, blur, blur, 1, false, true));
			Assert.equals(0.0, alphaAt(outer, 40, 40), "the object is cut out of an outer glow");
			Assert.isTrue(alphaAt(outer, 60, 40) > 0.2, "which still glows outside: " + alphaAt(outer, 60, 40));
		});
	}

	public function testASourceCacheRunsTheGlowOnce():Void
	{
		forEachApi(function(render) {
			var glow = new CountingGlow();
			var label = new Sprite();
			label.cacheMode = CacheMode.SOURCE;
			var first = render(glow, label);
			for (_ in 0...3) render(glow, label, false);
			Assert.equals(1, glow.runs, "one glow for four frames");
			Assert.equals(first.getPixel32(61, 40), render(glow, label, false).getPixel32(61, 40), "the cached glow is the glow");
			glow.color = 0xFF0000;
			glow.setRequiresRedraw();
			var recoloured = render(glow, label, false);
			Assert.equals(2, glow.runs, "a changed glow runs again");
			var colour = recoloured.getPixel32(61, 40);
			Assert.isTrue((colour >> 16) & 0xFF >= 0xF0 && colour & 0xFFFF == 0, "in its new colour: " + StringTools.hex(colour, 8));
		});
	}

	public function testACacheClippedToTheTargetStaysTargetSized():Void
	{
		forEachApi(function(render) {
			var plain = render(new CountingGlow());
			var glow = new CountingGlow();
			var list = new Sprite();
			list.cacheMode = CacheMode.SOURCE;
			list.cacheClipsToTarget = true;
			var clipped = render(glow, list);
			// Content far off the target: the whole of it would need a cache thousands of pixels wide
			var far = new Quad(40, 40, 0x00FF00);
			far.x = 5000;
			list.addChild(far);
			clipped = render(glow, list, false);
			var bounds:gx.math.Rectangle = @:privateAccess list._sourceCacheBounds;
			Assert.isTrue(bounds.width <= 80 * 1.5 + 128 && bounds.height <= 80 * 1.5 + 128, 'target-sized: $bounds');
			for (point in [[40, 40], [61, 40], [40, 61], [19, 40], [10, 10]])
				Assert.equals(plain.getPixel32(point[0], point[1]), clipped.getPixel32(point[0], point[1]), 'at ${point[0]},${point[1]}');
			var runs = glow.runs;
			list.x = 10;
			var moved = render(glow, list, false);
			Assert.equals(runs, glow.runs, "moving within the slack keeps the cache");
			Assert.equals(plain.getPixel32(61, 40), moved.getPixel32(71, 40), "which moves with the list");
			list.x = -4980;
			var other = render(glow, list, false);
			Assert.isTrue(@:privateAccess list._sourceCacheBounds.x >= 4000, "moving past it draws the cache again, around what's now on the target");
			Assert.equals(0xFF00FF00, other.getPixel32(40, 20), "now around the far content");
			list.x = -20000;
			render(glow, list, false);
			Assert.isNull(@:privateAccess list._sourceCacheTexture, "nothing on the target, no cache");
		});
	}

	public function testAGlowInsideAFilteredObjectKeepsItsPlace():Void
	{
		forEachApi(function(render) {
			var plain = render(new CountingGlow());
			// The outer capture grows to hold the inner glow, which reaches past the content
			var outer = new Sprite();
			outer.filter = new gx.filters.FragmentFilter();
			var nested = render(new CountingGlow(), outer);
			for (point in [[40, 40], [61, 40], [40, 61], [19, 40], [10, 10]])
				Assert.equals(plain.getPixel32(point[0], point[1]), nested.getPixel32(point[0], point[1]), 'at ${point[0]},${point[1]}');
		});
	}

	/** The coverage just outside an edge after OpenFL's CPU blur: `quality` rounds of a stack blur (a tent) of radius `round(pixels) / 2`. */
	static function openFLEdge(pixels:Float, quality:Int):Array<Float>
	{
		var radius = Std.int(Math.round(pixels)) >> 1;
		var tent = [for (k in -radius...radius + 1) radius + 1.0 - Math.abs(k)];
		var kernel = [1.0];
		for (_ in 0...quality)
		{
			var next = [for (_ in 0...kernel.length + tent.length - 1) 0.0];
			for (i in 0...kernel.length) for (j in 0...tent.length) next[i + j] += kernel[i] * tent[j];
			kernel = next;
		}
		var total = 0.0;
		for (weight in kernel) total += weight;
		var half = kernel.length >> 1;
		// d px outside: the weights of the taps that land inside
		return [for (d in 1...5) {
			var inside = 0.0;
			for (k in 0...kernel.length) if (k - half <= -d) inside += kernel[k];
			inside / total;
		}];
	}

	static function alphaAt(pixels:BitmapData, x:Int, y:Int):Float
	{
		return Math.round(((pixels.getPixel32(x, y) >>> 24) & 0xFF) / 255 * 1000) / 1000;
	}

	/**
		Calls `test` with a renderer for WebGL 1 and 2. It draws the subject with `filter` inside `holder` (a new sprite
		unless given; a fresh subject unless `rebuild` is false) and reads the pixels back.
	**/
	static function forEachApi(test:(GlowFilter->?Sprite->?Bool->BitmapData)->Void):Void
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
				test(function(filter:GlowFilter, ?holder:Sprite, ?rebuild:Bool):BitmapData {
					if (rebuild != false)
					{
						root.removeChildren();
						var outer = holder != null ? holder : new Sprite();
						outer.removeChildren();
						var subject = new Sprite();
						var square = new Quad(40, 40, 0xFFFFFF);
						square.x = square.y = 20;
						subject.addChild(square);
						subject.filter = filter;
						outer.addChild(subject);
						root.addChild(outer);
					}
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

/** Counts the times it runs. */
private class CountingGlow extends GlowFilter
{
	public var runs = 0;

	public function new()
	{
		super(0xFFFFFF, 1, BlurFilter.blurForOpenFL(5, 2), BlurFilter.blurForOpenFL(5, 2), 1);
	}

	override public function process(context:RenderContext, runtime:GraphaxeRuntime, input:Texture, width:Int, height:Int):Texture
	{
		runs++;
		return super.process(context, runtime, input, width, height);
	}
}
