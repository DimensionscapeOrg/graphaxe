package cases.rendering;

import gx.display.BlendMode;
import gx.display.DisplayObject;
import gx.display.Image;
import gx.display.MeshBatch;
import gx.display.Quad;
import gx.display.QuadSection;
import gx.display.Sprite;
import gx.display.TileMap;
import gx.display.TileMapRenderMode;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.particles.ParticleBatch;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureSmoothing;
import gx.textures.Tileset;
import support.GlRig;
import support.HandDrawn;
import support.Lot;
import support.PageAudit;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/**
 * Scenes of all sorts of things on whole pixels, against pictures worked out by hand: whatever is put in one draw with
 * whatever, the right part of the right picture is in the right place, in the right order.
 */
class BatchPixelsWebGlTest extends Test {
	static inline final SIZE = 48;

	var rig:Null<GlRig>;
	var lot:Lot;
	var pages:Array<Texture>;
	var arts:Array<PictureFixture>;
	var families:Array<TextureArrayFamily>;
	/** Of each thing in a scene, what it can't share a draw without. **/
	var kinds:Array<String> = [];

	public function testAnyMixtureInAnyNumberOfTextures():Void {
		for (way in [{slots: 0, api: "webgl2"}, {slots: 1, api: "webgl2"}, {slots: 2, api: "webgl2"}, {slots: 4, api: "webgl2"}, {slots: 0, api: "webgl"}, {slots: 2, api: "webgl"}]) {
			if (!open(way.slots, way.api)) continue;
			for (round in 0...60) {
				lot = new Lot(round + 1);
				kinds = [];
				var hand = new HandDrawn(SIZE, SIZE, 0x406080), scene = new Sprite(), count = 2 + lot.below(14);
				for (_ in 0...count) scene.addChild(thing(hand, 0, 0, 1, null, 0));
				var seen = rig.draw(scene, SIZE, SIZE, 0x406080);
				var wrong = PageAudit.unlike(seen, hand.picture, 4);
				Assert.isNull(wrong, 'round $round, ${way.slots} textures, ${way.api}: $wrong');
				if (GlRig.COUNTS) Assert.equals(rig.last.glDraws, rig.last.draws, 'round $round, ${way.slots}, ${way.api}: draws counted');
				// With room for every picture, only another kind of thing ends a draw
				if (way.slots == 0) {
					var runs = 0;
					for (i in 0...kinds.length) if (i == 0 || kinds[i] != kinds[i - 1]) runs++;
					// Vulkan binds one array at a time, so there each change of array begins another
					if (!GlRig.BINDS_ARRAYS_TOGETHER) runs = kinds.length;
					Assert.isTrue(rig.last.draws <= runs, 'round $round, ${way.api}: ${rig.last.draws} draws where $runs would do');
				}
				scene.dispose();
			}
			Assert.equals(0, rig.error());
			close();
		}
	}

	/** More than one draw can point at. The last of them are as right as the first. */
	public function testMoreThanADrawCanHold():Void {
		if (!open(0, "webgl2")) return;
		var hand = new HandDrawn(SIZE, SIZE, 0), scene = new Sprite(), count = 16383 * 2 + 5;
		for (i in 0...count) {
			var x = (i * 7) % SIZE, y = Std.int(i / 5) % SIZE, page = i % 3, made:Quad = page == 0 ? new Quad(1, 1, i & 0xFFFFFF) : sharp(new Image(pages[page]));
			made.x = x;
			made.y = y;
			scene.addChild(made);
			// Only what isn't covered later matters, and there is a lot of it
			if (i >= count - SIZE * SIZE * 5) if (page == 0) hand.rect(x, y, 1, 1, (_, _) -> 0xFFFFFFFF, i & 0xFFFFFF, 1, NORMAL);
			else hand.rect(x, y, arts[page].width, arts[page].height, arts[page].get, 0xFFFFFF, 1, NORMAL);
		}
		var wrong = PageAudit.unlike(rig.draw(scene, SIZE, SIZE), hand.picture, 1);
		Assert.isNull(wrong, wrong);
		Assert.equals(3, rig.last.draws);
		Assert.equals(count, rig.last.quads);
		scene.dispose();
		close();
	}

