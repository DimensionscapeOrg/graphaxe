package cases.filters;

import gx.GraphaxeConfig;
import gx._internal.lime.rendering.GLRenderContext;
import gx.display.BitmapData;
import gx.display.BlendMode;
import gx.display.Quad;
import gx.display.Sprite;
import gx.filters.BackdropBlurFilter;
import gx.filters.FragmentFilter;
import gx.runtime.GraphaxeRuntime;
import gx.textures.RenderTexture;
import lime.graphics.opengl.GL;
import utest.Assert;
import utest.Test;

/**
	`DisplayObject.backdropFilter` with a `BackdropBlurFilter`: a 64x64 panel at (32, 16) over red and blue stripes
	2 px wide, with a white 8x8 square of its own at its top-left corner.
**/
@:access(lime.graphics.opengl.GL)
class BackdropFilterWebGlTest extends Test
{
	static inline var RED = 0xFFFF0000;
	static inline var BLUE = 0xFF0000FF;
	static inline var GREEN = 0xFF00FF00;

	public function testTheBackdropIsBlurredUnderTheContent():Void
	{
		forEachApi(function(scene) {
			var plain = scene(null).draw();
			Assert.isTrue(isStripe(plain.pixels.getPixel32(64, 48)), "no glass: stripes");
			var glass = scene(new BackdropBlurFilter(8)).draw();
			var middle = glass.pixels.getPixel32(64, 48);
			Assert.isTrue(blended(middle), "blurred to purple: " + hex(middle));
			Assert.equals(0xFFFFFFFF, glass.pixels.getPixel32(34, 18), "the panel's own content over the glass");
			Assert.isTrue(isStripe(glass.pixels.getPixel32(10, 48)) && isStripe(glass.pixels.getPixel32(110, 48)), "outside the panel: stripes");
		});
	}

	public function testTintAndRoundedCorners():Void
	{
		forEachApi(function(scene) {
			var tinted = scene(new BackdropBlurFilter(8, 0x00FF00, 1.0, 1.0, 16)).draw();
			Assert.equals(GREEN, tinted.pixels.getPixel32(64, 48), "tinted");
			Assert.isTrue(isStripe(tinted.pixels.getPixel32(33, 79)), "outside the bottom-left corner's curve: stripes, " + hex(tinted.pixels.getPixel32(33, 79)));
			Assert.equals(GREEN, tinted.pixels.getPixel32(40, 48), "inside the edge");
			var grey = scene(new BackdropBlurFilter(8, 0xFFFFFF, 0.0, 0.0)).draw().pixels.getPixel32(64, 48);
			Assert.isTrue(Math.abs(((grey >> 16) & 0xFF) - (grey & 0xFF)) <= 2 && Math.abs(((grey >> 8) & 0xFF) - (grey & 0xFF)) <= 2, "saturation 0 is grey: " + hex(grey));
		});
	}

	public function testAMaskShapesTheGlass():Void
	{
		forEachApi(function(scene) {
			var setup = scene(new BackdropBlurFilter(8, 0x00FF00, 1.0));
			var mask = new Quad(32, 64, 0xFFFFFF);
			setup.panel.addChild(mask);
			setup.panel.mask = mask;
			var pixels = setup.draw().pixels;
			Assert.equals(GREEN, pixels.getPixel32(48, 48), "inside the mask");
			Assert.isTrue(isStripe(pixels.getPixel32(80, 48)), "outside it: stripes, " + hex(pixels.getPixel32(80, 48)));
		});
	}

	public function testUnderAFilteredAncestorTheBackdropIsWhatItDrew():Void
	{
		forEachApi(function(scene) {
			var setup = scene(new BackdropBlurFilter(8));
			// Move the stripes and the panel into a filtered container, as a filtered screen would hold them
			var holder = new Sprite();
			holder.filter = new FragmentFilter();
			while (setup.root.numChildren > 0) holder.addChild(setup.root.getChildAt(0));
			setup.root.addChild(holder);
			var middle = setup.draw().pixels.getPixel32(64, 48);
			Assert.isTrue(blended(middle), "still blurred: " + hex(middle));
		});
	}

