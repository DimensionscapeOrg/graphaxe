package cases.rendering;

import gx.display.BlendMode;
import gx.display.CacheMode;
import gx.display.Canvas;
import gx.display.DisplayObject;
import gx.display.Image;
import gx.display.MeshBatch;
import gx.display.Quad;
import gx.display.RenderView;
import gx.display.RenderViewMode;
import gx.display.Sprite;
import gx.filters.ColorMatrixFilter;
import gx.filters.GlowFilter;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.rendering.RenderContext;
import gx.rendering.ITextureUsageObserver;
import gx.rendering.RenderStats;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import gx.textures.TextureSmoothing;
import gx.textures.TextureTree;
import gx.textures.TextureTreeOptions;
import lime.graphics.opengl.GL;
import support.GlRig;
import support.PageAudit;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/**
 * The painter has a short way for much of what it draws: a rectangle for a mask, no clearing of what will be covered, a view
 * straight onto the screen, a frame like the last one. Each has to look just as the long way does.
 */
class PainterWaysWebGlTest extends Test {
	static inline final SIZE = 48;
	static inline final BACK = 0x405060;

	var rig:Null<GlRig>;
	var stage:Sprite;
	var red:Texture;

	function setup():Void {
		rig = GlRig.open(0, "webgl2", SIZE);
		if (rig == null) return;
		stage = new Sprite();
		rig.runtime.stage.addChild(stage);
		red = PictureFixture.numbered(16, 12).texture();
	}

	function teardown():Void {
		if (rig == null) return;
		Assert.equals(0, rig.error());
		stage.dispose();
		red.dispose();
		rig.dispose();
	}

	/** Through a mask one sees what is masked just where the mask by itself would have been drawn, whatever the mask is. */
	public function testAMaskShowsWhereItIs():Void {
		if (none()) return;
		var masks:Array<{name:String, make:Void->DisplayObject}> = [
			{name: "a rectangle", make: () -> quad(5, 7, 20, 13)}, {name: "one upside down", make: () -> with(quad(30, 30, 20, 13), one -> one.scaleX = one.scaleY = -1)},
			{name: "one lying on its side", make: () -> with(quad(30, 8, 20, 13), one -> one.rotation = Math.PI / 2)}, {name: "one turned", make: () -> with(quad(20, 5, 20, 13), one -> one.rotation = 0.6)},
			{name: "one skewed", make: () -> with(quad(10, 5, 20, 13), one -> one.skewX = 0.5)}, {name: "an unseen one", make: () -> with(quad(5, 7, 20, 13), one -> one.visible = false)},
			{name: "a clear one", make: () -> with(quad(5, 7, 20, 13), one -> one.alpha = 0)}, {name: "one of no size", make: () -> with(quad(5, 7, 20, 13), one -> one.scaleX = 0)},
			{name: "a clipped rectangle", make: () -> with(quad(5, 7, 20, 13), one -> one.clipRect = new Rectangle(3, 2, 6, 5))},
			{name: "one clipped to nothing", make: () -> with(quad(5, 7, 20, 13), one -> one.clipRect = new Rectangle(30, 2, 6, 5))},
			{name: "a picture", make: () -> with(new Image(red), one -> one.x = one.y = 9)}, {name: "two", make: () -> both(quad(2, 3, 10, 10), quad(20, 14, 13, 9))},
			{name: "two, clipped", make: () -> with(both(quad(2, 3, 10, 10), quad(20, 14, 13, 9)), one -> one.clipRect = new Rectangle(5, 0, 20, 20))},
			{name: "one kept drawn", make: () -> with(both(quad(2, 3, 10, 10), quad(20, 14, 13, 9)), one -> one.cacheMode = CacheMode.SOURCE)},
			{name: "one kept drawn, clipped", make: () -> with(both(quad(2, 3, 10, 10), quad(20, 14, 13, 9)), one -> {
				one.cacheMode = CacheMode.SOURCE;
				one.clipRect = new Rectangle(5, 0, 20, 20);
			})}, {name: "one drawn on", make: () -> with(new Canvas(), one -> one.graphics.beginFill(0xFFFFFF).drawRect(4, 6, 17, 9).endFill())},
			{name: "one nearer, clipped", make: () -> with(both(quad(18, 20, 10, 5), quad(25, 24, 3, 9)), one -> {
				one.focalLength = 100;
				one.z = 50;
				one.clipRect = new Rectangle(20, 20, 6, 9);
			})}, {name: "one nearer", make: () -> with(both(quad(18, 20, 10, 5), quad(25, 24, 3, 9)), one -> {
				one.focalLength = 100;
				one.z = 50;
			})}, {name: "nothing", make: () -> new Sprite()}, {name: "a mesh by itself", make: () -> {
				var mesh = new MeshBatch(), part = quad(0, 0, 14, 9);
				mesh.addMesh(part, new Matrix(1, 0, 0, 1, 11, 13));
				mesh.batchable = false;
				mesh;
			}}, {name: "off the side", make: () -> quad(-10, -4, 20, 13)}, {name: "past the other side", make: () -> quad(60, -4, 20, 13)}
		];
		for (mask in masks) for (way in 0...4) {
			var holder = new Sprite(), shape = mask.make();
			stage.addChild(holder);
			holder.x = 3;
			if (way == 1) holder.scaleX = holder.scaleY = 2;
			if (way == 2) holder.rotation = 0.4;
			// Something else masked is already round it, so there is less that can be done the short way
			var outer = way == 3 ? both(quad(0, 0, SIZE, SIZE), quad(1, 1, 9, 9)) : null;
			holder.addChild(shape);
			var seen = see();
			var content = new Sprite();
			content.addChild(quad(-90, -90, 200, 200, 0x3080F0));
			holder.addChild(content);
			if (outer != null) {
				holder.addChild(outer);
				holder.mask = outer;
			}
			content.mask = shape;
			var masked = see(), wrong = 0;
			for (y in 0...SIZE) for (x in 0...SIZE) {
				var shown = seen.get(x, y) & 0xFFFFFF != BACK, inside = outer == null || (x >= 3 && y >= 0);
				if ((masked.get(x, y) & 0xFFFFFF) != (shown && inside ? 0x3080F0 : BACK)) wrong++;
			}
			// Edges at a slant may fall either way
			Assert.isTrue(wrong <= (way == 2 ? 8 : 0), '${mask.name}, way $way, $wrong wrong');
			holder.dispose();
		}
	}