	/** Particles by the thousand, of several pictures, before and after things that aren't particles. */
	public function testManyParticles():Void {
		for (api in ["webgl2", "webgl"]) for (inArray in [false, true]) {
			if (!open(0, api)) return;
			var hand = new HandDrawn(SIZE, SIZE, 0x102030), scene = new Sprite(), first = inArray ? 4 : 0;
			lot = new Lot(9);
			for (group in 0...4) {
				scene.addChild(quad(hand, 0, 0, 1, null));
				for (_ in 0...2) scene.addChild(particles(hand, 0, 0, 1, null, 300, [first + group % 2, first + 1, first + 2], group < 2 ? NORMAL : BlendMode.ADD));
			}
			var wrong = PageAudit.unlike(rig.draw(scene, SIZE, SIZE, 0x102030), hand.picture, 4);
			Assert.isNull(wrong, '$api, $inArray: $wrong');
			Assert.equals(0, rig.error());
			Assert.isTrue(rig.last.draws <= 8, '${rig.last.draws} draws, $api, $inArray');
			scene.dispose();
			close();
		}
	}

	#if (js && html5)
	/** What is on the screen doesn't change when nothing did, nor do the numbers told. */
	public function testAFrameDrawnTwiceIsTheSame():Void {
		if (!open(0, "webgl2")) return;
		lot = new Lot(77);
		var hand = new HandDrawn(SIZE, SIZE, 0), scene = new Sprite();
		for (_ in 0...30) scene.addChild(thing(hand, 0, 0, 1, null, 0));
		var before = rig.draw(scene, SIZE, SIZE);
		rig.draw(scene, SIZE, SIZE);
		var counts = haxe.Json.stringify(rig.last);
		for (_ in 0...3) {
			Assert.isNull(PageAudit.unlike(rig.draw(scene, SIZE, SIZE), before));
			Assert.equals(counts, haxe.Json.stringify(rig.last));
			if (GlRig.COUNTS) Assert.equals(0, rig.last.textureBytes);
		}
		scene.dispose();
		close();
	}
	#end

	function thing(hand:HandDrawn, x:Int, y:Int, alpha:Float, clip:Array<Int>, depth:Int):DisplayObject {
		return switch (lot.below(depth < 2 ? 9 : 7)) {
			case 0 | 1: quad(hand, x, y, alpha, clip);
			case 2 | 3: image(hand, x, y, alpha, clip);
			case 4: several(hand, x, y, alpha, clip);
			case 5: section(hand, x, y, alpha, clip);
			case 6: lot.chance(2) ? particles(hand, x, y, alpha, clip, 1 + lot.below(9), [lot.below(8)]) : tiles(hand, x, y, alpha, clip);
			default: group(hand, x, y, alpha, clip, depth);
		}
	}

	function quad(hand:HandDrawn, x:Int, y:Int, alpha:Float, clip:Array<Int>):Quad {
		var made = new Quad(1 + lot.below(20), 1 + lot.below(20), lot.below(0x1000000));
		var own = place(made);
		kind(made.blendMode, clip, "plain");
		hand.rect(x + Std.int(made.x), y + Std.int(made.y), Std.int(made.width), Std.int(made.height), (_, _) -> 0xFFFFFFFF, made.color, alpha * own, made.blendMode, clip);
		return made;
	}

	function image(hand:HandDrawn, x:Int, y:Int, alpha:Float, clip:Array<Int>):Image {
		var which = lot.below(pages.length), art = arts[which], texture = pages[which], left = 0, top = 0;
		if (lot.chance(3)) {
			// A part of a page, with clear room round it
			art = art.cut(2, 1, 5, 4);
			texture = Texture.fromTexture(texture, new Rectangle(2, 1, 5, 4), new Rectangle(-3, -2, 10, 9));
			left = 3;
			top = 2;
		}
		var made = new Image(texture, lot.chance(2) ? 0xFFFFFF : lot.below(0x1000000)), own = place(made), scale = 1;
		// At its own size on whole pixels, smooth is as sharp as sharp
		if (lot.chance(2)) made.textureSmoothing = TextureSmoothing.BILINEAR else {
			sharp(made);
			made.scaleX = made.scaleY = scale = 1 + lot.below(3);
		}
		kind(made.blendMode, clip, made.textureSmoothing + home(which));
		hand.rect(x + Std.int(made.x) + left * scale, y + Std.int(made.y) + top * scale, art.width * scale, art.height * scale,
			(px, py) -> art.get(Std.int(px / scale), Std.int(py / scale)), made.color, alpha * own, made.blendMode, clip);
		return made;
	}

