package cases.rendering;

import gx._internal.lime.rendering.GLRenderContext;
import gx.display.DisplayObject;
import gx.display.Image;
import gx.display.Quad;
import gx.display.Sprite;
import gx.math.Rectangle;
import gx.rendering.Painter;
import gx.textures.Texture;
import gx.textures.TextureSmoothing;
import gx.text.BitmapFont;
import gx.text.TextField;
import gx.text.TextFormat;
import lime.graphics.opengl.GL;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** A clip rectangle that cuts nothing off ends no batch, and one that does still cuts. */
@:access(lime.graphics.opengl.GL)
class ClipBatchWebGlTest extends Test {
	#if (js && html5)
	static inline final SIZE = 48;

	var previous:lime.graphics.WebGLRenderContext;
	var context:Null<GLRenderContext>;
	var painter:Painter;
	var picture:Texture;
	var seed = 1;

	public function setup():Void {
		previous = GL.context;
		context = null;
		var canvas = js.Browser.document.createCanvasElement();
		canvas.width = canvas.height = SIZE;
		var native:Dynamic = canvas.getContext("webgl2");
		if (native == null) return;
		GL.context = cast native;
		context = new GLRenderContext();
		painter = new Painter();
		picture = PictureFixture.numbered(8, 6).texture();
	}

	public function teardown():Void {
		if (context != null) {
			picture.dispose();
			context.dispose();
		}
		GL.context = previous;
	}

	/** Three lists between two bars, each list clipped to its own box. */
	public function testAListThatFitsIsDrawnWithWhatIsRoundIt():Void {
		if (!drawable()) return;
		var scene = new Sprite(), lists:Array<Sprite> = [];
		scene.addChild(new Quad(SIZE, 2, 0x404040));
		for (i in 0...3) {
			var list = new Sprite();
			list.x = 1 + i * 15;
			list.y = 4;
			for (row in 0...4) {
				var line = new Quad(12, 4, 0x00FF00 + i * 80);
				line.y = row * 5;
				list.addChild(line);
			}
			list.clipRect = new Rectangle(0, 0, 14, 20);
			lists.push(list);
			scene.addChild(list);
		}
		scene.addChild(new Quad(SIZE, 2, 0x808080)).y = 46;
		Assert.equals(1, draws(scene));
		// One is scrolled: what is before it, it, and what comes after
		lists[1].getChildAt(3).y = 17;
		Assert.equals(3, draws(scene));
		lists[1].getChildAt(3).y = 16;
		Assert.equals(1, draws(scene));
		// Moved, turned over and twice the size, it still fits
		scene.scaleX = -2;
		scene.scaleY = 2;
		scene.x = 48;
		Assert.equals(1, draws(scene));
		// A box that is turned isn't what is clipped to, but the upright one round it, which takes in as much
		lists[0].rotation = 0.3;
		Assert.equals(1, draws(scene));
		scene.dispose();
	}

	public function testAClipRoundTheWholeViewIsNone():Void {
		if (!drawable()) return;
		var scene = new Sprite(), world = new Sprite();
		scene.addChild(new Quad(4, 4, 0xFF0000));
		scene.addChild(world);
		for (i in 0...8) world.addChild(new Quad(20, 20, 0x0000FF + i * 0x1000)).x = i * 20 - 40;
		scene.addChild(new Quad(4, 4, 0xFFFF00)).x = 10;
		world.clipRect = new Rectangle(0, 0, SIZE, SIZE);
		Assert.equals(1, draws(scene));
		world.clipRect = new Rectangle(0, 0, SIZE - 1, SIZE);
		Assert.equals(3, draws(scene));
		// Inside a smaller one, a clip that is larger than that adds nothing to it
		scene.clipRect = new Rectangle(0, 0, 30, 30);
		Assert.equals(1, draws(scene));
		scene.dispose();
	}

	/** What spills on to the screen from a box that is off it is hidden, and costs nothing. */
	public function testAClipOffTheScreenHidesEverything():Void {
		if (!drawable()) return;
		for (at in [{x: -40, y: 0}, {x: 60, y: 0}, {x: 0, y: -40}, {x: 0, y: 60}]) {
			var scene = new Sprite(), panel = new Sprite(), spill = new Quad(200, 200, 0xFF0000);
			scene.addChild(new Quad(4, 4, 0x00FF00));
			panel.addChild(spill);
			spill.x = spill.y = -80;
			scene.addChild(panel);
			panel.x = at.x;
			panel.y = at.y;
			panel.clipRect = new Rectangle(0, 0, 30, 30);
			Assert.equals(1, draws(scene));
			Assert.equals(1, painter.stats.skippedObjects);
			Assert.isTrue(PictureFixture.drawn(painter, context, scene, SIZE, SIZE).indexOf("FF0000") < 0, 'At ${at.x}, ${at.y}');
			// And so it is where nothing is left out
			painter.skipsUnseen = false;
			Assert.isTrue(PictureFixture.drawn(painter, context, scene, SIZE, SIZE).indexOf("FF0000") < 0, 'At ${at.x}, ${at.y}');
			scene.dispose();
		}
	}