	/** The first thing drawn into a texture may cover all of it, and then nothing needs to be cleared. If it doesn't, it does. */
	public function testNothingOldIsLeftInATexture():Void {
		if (none()) return;
		var firsts:Array<{name:String, make:Void->DisplayObject}> = [
			{name: "all of it", make: () -> quad(0, 0, 16, 12)}, {name: "more", make: () -> quad(-1, -1, 18, 14)}, {name: "a column less", make: () -> quad(0, 0, 15, 12)}, {name: "a row less", make: () -> quad(0, 0, 16, 11)},
			{name: "from the second column", make: () -> quad(1, 0, 16, 12)}, {name: "from the second row", make: () -> quad(0, 1, 16, 12)}, {name: "all, as in a mirror", make: () -> with(quad(16, 12, 16, 12), one -> one.scaleX = one.scaleY = -1)},
			{name: "outside, as in a mirror", make: () -> with(quad(0, 0, 16, 12), one -> one.scaleX = one.scaleY = -1)}, {name: "half clear", make: () -> with(quad(0, 0, 16, 12), one -> one.alpha = 0.5)},
			{name: "a clear corner", make: () -> with(quad(0, 0, 16, 12), one -> one.vertexData.setAlpha(3, 0))}, {name: "added", make: () -> with(quad(0, 0, 16, 12), one -> one.blendMode = ADD)},
			{name: "turned", make: () -> with(quad(8, 6, 16, 12), one -> {
				one.pivotX = 8;
				one.pivotY = 6;
				one.rotation = 0.5;
			})}, {name: "skewed", make: () -> with(quad(0, 0, 16, 12), one -> one.skewX = 0.3)}, {name: "skewed the other way", make: () -> with(quad(0, 0, 16, 12), one -> one.skewY = 0.3)},
			{name: "slanted, as high as it", make: () -> with(quad(0, 0, 16, 12), one -> {
				one.skewX = 0.5;
				one.scaleY = 1 / Math.cos(0.5);
			})}, {name: "slanted, as wide as it", make: () -> with(quad(0, 0, 16, 12), one -> {
				one.skewY = 0.5;
				one.scaleX = 1 / Math.cos(0.5);
			})},
			{name: "a picture", make: () -> new Image(PictureFixture.numbered(16, 12, new Rectangle(2, 2, 5, 5)).texture())}, {name: "clipped", make: () -> with(quad(0, 0, 16, 12), one -> one.clipRect = new Rectangle(0, 0, 4, 4))},
			{name: "masked", make: () -> with(quad(0, 0, 16, 12), one -> one.mask = quad(0, 0, 5, 5))}, {name: "filtered", make: () -> with(quad(0, 0, 16, 12), one -> one.filter = fade())},
			{name: "unseen", make: () -> with(quad(0, 0, 16, 12), one -> one.visible = false)}, {name: "clear", make: () -> with(quad(0, 0, 16, 12), one -> one.alpha = 0)}, {name: "of no size", make: () -> with(quad(0, 0, 16, 12), one -> one.scaleX = 0)},
			{name: "a holder", make: () -> both(quad(0, 0, 16, 12), quad(3, 3, 5, 5, 0xFF0000))}, {name: "a mesh by itself", make: () -> {
				var mesh = new MeshBatch();
				mesh.addMesh(quad(0, 0, 16, 5), new Matrix());
				mesh.batchable = false;
				mesh;
			}}
		];
		var before = quad(0, 0, 16, 12, 0xFF00FF), short = new RenderTexture(rig.runtime, 16, 12, true, true, 1), long = new RenderTexture(rig.runtime, 16, 12, true, true, 1);
		for (first in firsts) for (alpha in [1, 0.5]) for (bundled in [false, true]) {
			var one = first.make(), after = quad(2, 2, 4, 4, 0x00FF80);
			short.draw(before);
			long.draw(before);
			long.clear(0x102030, 0.5);
			long.draw(one, null, alpha, false);
			long.draw(after, null, 1, false);
			if (bundled) short.drawBundled(() -> {
				short.draw(one, null, alpha);
				short.draw(after);
			}, true, 0x102030, 0.5);
			else {
				short.draw(one, null, alpha, true, 0x102030, 0.5);
				short.draw(after, null, 1, false);
			}
			var wrong = PageAudit.unlike(captured(short), captured(long), 1);
			Assert.isNull(wrong, '${first.name}, $alpha, in one go $bundled: $wrong');
			one.dispose();
			after.dispose();
		}
		// What makes its own textures to draw it is put back as it was
		before.dispose();
		short.dispose();
		long.dispose();
	}