	/** Several pictures in one mesh. **/
	function several(hand:HandDrawn, x:Int, y:Int, alpha:Float, clip:Array<Int>):MeshBatch {
		var made = new MeshBatch(), blend = pickBlend(), own = lot.chance(2) ? 1.0 : 0.5, at = [lot.below(20), lot.below(20)], smooth = lot.chance(2);
		for (_ in 0...2 + lot.below(4)) {
			var which = lot.below(pages.length), one = sharp(new Image(pages[which])), dx = lot.below(14), dy = lot.below(14), part = lot.chance(2) ? 1.0 : 0.6;
			if (smooth) one.textureSmoothing = TextureSmoothing.BILINEAR;
			one.blendMode = blend;
			kind(blend, clip, one.textureSmoothing + home(which));
			if (made.addMesh(one, new Matrix(1, 0, 0, 1, dx, dy), part))
				hand.rect(x + at[0] + dx, y + at[1] + dy, arts[which].width, arts[which].height, arts[which].get, 0xFFFFFF, alpha * own * part, blend, clip);
			one.dispose();
		}
		made.blendMode = blend;
		made.alpha = own;
		made.x = at[0];
		made.y = at[1];
		return made;
	}

	/** Not a plain rectangle of two triangles: the right half of one, or all of it in five. **/
	function section(hand:HandDrawn, x:Int, y:Int, alpha:Float, clip:Array<Int>):QuadSection {
		var width = 2 * (1 + lot.below(8)), height = 1 + lot.below(15), half = lot.chance(2), made = new QuadSection(width, height, lot.below(0x1000000));
		if (half) made.ratio = 0.5;
		var own = place(made), left = half ? Std.int(width / 2) : 0;
		kind(made.blendMode, clip, "plain");
		hand.rect(x + Std.int(made.x) + left, y + Std.int(made.y), width - left, height, (_, _) -> 0xFFFFFFFF, made.color, alpha * own, made.blendMode, clip);
		return made;
	}

	function particles(hand:HandDrawn, x:Int, y:Int, alpha:Float, clip:Array<Int>, count:Int, of:Array<Int>, ?blend:BlendMode):ParticleBatch {
		var made = new ParticleBatch(pages[of[0]], count), own = lot.chance(2) ? 1.0 : 0.7;
		made.textureSmoothing = TextureSmoothing.NONE;
		for (i in 1...of.length) made.addTextureVariant(pages[of[i]]);
		made.blendMode = blend != null ? blend : lot.chance(3) ? BlendMode.ADD : BlendMode.NORMAL;
		made.alpha = own;
		kind(made.blendMode, clip, "particles" + home(of[0]));
		for (i in 0...count) {
			var frame = lot.below(of.length), art = arts[of[frame]], left = lot.below(SIZE) - 4, top = lot.below(SIZE) - 4, tint = [for (_ in 0...3) lot.below(3) * 127.5 / 255], part = lot.chance(2) ? 1 : 0.4;
			made.quads.x[i] = left + art.width / 2;
			made.quads.y[i] = top + art.height / 2;
			made.quads.rotation[i] = 0;
			made.quads.scaleX[i] = made.quads.scaleY[i] = 1;
			made.quads.red[i] = tint[0];
			made.quads.green[i] = tint[1];
			made.quads.blue[i] = tint[2];
			made.quads.alpha[i] = part;
			made.quads.frame[i] = frame;
			var color = (Std.int(tint[0] * 255) << 16) | (Std.int(tint[1] * 255) << 8) | Std.int(tint[2] * 255);
			hand.rect(x + left, y + top, art.width, art.height, art.get, color, alpha * own * part, made.blendMode, clip);
		}
		made.quads.count = count;
		made.setParticlesChanged();
		return made;
	}

