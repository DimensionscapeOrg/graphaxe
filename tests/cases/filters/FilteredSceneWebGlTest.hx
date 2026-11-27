package cases.filters;

import gx.GraphaxeConfig;
import gx._internal.lime.rendering.GLRenderContext;
import gx.display.BitmapData;
import gx.display.DisplayObject;
import gx.display.Quad;
import gx.display.Sprite;
import gx.filters.FragmentFilter;
import gx.filters.GlowFilter;
import gx.math.Rectangle;
import gx.runtime.GraphaxeRuntime;
import gx.textures.RenderTexture;
import lime.graphics.opengl.GL;
import utest.Assert;
import utest.Test;

/**
	A filter on a scene that fills the target doesn't measure all that is in it, and draws what it would have: each scene is
	drawn with its ground first, which fills the target and ends the measuring, and with its ground measured last, which
	can't, and the two pictures are compared.
**/
@:access(lime.graphics.opengl.GL)
class FilteredSceneWebGlTest extends Test
{
	static inline var SIZE = 48;

	public function testAWholeScene():Void
	{
		compare(function(scene) scene.filter = new Probe(0));
	}

	public function testAClippedScene():Void
	{
		compare(function(scene) {
			scene.filter = new Probe(0);
			scene.clipRect = new Rectangle(0, 0, SIZE, SIZE);
		});
	}

	public function testASceneClippedToPartOfTheTarget():Void
	{
		compare(function(scene) {
			scene.filter = new Probe(3);
			scene.clipRect = new Rectangle(8, 12, 20, 24);
		});
	}

	public function testASceneClippedPastTheTarget():Void
	{
		compare(function(scene) {
			scene.filter = new Probe(3);
			scene.clipRect = new Rectangle(-30, 20, 60, 60);
		});
	}

	public function testPaddingAtTheEdges():Void
	{
		compare(function(scene) scene.filter = new Probe(5));
	}

	public function testAMovedAndScaledScene():Void
	{
		compare(function(scene) {
			scene.filter = new Probe(2);
			scene.x = -7.5;
			scene.y = 3;
			scene.scaleX = 1.5;
			scene.scaleY = 0.75;
		}, false);
	}

	public function testATurnedScene():Void
	{
		compare(function(scene) {
			scene.filter = new Probe(0);
			scene.x = 24;
			scene.y = -10;
			scene.rotation = 0.6;
		});
	}

	public function testAFilterInsideTheScene():Void
	{
		compare(function(scene) {
			scene.filter = new Probe(0);
			scene.getChildAt(2).filter = new GlowFilter(0x00FF00, 1, 4, 4);
		});
	}

	public function testGroundThatEndsShortOfTheTarget():Void
	{
		// What is past it is measured, however little is
		for (ground in [new Rectangle(4, 4, 40, 40), new Rectangle(-200, -200, 247, 400), new Rectangle(1, -200, 400, 400)])
		{
			compare(function(scene) scene.filter = new Probe(0), false, ground);
			compare(function(scene) {
				scene.filter = new Probe(3);
				scene.clipRect = new Rectangle(0, 0, SIZE, SIZE);
			}, false, ground);
		}
	}

	public function testGroundThatEndsWhereTheClipRectangleDoes():Void
	{
		compare(function(scene) {
			scene.filter = new Probe(3);
			scene.clipRect = new Rectangle(8, 12, 20, 24);
		}, true, new Rectangle(8, 12, 20, 24));
	}

	public function testGroundThatEndsWithinThePadding():Void
	{
		// It fills the target, but what is just past it still bleeds in
		compare(function(scene) scene.filter = new Probe(8), false, new Rectangle(-1, -1, SIZE + 2, SIZE + 2));
	}