	/** A filter that draws past the edges, on something whose blend needs what is behind it, or drawn beforehand without the blend. */
	public function testAFilterUnderABlend():Void {
		if (none()) return;
		for (blend in [BlendMode.OVERLAY, BlendMode.DIFFERENCE, BlendMode.NORMAL]) for (at in [[14, 16], [-5, 30], [40, -4]]) for (clipped in [false, true]) {
			var one = both(quad(0, 0, 12, 9, 0xC08040), quad(4, 3, 14, 3, 0x20F0A0)), into = new RenderTexture(rig.runtime, SIZE, SIZE, true, true, 1), image = new Image(into);
			one.x = at[0];
			one.y = at[1];
			if (clipped) one.clipRect = new Rectangle(1, 1, 9, 5);
			one.filter = new GlowFilter(0xFFFFFF, 1, 3, 3, 2);
			stage.addChild(one);
			into.draw(one);
			one.blendMode = image.blendMode = blend;
			var first = see();
			stage.removeChild(one);
			stage.addChild(image);
			var pictures = [first, see()];
			stage.removeChild(image);
			image.dispose();
			one.dispose();
			into.dispose();
			var wrong = PageAudit.unlike(pictures[0], pictures[1], 3);
			Assert.isNull(wrong, '$blend, $at, clipped $clipped: $wrong');
		}
	}

	/** Of a small thing with a filter, no more is kept than it takes. */
	public function testAFilterTakesNoMoreThanItNeeds():Void {
		if (none()) return;
		var one = quad(10, 10, 12, 9), before = rig.textureMemory();
		stage.addChild(one);
		see();
		one.filter = new GlowFilter(0xFFFFFF, 1, 3, 3, 2);
		see();
		if (GlRig.COUNTS) Assert.isTrue(rig.textureMemory() - before < 100000, '${rig.textureMemory() - before} bytes');
		// However far it reaches, no more than is on the screen
		one.scaleX = one.scaleY = 5000;
		see();
		if (GlRig.COUNTS) Assert.isTrue(rig.textureMemory() - before < 400000, '${rig.textureMemory() - before} bytes');
		Assert.pass();
	}