	function tiles(hand:HandDrawn, x:Int, y:Int, alpha:Float, clip:Array<Int>):TileMap {
		var made = new TileMap(8, 6, 2, 2), set = new Tileset(), left = lot.below(16), top = lot.below(16);
		made.renderMode = lot.chance(2) ? TileMapRenderMode.SHARED : TileMapRenderMode.DIRECT;
		made.textureSmoothing = TextureSmoothing.NONE;
		// All of a tile's own size: of others some pixels would fall between two of the picture's, and either is right
		var from = [0, 4, 6, 7];
		for (id in 0...4) set.addTile(id, pages[from[id]]);
		var layer = made.addLayer("ground", set);
		for (row in 0...4) for (column in 0...4) if (!lot.chance(4)) {
			var id = lot.below(4), art = arts[from[id]];
			layer.setTile(column, row, id);
			// By itself, a chunk is a draw for each picture at most
			kind("tile" + kinds.length, clip, "");
			hand.rect(x + left + column * 8, y + top + row * 6, 8, 6, art.get, 0xFFFFFF, alpha, NORMAL, clip);
		}
		made.x = left;
		made.y = top;
		return made;
	}

	function group(hand:HandDrawn, x:Int, y:Int, alpha:Float, clip:Array<Int>, depth:Int):Sprite {
		var made = new Sprite(), left = lot.below(16) - 4, top = lot.below(16) - 4, own = lot.chance(2) ? 1.0 : 0.5;
		made.x = left;
		made.y = top;
		made.alpha = own;
		if (lot.chance(2)) {
			var inner = [lot.below(10), lot.below(10), 1 + lot.below(30), 1 + lot.below(30)];
			made.clipRect = new Rectangle(inner[0], inner[1], inner[2], inner[3]);
			clip = both(clip, [inner[0] + x + left, inner[1] + y + top, inner[2], inner[3]]);
		}
		for (_ in 0...1 + lot.below(4)) made.addChild(thing(hand, x + left, y + top, alpha * own, clip, depth + 1));
		return made;
	}

	inline function kind(blend:String, clip:Array<Int>, what:String):Void kinds.push('$blend $clip $what');

	/** Where a page is: arrays and plain textures aren't read in one draw. **/
	function home(page:Int):String return pages[page].data.arrayFamily != null && rig.context.supportsTextureArrays() ? "array" : "plain";

	static function both(a:Null<Array<Int>>, b:Array<Int>):Array<Int> {
		if (a == null) return b;
		var x = a[0] > b[0] ? a[0] : b[0], y = a[1] > b[1] ? a[1] : b[1];
		var right = Std.int(Math.min(a[0] + a[2], b[0] + b[2])), bottom = Std.int(Math.min(a[1] + a[3], b[1] + b[3]));
		return [x, y, right > x ? right - x : 0, bottom > y ? bottom - y : 0];
	}

	function place(node:DisplayObject):Float {
		node.x = lot.below(SIZE) - 6;
		node.y = lot.below(SIZE) - 6;
		node.blendMode = pickBlend();
		return node.alpha = lot.chance(2) ? 1 : (1 + lot.below(9)) / 10;
	}

	function pickBlend():BlendMode return lot.chance(2) ? NORMAL : lot.pick([BlendMode.ADD, BlendMode.MULTIPLY, BlendMode.SCREEN, BlendMode.SUBTRACT, NORMAL, BlendMode.ADD]);

	static function sharp(image:Image):Image {
		image.textureSmoothing = TextureSmoothing.NONE;
		return image;
	}

	/** Eight pages: 0 to 3 by themselves, 4 to 6 in one array and 7 in another. **/
	function open(slots:Int, api:String):Bool {
		rig = GlRig.open(slots, api);
		if (rig == null) {
			Assert.pass();
			return false;
		}
		var stored = [for (i in 0...8) i < 4 ? PictureFixture.numbered(8 + i % 2 * 3, 6 + i, i == 3 ? new Rectangle(1, 2, 7, 5) : null, i) : PictureFixture.numbered(8, 6, null, i)];
		pages = [for (picture in stored) picture.texture()];
		arts = [for (picture in stored) PageAudit.argb(picture)];
		families = [for (id in ["one", "two"]) new TextureArrayFamily(id)];
		for (i in 4...8) families[i < 7 ? 0 : 1].addTexture(pages[i]);
		return true;
	}

	function close():Void {
		for (page in pages) page.dispose();
		for (family in families) family.dispose();
		rig.dispose();
	}
}
