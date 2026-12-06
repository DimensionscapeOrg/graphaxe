package cases.rendering;

import gx.display.BlendMode;
import gx.display.CacheMode;
import gx.display.DisplayObject;
import gx.display.Image;
import gx.display.Quad;
import gx.display.RenderView;
import gx.display.RenderViewMode;
import gx.display.Sprite;
import gx.display.TileMap;
import gx.display.TileMapRenderMode;
import gx.filters.ColorMatrixFilter;
import gx.math.Rectangle;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import gx.textures.TextureSmoothing;
import gx.textures.Tileset;
import lime.graphics.opengl.GL;
import support.GlRig;
import support.PageAudit;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/**
 * Something filtered, kept drawn or blended with what is behind it is drawn into a texture first, and that can be larger than
 * the screen. Whatever is in it looks as it does without that: what was cut to the screen there was missing, and something
 * filtered in a blended group moved the group, and gave it its own size.
 */
class WithinTextureWebGlTest extends Test {
	static inline final SIZE = 48;
	static inline final WIDE = 150;

	var rig:Null<GlRig>;
	var stage:Sprite;
	var page:Texture;

	function setup():Void {
		rig = GlRig.open(0, "webgl2", SIZE);
		if (rig == null) return;
		rig.runtime.stage.addChild(stage = new Sprite());
		page = PictureFixture.numbered(10, 10).texture();
	}

	function teardown():Void {
		if (rig == null) return;
		Assert.equals(0, rig.error());
		stage.dispose();
		page.dispose();
		rig.dispose();
	}

	public function testOneInAnother():Void compareAll(false);

	/** Apart from the others, as Vulkan can't draw these blends yet. */
	public function testOneInAnotherWithABlend():Void compareAll(true);

	function compareAll(withABlend:Bool):Void {
		if (rig == null) {
			Assert.pass();
			return;
		}
		var ways:Array<{name:String, make:DisplayObject->Void}> = [
			{name: "filtered", make: one -> one.filter = same()},
			{name: "kept drawn", make: one -> cast(one, Sprite).cacheMode = CacheMode.SOURCE},
			// Over black, or over nothing in a texture, each of these is what it is by itself
			{name: "blended", make: one -> one.blendMode = BlendMode.DIFFERENCE},
			{name: "blended and filtered", make: one -> {
				one.blendMode = BlendMode.EXCLUSION;
				one.filter = same();
			}},
			{name: "blended and clipped", make: one -> {
				one.blendMode = BlendMode.DIFFERENCE;
				one.clipRect = new Rectangle(-500, -500, 1000, 1000);
			}}
		];
		for (outer in ways) for (inner in [null].concat(ways)) for (left in [0, 40, 100]) for (deep in [0, 1, 3]) {
			if (withABlend != (ways.indexOf(outer) > 1 || ways.indexOf(inner) > 1)) continue;
			var pictures = [for (plain in [true, false]) {
				var holder = new Sprite(), group = new Sprite(), at = group;
				holder.x = -left;
				holder.y = 3;
				group.addChild(quad(0, 32, WIDE, 9, 0x503010));
				for (_ in 0...deep) {
					var next = new Sprite();
					next.x = 1;
					next.clipRect = new Rectangle(-500, -500, 1000, 1000);
					at.addChild(next);
					at = next;
				}
				for (x in [5, 60, 125]) {
					var part = new Sprite();
					part.x = x;
					part.y = 6;
					part.addChild(quad(0, 0, 14, 20, 0x20A0F0));
					part.addChild(tiles(3, 5));
					if (!plain && inner != null) inner.make(part);
					at.addChild(part);
				}
				if (!plain) outer.make(group);
				holder.addChild(group);
				stage.addChild(holder);
				var seen = rig.drawStaged(stage, SIZE, SIZE);
				holder.dispose();
				seen;
			}];
			var wrong = PageAudit.unlike(pictures[1], pictures[0], 3);
			Assert.isNull(wrong, '${inner == null ? "nothing" : inner.name} in ${outer.name}, $left to the left, $deep deep: $wrong');
		}
	}