	/** What is drawn as finely as the screen, over a stage that isn't, is where it would be and as sharp. */
	public function testNativeResolution():Void {
		if (none(true)) return;
		stage.addChild(quad(0, 0, SIZE, SIZE, 0x208040));
		var holder = new Sprite(), first = both(quad(3, 5, 7, 9, 0xFFFFFF), quad(12, 7, 1, 13, 0xFF0000)), second = quad(21, 23, 9, 3, 0x0000FF), third = quad(31, 1, 5, 5, 0xFFFF00);
		stage.addChild(holder);
		holder.x = 2;
		holder.y = 4;
		holder.alpha = 0.5;
		for (part in ([first, second, third] : Array<DisplayObject>)) {
			holder.addChild(part);
			part.nativeResolution = true;
		}
		second.alpha = 0.5;
		var filtered = both(quad(0, 0, SIZE, SIZE, 0x800000), new Sprite()), inside = quad(0, 0, SIZE, SIZE, 0x0000FF);
		cast(filtered.getChildAt(1), Sprite).addChild(inside);
		inside.nativeResolution = true;
		filtered.filter = new ColorMatrixFilter([0, 0, 1, 0, 0, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, 1]);
		for (step in 0...5) {
			if (step == 1) holder.scaleX = holder.scaleY = 1.5;
			if (step == 2) first.visible = false;
			// With what is round it, it is under what comes later, and through the filter
			if (step == 3) stage.addChildAt(filtered, 1);
			if (step == 4) {
				holder.visible = false;
				filtered.filter = null;
				filtered.cacheMode = CacheMode.SOURCE;
			}
			rig.runtime.renderScale = 1;
			var should = rig.drawScreen(), again = rig.drawScreen();
			Assert.isNull(PageAudit.unlike(again, should), 'step $step');
			rig.runtime.renderScale = 0.5;
			for (time in 0...2) {
				var wrong = PageAudit.unlike(rig.drawScreen(), should, 2);
				Assert.isNull(wrong, 'step $step, time $time: $wrong');
			}
		}
	}

	#if !vulkan
	/** What draws for itself looks the same straight on the screen and by way of a texture. */
	public function testAViewOfItsOwn():Void {
		if (none()) return;
		var places:Array<{x:Float, y:Float, straight:Bool, change:RenderView->Void}> = [
			{x: 5.0, y: 7.0, straight: true, change: null}, {x: 0.0, y: 0.0, straight: true, change: null}, {x: 32.0, y: 38.0, straight: true, change: null}, {x: 33.0, y: 7.0, straight: false, change: null},
			{x: 5.0, y: 39.0, straight: false, change: null}, {x: -1.0, y: 7.0, straight: false, change: null}, {x: 5.0, y: -1.0, straight: false, change: null},
			{x: 5.0, y: 7.0, straight: true, change: one -> {one.scaleX = one.scaleY = 2;}}, {x: 5.0, y: 7.0, straight: false, change: one -> {one.scaleX = 2;}}, {x: 5.0, y: 7.0, straight: false, change: one -> {one.scaleY = 2;}},
			{x: 30.0, y: 30.0, straight: false, change: one -> {one.scaleX = one.scaleY = -1;}}, {x: 25.0, y: 7.0, straight: false, change: one -> {one.rotation = Math.PI / 2;}},
			{x: 5.0, y: 7.0, straight: false, change: one -> {one.alpha = 0.5;}}, {x: 5.0, y: 7.0, straight: false, change: one -> {one.blendMode = BlendMode.ADD;}}
		];
		for (place in places) {
			var pictures = [for (mode in [RenderViewMode.OFFSCREEN, RenderViewMode.DIRECT]) {
				var used:RenderViewMode = null, view = new RenderView(16, 10, context -> {
					used = context.renderViewMode;
					// Red, and blue at the bottom left
					context.clear(0xFF0000, 1);
					var at:lime.utils.Int32Array = GL.getParameter(GL.VIEWPORT);
					GL.enable(GL.SCISSOR_TEST);
					GL.scissor(at[0], at[1], context.pixelWidth >> 1, context.pixelHeight >> 1);
					GL.clearColor(0, 0, 1, 1);
					GL.clear(GL.COLOR_BUFFER_BIT);
					GL.disable(GL.SCISSOR_TEST);
				});
				view.renderViewMode = mode;
				view.x = place.x;
				view.y = place.y;
				if (place.change != null) place.change(view);
				stage.addChild(quad(0, 0, SIZE, SIZE, 0x208040));
				stage.addChild(view);
				stage.addChild(quad(9, 9, 5, 5, 0xFFFFFF));
				var seen = rig.drawScreen();
				if (mode == RenderViewMode.DIRECT) Assert.equals(place.straight ? RenderViewMode.DIRECT : RenderViewMode.OFFSCREEN, used, '$place');
				while (stage.numChildren > 0) stage.removeChildAt(0).dispose();
				seen;
			}];
			// Enlarged, one is smooth and one is sharp in the middle
			var wrong = place.change != null && pictures[0].get(12, 12) != pictures[1].get(12, 12) ? "" : PageAudit.unlike(pictures[1], pictures[0], place.change == null ? 1 : 255);
			Assert.isNull(wrong, '$place: $wrong');
		}
	}
	#end