	/** A backdrop is read where it lies: put back as it is, nothing changes, in a target that is stored either way up. */
	public function testTheBackdropIsTheRightWayUp():Void
	{
		forEachApi(function(scene) {
			for (held in [false, true]) for (blend in [null, BlendMode.DIFFERENCE, BlendMode.EXCLUSION])
			{
				var setup = scene(null), holder = new Sprite();
				// Off the middle, so that turning the picture over shows
				for (y in 0...5)
				{
					var band = new Quad(128, 7, 0x203040 * (y + 1));
					band.y = 13 + y * 9;
					setup.root.addChildAt(band, 64 + y);
				}
				if (held)
				{
					holder.filter = new FragmentFilter();
					while (setup.root.numChildren > 0) holder.addChild(setup.root.getChildAt(0));
					setup.root.addChild(holder);
				}
				var before = setup.draw().pixels;
				if (blend == null) setup.panel.backdropFilter = new FragmentFilter();
				else
				{
					// What is black takes nothing off and adds nothing
					var group = new Sprite();
					group.addChild(new Quad(4, 4, 0x000000));
					group.addChild(new Quad(4, 4, 0x000000)).y = 50;
					group.x = 40;
					group.y = 20;
					group.blendMode = blend;
					setup.panel.parent.addChild(group);
				}
				var after = setup.draw().pixels, wrong = 0;
				for (y in 0...96) for (x in 0...128) if (before.getPixel32(x, y) != after.getPixel32(x, y)) wrong++;
				Assert.equals(0, wrong, '${blend == null ? "a backdrop filter" : blend}, ${held ? "in a filtered container" : "in the scene"}');
			}
		});
	}

	public function testUnsetCostsNothingAndSetCostsAFewDraws():Void
	{
		forEachApi(function(scene) {
			var setup = scene(null);
			var baseline = setup.draw().drawCalls;
			setup.panel.backdropFilter = new BackdropBlurFilter(8);
			var withGlass = setup.draw().drawCalls;
			setup.panel.backdropFilter = null;
			Assert.equals(baseline, setup.draw().drawCalls, "unset: as before");
			Assert.isTrue(withGlass > baseline && withGlass - baseline <= 12, 'set: ${withGlass - baseline} more draws');
		});
	}

	static function isStripe(pixel:Int):Bool
	{
		return pixel == RED || pixel == BLUE;
	}

	static function blended(pixel:Int):Bool
	{
		var red = (pixel >> 16) & 0xFF, blue = pixel & 0xFF;
		return red > 90 && red < 165 && blue > 90 && blue < 165 && (pixel >> 8) & 0xFF < 16;
	}

	static function hex(pixel:Int):String
	{
		return StringTools.hex(pixel, 8);
	}

	/** Calls `test` with a scene maker for WebGL 1 and 2: stripes, and the panel with `filter` as its backdrop filter. */
	static function forEachApi(test:(Null<FragmentFilter>->Scene)->Void):Void
	{
		#if (js && html5)
		for (api in ["webgl", "webgl2"])
		{
			var canvas = js.Browser.document.createCanvasElement();
			canvas.width = 128;
			canvas.height = 96;
			var native:Dynamic = canvas.getContext(api);
			if (native == null)
			{
				Assert.pass();
				continue;
			}
			var previous = GL.context, previousRuntime = GraphaxeRuntime.current;
			GL.context = cast native;
			var context = new GLRenderContext(), root = new Sprite();
			var runtime = new GraphaxeRuntime(new GraphaxeConfig(128, 96), function() return root, context);
			var target = new RenderTexture(null, 128, 96, true, false, 1);
			var scenes:Array<Scene> = [];
			try
			{
				test(function(filter:Null<FragmentFilter>):Scene {
					root.removeChildren();
					for (x in 0...64)
					{
						var stripe = new Quad(2, 96, x % 2 == 0 ? 0xFF0000 : 0x0000FF);
						stripe.x = x * 2;
						root.addChild(stripe);
					}
					var panel = new Sprite();
					panel.x = 32;
					panel.y = 16;
					// The panel's size comes from a clear quad; its own content is the white corner
					panel.addChild(new Quad(64, 64, 0x000000));
					panel.getChildAt(0).alpha = 0.001;
					panel.addChild(new Quad(8, 8, 0xFFFFFF));
					panel.backdropFilter = filter;
					root.addChild(panel);
					var scene = new Scene(runtime, context, target, root, panel);
					scenes.push(scene);
					return scene;
				});
			}
			catch (error:Dynamic)
			{
				Assert.fail('$api: $error');
			}
			for (scene in scenes) scene.dispose();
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

private class Scene
{
	public var root:Sprite;
	public var panel:Sprite;

	var runtime:GraphaxeRuntime;
	var context:GLRenderContext;
	var target:RenderTexture;
	var images:Array<BitmapData> = [];

	public function new(runtime:GraphaxeRuntime, context:GLRenderContext, target:RenderTexture, root:Sprite, panel:Sprite)
	{
		this.runtime = runtime;
		this.context = context;
		this.target = target;
		this.root = root;
		this.panel = panel;
	}

	public function draw():{pixels:BitmapData, drawCalls:Int}
	{
		var stats = runtime.renderToTexture(target, root, null, 1, true, 0x000000, 1);
		var image = context.captureRenderTarget(target.renderTarget);
		images.push(image);
		return {pixels: image, drawCalls: stats.drawCalls};
	}

	public function dispose():Void
	{
		for (image in images) image.dispose();
	}
}