	#if !vulkan
	/** What draws for itself lands where it is on that texture, when it draws straight into it too. */
	public function testAViewOfItsOwn():Void {
		if (rig == null) {
			Assert.pass();
			return;
		}
		for (way in 0...3) for (left in [0, 30, 90]) for (wide in [WIDE, 40]) for (x in [2, 35, 100]) {
			if (x > wide) continue;
			var pictures = [for (mode in [RenderViewMode.OFFSCREEN, RenderViewMode.DIRECT]) {
				var group = new Sprite(), view = new RenderView(12, 10, context -> {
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
				view.x = x;
				view.y = 4;
				group.addChild(quad(0, 0, wide, 40, 0x503010));
				group.addChild(view);
				if (way == 0) group.cacheMode = CacheMode.SOURCE;
				if (way == 1) group.filter = same();
				if (way == 2) group.blendMode = BlendMode.DIFFERENCE;
				group.x = -left;
				group.y = 5;
				stage.addChild(group);
				var seen = rig.drawStaged(stage, SIZE, SIZE);
				group.dispose();
				seen;
			}];
			var wrong = PageAudit.unlike(pictures[1], pictures[0], 1);
			Assert.isNull(wrong, '${["kept drawn", "filtered", "blended"][way]}, $wide wide, $left to the left, at $x: $wrong');
			if (x - left >= 0 && x - left + 12 <= SIZE) {
				Assert.equals(0x0000FF, pictures[0].get(x - left + 2, 17) & 0xFFFFFF);
				Assert.equals(0xFF0000, pictures[0].get(x - left + 2, 11) & 0xFFFFFF);
			}
		}
	}
	#end

	/** A mask cuts there too. What is drawn into has nothing for that until there is a mask in it, and takes no more than its colors. */
	public function testAMaskInIt():Void {
		if (rig == null) {
			Assert.pass();
			return;
		}
		for (way in ["filtered", "blended", "kept drawn", "a texture", "a smooth texture"]) for (masked in [false, true]) {
			var group = new Sprite(), content = new Sprite(), mask = new Sprite(), wrong = 0, into:RenderTexture = null, shown:Sprite = group;
			content.addChild(quad(0, 0, SIZE, SIZE, 0x3080F0));
			mask.addChild(quad(2, 3, 10, 8, 0));
			mask.addChild(quad(20, 20, 5, 5, 0));
			if (masked) content.mask = mask;
			group.addChild(content);
			#if !vulkan
			var before = rig.context.getTextureMemoryStats().totalBytes;
			#end
			switch (way) {
				case "filtered": group.filter = same();
				case "blended": group.blendMode = BlendMode.DIFFERENCE;
				case "kept drawn": group.cacheMode = CacheMode.SOURCE;
				case _:
					into = new RenderTexture(rig.runtime, SIZE, SIZE, true, false, 1, way == "a texture" ? 1 : 4);
					stage.addChild(group);
					into.draw(group);
					stage.removeChild(group);
					shown = new Sprite();
					shown.addChild(new Image(into));
			}
			#if !vulkan
			if (into != null && way == "a texture") {
				var took = rig.context.getTextureMemoryStats().totalBytes - before, colors = SIZE * SIZE * 4.0;
				Assert.isTrue(masked ? took > colors : took == colors, 'masked $masked: $took bytes');
			}
			#end
			stage.addChild(shown);
			for (_ in 0...2) {
				var seen = rig.drawStaged(stage, SIZE, SIZE);
				for (y in 0...SIZE) for (x in 0...SIZE) {
					var has = !masked || x >= 2 && x < 12 && y >= 3 && y < 11 || x >= 20 && x < 25 && y >= 20 && y < 25;
					if ((seen.get(x, y) & 0xFFFFFF) != (has ? 0x3080F0 : 0)) wrong++;
				}
			}
			Assert.equals(0, wrong, '$way, masked $masked: $wrong wrong');
			shown.dispose();
			if (into != null) {
				into.dispose();
				group.dispose();
			}
		}
	}

	/** However deep in it something is clipped, a blend knows where on the screen it is. */
	public function testDeepInABlend():Void {
		if (rig == null) {
			Assert.pass();
			return;
		}
		var first:PictureFixture = null;
		for (deep in 0...30) {
			var group = new Sprite(), at = group;
			for (_ in 0...deep) {
				var next = new Sprite();
				at.addChild(next);
				at = next;
			}
			var last = new Sprite();
			last.addChild(quad(0, 0, 30, 20, 0x20A0F0));
			last.clipRect = new Rectangle(2, 3, 11, 9);
			at.addChild(last);
			group.x = 17;
			group.y = 13;
			group.blendMode = BlendMode.DIFFERENCE;
			stage.addChild(quad(0, 0, 25, 30, 0x808080));
			stage.addChild(quad(25, 0, 23, 20, 0xC0C0C0));
			stage.addChild(group);
			var seen = rig.drawStaged(stage, SIZE, SIZE);
			stage.removeChildren();
			group.dispose();
			if (first == null) first = seen;
			var wrong = PageAudit.unlike(seen, first);
			Assert.isNull(wrong, '$deep deep: $wrong');
		}
		Assert.equals(0x602070, first.get(20, 17) & 0xFFFFFF);
	}

	function tiles(x:Float, y:Float):TileMap {
		var map = new TileMap(10, 10, 1, 1), set = new Tileset();
		map.renderMode = TileMapRenderMode.DIRECT;
		map.textureSmoothing = TextureSmoothing.NONE;
		set.addTile(0, page);
		map.addLayer("ground", set).setTile(0, 0, 0);
		map.x = x;
		map.y = y;
		return map;
	}

	static function same():ColorMatrixFilter return new ColorMatrixFilter([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);

	static function quad(x:Float, y:Float, width:Float, height:Float, color:Int):Quad {
		var made = new Quad(width, height, color);
		made.x = x;
		made.y = y;
		return made;
	}
}