	/** A frame like the last can be shown again without looking through the stage, but not when it isn't like it. */
	public function testAFrameLikeTheLast():Void {
		if (none(true)) return;
		var one = quad(5, 7, 11, 13, 0xFF8000);
		stage.addChild(one);
		stage.addChild(new Image(red));
		for (host in [new Matrix(), new Matrix(2), new Matrix(2, 0.25), new Matrix(2, 0.25, 0.5), new Matrix(2, 0.25, 0.5, 1.5), new Matrix(2, 0.25, 0.5, 1.5, 3), new Matrix(2, 0.25, 0.5, 1.5, 3, 4)]) {
			var first = rig.drawScreen(host), fresh = freshly(host);
			Assert.isNull(PageAudit.unlike(first, fresh), '$host');
			for (_ in 0...3) Assert.isNull(PageAudit.unlike(rig.drawScreen(host), fresh), '$host again');
		}
		one.x = 20;
		var moved = rig.drawScreen();
		Assert.equals(0xFFFF8000, moved.get(30, 19));
		for (_ in 0...3) Assert.isNull(PageAudit.unlike(rig.drawScreen(), moved));
	}

	/** Who watches textures is asked before every frame, and hears of what is drawn, or that the last is shown again. */
	public function testAWatcherIsTold():Void {
		if (none(true)) return;
		var ear = new Ear(), painter = @:privateAccess rig.runtime.painter, mesh = new MeshBatch(), into = new RenderTexture(rig.runtime, 16, 12, true, true, 1);
		Assert.isNull(painter.textureUsageObserver);
		painter.textureUsageObserver = ear;
		var image = new Image(red);
		stage.addChild(image);
		rig.drawScreen();
		Assert.equals(1, ear.before);
		Assert.isTrue(ear.seen.contains(red));
		for (_ in 0...3) rig.drawScreen();
		Assert.equals(4, ear.before);
		rig.runtime.renderScale = 0.5;
		rig.drawScreen();
		Assert.equals(5, ear.before);
		rig.runtime.renderScale = 1;
		// A mesh that is drawn by itself, on the stage and into a texture
		mesh.addMesh(image, new Matrix());
		mesh.batchable = false;
		stage.removeChild(image);
		stage.addChild(mesh);
		ear.seen = [];
		rig.drawScreen();
		Assert.isTrue(ear.seen.contains(red));
		stage.removeChild(mesh);
		ear.seen = [];
		into.draw(mesh);
		Assert.isTrue(ear.seen.contains(red));
		painter.textureUsageObserver = null;
		image.dispose();
		mesh.dispose();
		into.dispose();
	}

	/** Under a holder that sticks out, what is off each side is left out, and under a clip what is outside that. */
	public function testLeftOutOnEverySide():Void {
		if (none()) return;
		for (side in 0...4) for (clipped in [false, true]) {
			var outer = new Sprite(), holder = new Sprite();
			outer.addChild(holder);
			outer.addChild(quad(0, 0, 3, 3));
			for (i in 0...6) {
				// Two are on the screen, or within the clip
				var away = side < 2 ? 10 + i * 25 : 30 - i * 25;
				holder.addChild(side % 2 == 0 ? quad(away, 20, 4, 4) : quad(20, away, 4, 4));
			}
			if (clipped) outer.clipRect = new Rectangle(-20, -20, 40 + (SIZE >> 1), 40 + (SIZE >> 1));
			stage.addChild(outer);
			see();
			Assert.equals(4, rig.staged.skippedObjects, 'side $side, clipped $clipped');
			outer.dispose();
		}
	}