	/** A plain rectangle for a mask is a clip too. */
	public function testAPlainMaskThatHidesNothingIsNone():Void {
		if (!drawable()) return;
		var scene = new Sprite(), panel = new Sprite(), mask = new Quad(20, 20);
		scene.addChild(new Quad(4, 4, 0xFF0000));
		scene.addChild(panel);
		scene.addChild(new Quad(4, 4, 0xFFFF00)).x = 10;
		var inside = new Quad(16, 16, 0x00FF00);
		panel.addChild(inside);
		panel.addChild(mask);
		panel.mask = mask;
		panel.y = 8;
		Assert.equals(1, draws(scene));
		inside.x = 8;
		Assert.equals(3, draws(scene));
		scene.dispose();
	}

	/** Boxes in boxes, moved about and clipped at random: the same picture, in fewer draws. */
	public function testScenesLookTheSame():Void {
		if (!drawable()) return;
		var fewer = 0, cut = 0;
		for (round in 0...150) {
			seed = round * 7919 + 1;
			var scene = new Sprite();
			fill(scene, 0);
			painter.skipsUnseen = false;
			var expected = PictureFixture.drawn(painter, context, scene, SIZE, SIZE), before = painter.stats.drawCalls;
			painter.skipsUnseen = true;
			Assert.equals(expected, PictureFixture.drawn(painter, context, scene, SIZE, SIZE), 'scene $round');
			if (painter.stats.drawCalls < before) fewer++;
			if (painter.stats.drawCalls > 1) cut++;
			scene.dispose();
		}
		Assert.isTrue(fewer > 40, 'Only $fewer took fewer draws');
		Assert.isTrue(cut > 40, 'Only $cut had anything cut');
		Assert.equals(GL.NO_ERROR, GL.getError());
	}

	/** Words settle on whole pixels as they are drawn, and may not leave their box by that. */
	public function testWordsThatMoveStayInTheirBox():Void {
		if (!drawable()) return;
		// Two of the same, since drawing one settles it
		var kept = words(), free = words(), other = new Painter(), fewer = 0;
		painter.skipsUnseen = false;
		for (step in 0...120) {
			for (scene in [kept, free]) {
				var box = scene.getChildAt(1);
				box.x = 3 + step * 0.13;
				box.y = 5 + step * 0.17 % 9;
				box.scaleX = box.scaleY = step % 40 < 20 ? 1 : 1 + (step % 20) / 15;
				box.clipRect = new Rectangle(-(step % 5), -(step % 4), 16 + step % 13, 9 + step % 11);
			}
			var expected = PictureFixture.drawn(painter, context, kept, SIZE, SIZE);
			Assert.equals(expected, PictureFixture.drawn(other, context, free, SIZE, SIZE), 'step $step');
			if (other.stats.drawCalls < painter.stats.drawCalls) fewer++;
		}
		Assert.isTrue(fewer > 5 && fewer < 115, 'Only $fewer took fewer draws');
		kept.dispose();
		free.dispose();
	}

	function words():Sprite {
		var scene = new Sprite(), box = new Sprite();
		scene.addChild(new Quad(SIZE, 2, 0x404040));
		scene.addChild(box);
		box.addChild(new TextField(30, 10, "abc", new TextFormat(BitmapFont.MINI, BitmapFont.NATIVE_SIZE, 0xFFFFFF)));
		scene.addChild(new Quad(SIZE, 2, 0x808080)).y = 46;
		return scene;
	}

	function fill(box:Sprite, depth:Int):Void {
		for (_ in 0...2 + below(3)) {
			var made:DisplayObject;
			if (depth < 3 && below(2) == 0) {
				var inner = new Sprite();
				fill(inner, depth + 1);
				if (below(3) > 0) inner.clipRect = new Rectangle(between(-6, 2), between(-6, 2), between(10, 50), between(10, 50));
				else if (below(2) == 0) {
					var mask = new Quad(between(10, 50), between(10, 50));
					mask.x = between(-6, 2);
					inner.addChild(mask);
					inner.mask = mask;
				}
				made = inner;
			} else if (below(2) == 0) made = new Quad(between(2, 16), between(2, 16), below(0xFFFFFF));
			else {
				var image = new Image(picture);
				image.textureSmoothing = TextureSmoothing.NONE;
				made = image;
			}
			made.x = between(-4, 24);
			made.y = between(-4, 24);
			if (below(5) == 0) made.rotation = below(2) == 0 ? Math.PI / 2 : between(-1, 1);
			if (below(5) == 0) made.scaleX = between(-1.5, 1.5);
			box.addChild(made);
		}
	}

	/** How many draws it takes, having checked that it looks as it does with every clip kept. */
	function draws(scene:Sprite, ?pos:haxe.PosInfos):Int {
		painter.skipsUnseen = false;
		var expected = PictureFixture.drawn(painter, context, scene, SIZE, SIZE);
		painter.skipsUnseen = true;
		Assert.equals(expected, PictureFixture.drawn(painter, context, scene, SIZE, SIZE), null, pos);
		return painter.stats.drawCalls;
	}

	function drawable():Bool {
		if (context == null) Assert.pass();
		return context != null;
	}

	inline function below(n:Int):Int {
		seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
		return (seed >> 8) % n;
	}

	inline function between(from:Float, to:Float):Float return from + (to - from) * below(1000) / 1000;
	#end
}