	static function compare(setUp:Sprite->Void, stops = true, ?ground:Rectangle):Void
	{
		#if (js && html5)
		for (api in ["webgl", "webgl2"])
		{
			var canvas = js.Browser.document.createCanvasElement();
			canvas.width = canvas.height = SIZE;
			var native:Dynamic = canvas.getContext(api);
			if (native == null)
			{
				Assert.pass();
				continue;
			}
			var previous = GL.context, previousRuntime = GraphaxeRuntime.current;
			GL.context = cast native;
			var context = new GLRenderContext(), root = new Sprite();
			var runtime = new GraphaxeRuntime(new GraphaxeConfig(SIZE, SIZE), function() return root, context);
			var target = new RenderTexture(null, SIZE, SIZE, true, false, 1);
			var images:Array<BitmapData> = [];
			try
			{
				for (first in [true, false])
				{
					root.removeChildren();
					var scene = new Scene(first, ground != null ? ground : new Rectangle(-200, -200, 400, 400));
					setUp(scene);
					root.addChild(scene);
					runtime.renderToTexture(target, root, null, 1, true, 0x112233, 1);
					images.push(context.captureRenderTarget(target.renderTarget));
					if (stops) Assert.equals(first ? 0 : 1, scene.far.measured > 0 ? 1 : 0, '$api: what is far off is measured only if it has to be');
				}
				var different = 0, colors = new Map<Int, Bool>();
				for (y in 0...SIZE)
					for (x in 0...SIZE)
					{
						colors.set(images[0].getPixel32(x, y), true);
						if (images[0].getPixel32(x, y) != images[1].getPixel32(x, y)) different++;
					}
				Assert.equals(0, different, '$api: $different pixels differ');
				Assert.isTrue([for (color in colors.keys()) color].length > 20, '$api: something was drawn');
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

/** Ground, and things on it. What is measured first can fill the target, or not. */
private class Scene extends Sprite
{
	public var far:Far = new Far();

	public function new(groundFirst:Bool, at:Rectangle)
	{
		super();
		// The scene's children, in an order that is drawn the same: the ground, or nothing, and what is far off
		var ground = new Quad(at.width, at.height, 0x806040), holder = groundFirst ? new Sprite() : new MeasuredLast(this);
		ground.x = at.x;
		ground.y = at.y;
		holder.addChild(ground);
		addChild(holder);
		addChild(far);
		for (i in 0...3)
		{
			var thing = new Quad(9, 9, [0xFF0000, 0x0000FF, 0xFFFF00][i]);
			thing.x = 4 + i * 13;
			thing.y = 6 + i * 11;
			addChild(thing);
		}
	}
}

/** Owns up to a corner of its bounds, and leaves the scene's far child to say the rest: so measuring can't stop at it. */
private class MeasuredLast extends Sprite
{
	var scene:Scene;

	public function new(scene:Scene)
	{
		super();
		this.scene = scene;
	}

	override public function getLocalBounds(?out:Rectangle):Rectangle
	{
		var all = scene.far.grown = super.getLocalBounds(new Rectangle());
		return (out == null ? new Rectangle() : out).setTo(all.x, all.y, 1, 1);
	}
}

/** Something far off, which counts the times it is measured. */
private class Far extends DisplayObject
{
	public var measured = 0;
	/** With this, its bounds take that in as well. */
	public var grown:Rectangle = null;

	override public function getLocalBounds(?out:Rectangle):Rectangle
	{
		measured++;
		if (out == null) out = new Rectangle();
		if (grown == null) return out.setTo(300, 300, 10, 10);
		return out.setTo(grown.x, grown.y, 310 - grown.x, 310 - grown.y);
	}
}

/** Draws where each fragment is in what was captured, over some of the capture: any other capture is another picture. */
private class Probe extends FragmentFilter
{
	var padding:Float;

	public function new(padding:Float)
	{
		super();
		this.padding = padding;
	}

	override public function getPaddingLeft():Float return padding;

	override public function getPaddingRight():Float return padding;

	override public function getPaddingTop():Float return padding;

	override public function getPaddingBottom():Float return padding;

	override public function getProgramKey():String return "FilteredSceneProbe";

	override public function getFragmentShaderSource():String
	{
		return "
#ifdef GL_ES
precision highp float;
#endif
varying vec2 v_texCoord;
uniform sampler2D u_texture;
void main() {
	vec4 color = texture2D(u_texture, v_texCoord + vec2(0.02, 0.0));
	gl_FragColor = vec4(v_texCoord.x, v_texCoord.y, (color.r + color.g * 0.5 + color.b * 0.25) / 2.0, 1.0);
}";
	}
}