	/** A clip that starts further in leaves out what is before it. */
	public function testLeftOutBeforeAClip():Void {
		if (none()) return;
		for (across in [true, false]) {
			var outer = new Sprite(), holder = new Sprite();
			outer.addChild(holder);
			outer.addChild(quad(0, 0, 3, 3));
			for (at in [-30, 1, 10, 30, 80]) holder.addChild(across ? quad(at, 20, 4, 4) : quad(20, at, 4, 4));
			outer.clipRect = across ? new Rectangle(24, 0, 100, 100) : new Rectangle(0, 24, 100, 100);
			stage.addChild(outer);
			see();
			Assert.equals(5, rig.staged.skippedObjects, 'across $across');
			outer.dispose();
		}
	}

	/** A clip that cuts nothing off isn't needed. Whichever way its holder lies, one that cuts something off one side is. */
	public function testAClipCutsEverySide():Void {
		if (none()) return;
		for (turns in 0...4) for (mirrored in [false, true]) for (side in 0...5) {
			var pictures = [for (clipped in [true, false]) {
				var holder = new Sprite(), one = new Sprite(), left = side == 0 ? -9 : -3, right = side == 1 ? 9 : 4, top = side == 2 ? -9 : -2, bottom = side == 3 ? 9 : 3;
				if (!clipped) {
					// Just what is within
					left = left < -5 ? -5 : left;
					right = right > 5 ? 5 : right;
					top = top < -5 ? -5 : top;
					bottom = bottom > 5 ? 5 : bottom;
				}
				one.addChild(quad(left, top, right - left, bottom - top));
				one.x = 2;
				one.y = -3;
				if (clipped) one.clipRect = new Rectangle(-5, -5, 10, 10);
				holder.addChild(one);
				// More than one, or it isn't looked at where they are
				holder.addChild(quad(-12, -12, 2, 1, 0xFF0000));
				holder.x = holder.y = SIZE >> 1;
				holder.rotation = turns * Math.PI / 2;
				if (mirrored) holder.scaleX = -1;
				stage.addChild(holder);
				var seen = see();
				holder.dispose();
				seen;
			}];
			var wrong = PageAudit.unlike(pictures[0], pictures[1]);
			Assert.isNull(wrong, '$turns quarter turns, mirrored $mirrored, side $side: $wrong');
		}
	}

	/** A filter that changes nothing changes nothing: neither how clear a thing is, nor what it does to what is behind it. */
	public function testAFilterKeepsAlpha():Void {
		if (none()) return;
		stage.addChild(quad(0, 10, SIZE, 12, 0x30C0A0));
		for (blend in [BlendMode.NORMAL, BlendMode.ADD, BlendMode.OVERLAY, BlendMode.DIFFERENCE]) for (alpha in [1, 0.5]) for (round in [1, 0.5]) {
			var pictures = [for (filtered in [false, true]) {
				var holder = new Sprite(), one = quad(6, 4, 20, 15, 0xC06020);
				holder.addChild(one);
				holder.alpha = round;
				one.alpha = alpha;
				one.blendMode = blend;
				if (filtered) one.filter = new ColorMatrixFilter([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);
				stage.addChild(holder);
				var seen = see();
				holder.dispose();
				seen;
			}];
			var wrong = PageAudit.unlike(pictures[1], pictures[0], 3);
			Assert.isNull(wrong, '$blend, $alpha in $round: $wrong');
		}
	}

	/** Drawn into a texture by itself, a thing has its filter all the same. */
	public function testAFilterIntoATexture():Void {
		if (none()) return;
		var into = new RenderTexture(rig.runtime, 16, 12, true, true, 1), one = quad(0, 0, 16, 12, 0xFF8000);
		stage.addChild(one);
		for (bundled in [false, true]) for (filtered in [true, false]) {
			one.filter = filtered ? fade() : null;
			if (bundled) into.drawBundled(() -> into.draw(one)) else into.draw(one);
			var alpha = captured(into).get(8, 6) >>> 24;
			Assert.isTrue(Math.abs(alpha - (filtered ? 128 : 255)) <= 1, 'bundled $bundled, filtered $filtered: $alpha');
		}
		into.dispose();
	}

	/** What is larger than any texture can have a filter, drawn small. */
	public function testAFilterOnSomethingHuge():Void {
		if (none()) return;
		var one = quad(4, 6, 40000, 30000, 0x20A060);
		one.scaleX = one.scaleY = 0.001;
		one.filter = new ColorMatrixFilter([0, 1, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);
		stage.addChild(one);
		var seen = see();
		for (at in [[6, 8], [42, 34], [20, 20]]) Assert.isTrue(PageAudit.unlike(seen.cut(at[0], at[1], 1, 1), quadOf(0xA02060), 2) == null, '$at is ${StringTools.hex(seen.get(at[0], at[1]))}');
		for (at in [[2, 8], [46, 20], [20, 38]]) Assert.equals(BACK, seen.get(at[0], at[1]) & 0xFFFFFF);
	}

	/** Kept drawn or not, a holder looks the same, whatever is in it, also once that has changed. */
	public function testKeptDrawnWithAnythingInIt():Void {
		if (none()) return;
		var kinds:Array<{name:String, change:Quad->Void}> = [
			{name: "plain", change: one -> {}}, {name: "half clear", change: one -> one.alpha = 0.5}, {name: "added", change: one -> one.blendMode = BlendMode.ADD},
			{name: "multiplied", change: one -> one.blendMode = BlendMode.MULTIPLY}, {name: "masked", change: one -> one.mask = with(quad(9, 2, 8, 8), mask -> mask.rotation = 0.6)},
			{name: "filtered", change: one -> one.filter = fade()}, {name: "glowing", change: one -> one.filter = new GlowFilter(0xFFFFFF, 1, 3, 3, 2)},
			{name: "glowing further in", change: one -> {
				one.filter = new GlowFilter(0xFFFFFF, 1, 3, 3, 2);
				one.parent.addChild(with(new Sprite(), holder -> holder.addChild(one)));
			}}, {name: "clipped", change: one -> one.clipRect = new Rectangle(2, 2, 5, 5)}, {name: "gone", change: one -> one.removeFromParent()}
		];
		for (first in kinds) for (second in kinds) {
			var pictures = [for (kept in [false, true]) {
				var holder = both(quad(3, 4, 20, 14, 0x4060C0), quad(8, 7, 20, 14, 0xC04020)), one:Quad = cast holder.getChildAt(1), seen = [];
				holder.x = 5;
				if (kept) holder.cacheMode = CacheMode.SOURCE;
				stage.addChild(holder);
				first.change(one);
				seen.push(see());
				if (first.name != "gone") second.change(one);
				seen.push(see());
				one.dispose();
				holder.dispose();
				seen;
			}];
			for (i in 0...2) {
				var wrong = PageAudit.unlike(pictures[1][i], pictures[0][i], 3);
				Assert.isNull(wrong, '${first.name}, then ${second.name}, picture $i: $wrong');
			}
		}
	}

	/** Of a long list only what is on the screen is kept, and it looks the same wherever it is moved to, also once it has changed. */
	public function testALongListKeptDrawn():Void {
		if (none()) return;
		var lists = [for (kept in [false, true]) {
			var list = new Sprite();
			for (i in 0...200) list.addChild(quad(3 + i % 7, i * 20, 25, 13, 0x102030 * (i % 5 + 1)));
			if (kept) {
				list.cacheMode = CacheMode.SOURCE;
				list.cacheClipsToTarget = true;
			}
			list;
		}], before = rig.textureMemory();
		function same(name:String):RenderStats {
			var pictures = [for (list in lists) {
				stage.addChild(list);
				var seen = see();
				stage.removeChild(list);
				seen;
			}];
			var wrong = PageAudit.unlike(pictures[1], pictures[0], 2);
			Assert.isNull(wrong, '$name: $wrong');
			return rig.staged;
		}
		for (at in [0, -5, -30, -31, -400, -2000, 30, 60, 500, 0, -3990, -5000]) {
			for (list in lists) list.y = at;
			same('at $at');
		}
		if (GlRig.COUNTS) Assert.isTrue(rig.textureMemory() - before < 600000, '${rig.textureMemory() - before} bytes');
		// Moved past what was kept it is drawn once, with some room to go on, so then it isn't again: one picture and nothing else
		for (list in lists) list.y = -1000;
		same("somewhere");
		for (step in 1...5) {
			for (list in lists) list.y = -1000 - step * 2;
			var quads = same('$step on').quads;
			if (step > 1) Assert.equals(1, quads, '$step on');
		}
		for (list in lists) list.getChildAt(51).visible = false;
		same("one gone");
		for (list in lists) list.scaleX = -1;
		for (list in lists) list.x = 40;
		same("mirrored");
		for (list in lists) list.blendMode = BlendMode.DIFFERENCE;
		same("with a blend");
		for (list in lists) list.blendMode = BlendMode.NORMAL;
		for (list in lists) while (list.numChildren > 0) list.removeChildAt(0).dispose();
		same("none left");
		for (list in lists) list.dispose();
	}

	/** Of a frame like the last nothing is looked through again, wherever the host has put it. After a picture was moved to another page, it is. */
	public function testAFrameIsShownAgain():Void {
		if (none(true)) return;
		var ear = new Ear(), painter = @:privateAccess rig.runtime.painter, tree = new TextureTree(null, new TextureTreeOptions(16, 16, 0));
		// Four to a page, and one on the next
		for (i in 0...5) tree.addTexture('part$i', PictureFixture.numbered(8, 8, i + 1).texture());
		stage.addChild(new Image(tree.getTexture("part4")));
		painter.textureUsageObserver = ear;
		for (host in [new Matrix(), new Matrix(2), new Matrix(2, 0.25), new Matrix(2, 0.25, 0.5), new Matrix(2, 0.25, 0.5, 1.5), new Matrix(2, 0.25, 0.5, 1.5, 3), new Matrix(2, 0.25, 0.5, 1.5, 3, 4)]) {
			ear.again = 0;
			for (_ in 0...5) rig.drawScreen(host);
			Assert.isTrue(ear.again > 0, '$host');
		}
		var was = rig.drawScreen(), texture = tree.getTexture("part4"), revision = texture.placementRevision;
		for (_ in 0...3) rig.drawScreen();
		tree.options.tidyRestSeconds = 0;
		tree.options.tidySpareRoom = 0;
		for (i in 0...2) tree.evict('part$i');
		while (tree.tidy(1000, 1 << 20)) {}
		Assert.isTrue(texture.placementRevision > revision);
		for (_ in 0...3) Assert.isNull(PageAudit.unlike(rig.drawScreen(), was), 'moved ${texture.placementRevision - revision} times');
		painter.textureUsageObserver = null;
		stage.removeChildAt(0).dispose();
		tree.dispose();
	}

	/** Frame after frame, what is behind a blend is copied to the same textures. */
	public function testNothingIsKeptOfEachFrame():Void {
		if (none()) return;
		var one = quad(6, 4, 20, 15, 0xC06020);
		one.blendMode = BlendMode.OVERLAY;
		stage.addChild(one);
		for (filtered in [false, true]) {
			one.filter = filtered ? new GlowFilter(0xFFFFFF, 1, 3, 3, 2) : null;
			for (_ in 0...3) see();
			var before = rig.textureMemory();
			for (_ in 0...8) see();
			Assert.equals(before, rig.textureMemory(), 'filtered $filtered');
		}
	}

	// -- What the tests are made with

	static function quadOf(color:Int):PictureFixture {
		var one = new PictureFixture(1, 1);
		one.set(0, 0, 0xFF000000 | color);
		return one;
	}

	function none(screen:Bool = false):Bool {
		var none = rig == null || screen && !GlRig.READS_SCREEN;
		if (none) Assert.pass();
		return none;
	}

	function see():PictureFixture return rig.drawStaged(stage, SIZE, SIZE, BACK);

	/** With nothing kept of the frame before. **/
	function freshly(host:Matrix):PictureFixture {
		stage.x = 1;
		rig.drawScreen(host);
		stage.x = 0;
		return rig.drawScreen(host);
	}

	function captured(texture:RenderTexture):PictureFixture {
		var capture = rig.context.captureRenderTarget(texture.renderTarget), picture = new PictureFixture(capture.width, capture.height);
		for (y in 0...capture.height) for (x in 0...capture.width) picture.set(x, y, capture.getPixel32(x, y));
		capture.dispose();
		return picture;
	}

	static function fade():ColorMatrixFilter return new ColorMatrixFilter([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0.5]);

	static function quad(x:Float, y:Float, width:Float, height:Float, color:Int = 0xFFFFFF):Quad {
		var made = new Quad(width, height, color);
		made.x = x;
		made.y = y;
		return made;
	}

	static function both(first:DisplayObject, second:DisplayObject):Sprite {
		var holder = new Sprite();
		holder.addChild(first);
		holder.addChild(second);
		return holder;
	}

	static function with<T>(one:T, change:T->Void):T {
		change(one);
		return one;
	}
}

private class Ear implements ITextureUsageObserver {
	public var before:Int = 0;
	public var again:Int = 0;
	public var seen:Array<Texture> = [];

	public function new() {}

	public function beforeRender(context:RenderContext):Void before++;

	public function observeTexture(texture:Texture):Void seen.push(texture);

	public function replayRetainedFrame():Void again++;
}
