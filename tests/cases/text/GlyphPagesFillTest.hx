package cases.text;

import gx.display.BitmapData;
import gx.errors.StateError;
import gx.math.Rectangle;
import gx.text.AntiAliasType;
import gx.text.Font;
import gx.text.FontAtlas;
import gx.text.FontAtlas.AtlasCollection;
import gx.text.FontAtlas.AtlasObject;
import gx.text.FontAtlas.GlyphPages;
import gx.text.FontAtlas.GlyphRenderInfo;
import gx.text.GlyphCacheManager;
import gx.text.TextGlyphRasterizer;
import gx.text.engine.TextShapingSettings;
import gx.textures.TextureTree;
import utest.Assert;
import utest.Test;

/** Letters are kept on pages as they are drawn: each by itself, at its size and way, for as long as somebody has a use for them. */
@:access(gx.text.Font)
@:access(gx.text.FontAtlas)
@:access(gx.text.AtlasCollection)
@:access(gx.text.AtlasObject)
class GlyphPagesFillTest extends Test {
	static inline final LETTERS = "AgWi.@";

	static final SIZES = [9, 24, 60];

	var font:Font;
	var resident:Int;
	var bytes:Int;
	var pages:Int;

	function setup():Void {
		font = Font.resolve("_sans");
		resident = FontAtlas.maxResidentAtlasBytes;
		bytes = FontAtlas.residentAtlasBytes;
		pages = FontAtlas.residentAtlasPageCount;
	}

	function teardown():Void {
		FontAtlas.maxResidentAtlasBytes = resident;
		Assert.equals(bytes, FontAtlas.residentAtlasBytes);
		Assert.equals(pages, FontAtlas.residentAtlasPageCount);
	}

	/** At any size and place in a pixel, filled or as an outline, by itself or many in one go, a letter on a page is the letter. */
	public function testEachIsOnItsPageAsItIsDrawn():Void {
		for (together in [false, true]) {
			var shared = new GlyphPages(256), kept = [for (_ in SIZES) new AtlasCollection(shared)], found:Array<{info:GlyphRenderInfo, letter:Int, size:Int, ratio:Float, phase:Int, stroke:Int}> = [];
			if (together) FontAtlas.beginCacheBatch();
			for (at in 0...SIZES.length) for (ratio in [1.0, 1.5]) for (phase in 0...2) for (stroke in [0, 3]) for (i in 0...LETTERS.length) {
				var letter = LETTERS.charCodeAt(i), size = SIZES[at];
				found.push({info: kept[at].addGlyph(cast letter, font, size, ratio, phase, 2, null, stroke), letter: letter, size: size, ratio: ratio, phase: phase, stroke: stroke});
			}
			if (together) {
				Assert.equals(0, inkOf(found[0].info), "Nothing is written before the last of them");
				FontAtlas.endCacheBatch();
			}
			for (one in found) {
				var drawn = TextGlyphRasterizer.rasterize(font, cast one.letter, one.size, one.ratio, one.phase, 2, TextShapingSettings.resolve(null)), name = '${one.letter} at ${one.size}, ${one.ratio}, ${one.phase}, ${one.stroke}';
				if (one.stroke > 0) drawn = TextGlyphRasterizer.stroke(drawn, one.stroke);
				var page = pageOf(one.info), rect = page.getRect(one.info.tileIndex);
				Assert.equals(drawn.bitmapData.width, Std.int(rect.width), name);
				Assert.equals(drawn.bitmapData.height, Std.int(rect.height), name);
				Assert.isTrue(inkOf(one.info) > 0, name);
				Assert.equals(0, differing(page.bitmapData, rect, drawn.bitmapData), name);
				Assert.equals(drawn.offsetX, one.info.offsetX);
				Assert.equals(drawn.offsetY, one.info.offsetY);
				Assert.equals(drawn.renderScale, one.info.renderScale);
			}
			for (one in kept) {
				for (page in one.atlases) checkApart(page);
				one.dispose();
			}
		}
	}

	/** Asked for again it is the same one, and one that looks otherwise is another. */
	public function testKeptOnceForEachWay():Void {
		var kept = new AtlasCollection(), sharp = new TextShapingSettings(AntiAliasType.SUBPIXEL, 100, 0), thick = new TextShapingSettings(AntiAliasType.SUBPIXEL, 0, 100);
		var ask = (ratio:Float, phase:Int, phases:Int, settings:Null<TextShapingSettings>, stroke:Int) -> kept.addGlyph(cast 65, font, 20, ratio, phase, phases, settings, stroke);
		var ways = [ask(1, 0, 1, null, 0), ask(2, 0, 1, null, 0), ask(1, 0, 4, null, 0), ask(1, 1, 4, null, 0), ask(1, 3, 4, null, 0), ask(1, 0, 1, sharp, 0), ask(1, 0, 1, thick, 0),
			ask(1, 0, 1, null, 1), ask(1, 0, 1, null, 2), ask(1, 0, 1, null, TextGlyphRasterizer.MAX_STROKE_RADIUS)];
		for (i in 0...ways.length) for (j in 0...i) Assert.isFalse(ways[i] == ways[j], '$i, $j');
		var again = [ask(1, 0, 1, null, 0), ask(2, 0, 1, null, 0), ask(1, 4, 4, null, 0), ask(1, -3, 4, null, 0), ask(1, 7, 4, null, 0), ask(1, 0, 1, sharp, 0), ask(1, 0, 1, thick, 0),
			ask(1, 0, 1, null, 1), ask(1, 0, 1, null, 2), ask(1, 0, 1, null, 50)];
		for (i in 0...ways.length) Assert.isTrue(ways[i] == again[i], '$i');
		// What makes no sense is as nothing said
		for (one in [ask(0, 0, 1, null, 0), ask(-1, 0, 1, null, 0), ask(1, 0, 0, null, 0), ask(1, 5, -2, null, 0), ask(1, 0, 1, null, -4)]) Assert.isTrue(one == ways[0]);
		Assert.equals(1, kept.atlases.length);
		Assert.equals(ways.length, kept.atlases[0].numRects);
		kept.dispose();
	}

	/** Pages are filled to the edge and no further, none on another, and one too large for them has a page of its size. */
	public function testPagesAreFilledToTheEdge():Void {
		var pages = new GlyphPages(64), set = pages.getPageSet(64), sizes = [[64, 20], [31, 20], [32, 20], [30, 22], [33, 22], [1, 1], [64, 64], [10, 64], [53, 64], [1, 64], [64, 1]];
		var placed = [];
		for (size in sizes) {
			var glyph = new BitmapData(size[0], size[1], true, 0xFFFFFFFF), at = set.reserveGlyphSlot(glyph);
			var rect = at.atlas.getRect(at.tileIndex);
			Assert.isTrue(rect.x == at.x && rect.y == at.y && rect.width == size[0] && rect.height == size[1], '$size');
			placed.push(set.atlases.indexOf(at.atlas));
			glyph.dispose();
		}
		// Three rows of 20, 20 and 22 with a pixel between them fill 64 exactly
		Assert.same([0, 0, 0, 0, 0, 1, 2, 3, 3, 4, 5], placed);
		for (page in set.atlases) checkApart(page);
		// The smallest there is that holds it
		var middle = pages.getPageSet(128), large = pages.getPageSet(256);
		Assert.isTrue(pages.getPageSet(100) == middle && pages.getPageSet(128) == middle && pages.getPageSet(129) == large && pages.getPageSet(3) == set);
		Assert.equals(128, middle.pageDimension);
		pages.dispose();
		// With letters: the small share pages, a huge one has its own, and the small go on where they were
		var shared = new GlyphPages(GlyphPages.OWN_PAGE_SIZE), kept = new AtlasCollection(shared), big = new AtlasCollection(shared);
		var small = pageOf(kept.addGlyph(cast 65, font, 20)), huge = pageOf(big.addGlyph(cast 87, font, 400)), next = pageOf(kept.addGlyph(cast 66, font, 20));
		Assert.equals(GlyphPages.OWN_PAGE_SIZE, small.bitmapData.width);
		Assert.equals(512, huge.bitmapData.width);
		Assert.isTrue(next == small);
		Assert.isTrue(fits(huge));
		Assert.equals(512 * 512 * 4 + 256 * 256 * 4, FontAtlas.residentAtlasBytes - bytes);
		big.dispose();
		kept.dispose();
	}

	/** The room of a font that nobody has a use for is given back, but not what another still uses, nor what is still to be written. */
	public function testGivenBack():Void {
		var shared = new GlyphPages(256), first = new AtlasCollection(shared), second = new AtlasCollection(shared), other = font;
		var one = first.addGlyph(cast 65, font, 20), two = second.addGlyph(cast 66, font, 30), page = pageOf(one);
		Assert.isTrue(pageOf(two) == page);
		first.dispose();
		first.dispose();
		Assert.isFalse(page.isRetired);
		Assert.isTrue(second.addGlyph(cast 66, font, 30) == two && inkOf(two) > 0);
		Assert.equals(0, first.atlases.length);
		second.dispose();
		Assert.isTrue(page.isRetired);
		Assert.equals(pages, FontAtlas.residentAtlasPageCount);
		// Asked for again after that, it is drawn again
		var anew = second.addGlyph(cast 66, font, 30);
		Assert.isFalse(anew == two);
		Assert.isTrue(inkOf(anew) > 0);
		second.dispose();
		// Gone before it was written
		FontAtlas.beginCacheBatch();
		var late = first.addGlyph(cast 65, font, 20), stays = second.addGlyph(cast 66, font, 20);
		first.dispose();
		FontAtlas.endCacheBatch();
		Assert.isTrue(inkOf(stays) > 0);
		Assert.equals(0, inkOf(late), "Nothing is written for one that went");
		second.dispose();
		// The page went, and what was to be written there with it
		FontAtlas.beginCacheBatch();
		first.addGlyph(cast 65, font, 20);
		shared.dispose();
		FontAtlas.endCacheBatch();
		first.dispose();
	}

	/** Over what may be kept, the pages least used go, and their letters are drawn again when they're wanted. */
	public function testLeastUsedGoFirst():Void {
		var shared = new GlyphPages(256), kept = new AtlasCollection(shared), infos = [], letter = 33;
		while (kept.atlases.length < 4) {
			infos.push(kept.addGlyph(cast letter, font, 60));
			letter++;
		}
		var all = [for (info in infos) pageOf(info)], order = [all[0]];
		for (page in all) if (order.indexOf(page) == -1) order.push(page);
		// The first page is used again, so that the second is the oldest
		Assert.isTrue(kept.addGlyph(cast 33, font, 60) == infos[0]);
		FontAtlas.maxResidentAtlasBytes = bytes + 3 * 256 * 256 * 4;
		// What was there before may go as well, but nothing here before the second
		Assert.isFalse(order[0].isRetired);
		Assert.isFalse(order[3].isRetired);
		FontAtlas.maxResidentAtlasBytes = 1;
		// The one being filled stays whatever is asked
		Assert.same([true, true, true, false], [for (page in order) page.isRetired]);
		Assert.isTrue(kept.atlases.length == 1 && kept.atlases[0] == order[3]);
		for (i in 0...infos.length) if (all[i] == order[3]) Assert.isTrue(kept.addGlyph(cast 33 + i, font, 60) == infos[i], '$i');
		for (i in 0...infos.length) if (all[i] != order[3]) {
			var again = kept.addGlyph(cast 33 + i, font, 60);
			Assert.isFalse(again == infos[i], '$i');
			// 127 to 160 have no picture
			Assert.isTrue(i > 93 || inkOf(again) > 0, '$i');
			Assert.equals(1, kept.atlases.length);
		}
		kept.dispose();
		shared.dispose();
		pages = FontAtlas.residentAtlasPageCount;
		bytes = FontAtlas.residentAtlasBytes;
	}

	/** A font that is reset or let go gives its pages back, its own as well as its part of those all fonts share. */
	public function testAFontGivesItsPagesBack():Void {
		for (own in [false, true]) for (reset in [false, true]) {
			var one = new Font(), tree = own ? new TextureTree() : null;
			one.setupSynthetic(Font.FONT_TYPE_DEVICE, "test", "Arial", Font.FONT_STYLE_REGULAR, false, 'test|back$own$reset', null);
			var atlas = one._fontAtlas;
			if (own) one.glyphTextureTree = tree;
			var info = atlas.cacheGlyph(cast 65, 20), page = pageOf(info), larger = atlas.cacheGlyph(cast 65, 40);
			Assert.isTrue(page.textureTree == tree);
			Assert.isTrue(pageOf(larger) == page, "Every size is in the same pages");
			Assert.equals(own ? GlyphPages.OWN_PAGE_SIZE : GlyphPages.SHARED_PAGE_SIZE, page.bitmapData.width);
			Assert.isTrue(atlas.cacheGlyph(cast 65, 20) == info);
			var kept = page.bitmapData;
			if (reset) {
				atlas.reset();
				Assert.isFalse(atlas.cacheGlyph(cast 65, 20) == info);
				// And with nothing kept it may have another tree
				atlas.reset();
				one.glyphTextureTree = null;
			}
			atlas.dispose();
			atlas.dispose();
			if (own) Assert.isTrue(page.isRetired && kept.width == 0);
			Assert.equals(pages, FontAtlas.residentAtlasPageCount, '$own, $reset');
			if (tree != null) tree.dispose();
		}
	}

	/** What a page tells of its changes covers all that changed since, or says that it doesn't know. */
	public function testAPageTellsWhatChanged():Void {
		var kept = new AtlasCollection(), page = pageOf(kept.addGlyph(cast 65, font, 20)), first = page.revision;
		var rects = [for (letter in [66, 67, 68]) page.getRect(kept.addGlyph(cast letter, font, 20).tileIndex)];
		Assert.equals(first + 3, page.revision);
		for (i in 0...3) {
			var since = page.dirtyPixelsSince(first + i);
			for (j in i...3) Assert.isTrue(since.containsRect(rects[j]), '$i, $j');
			if (i > 0) Assert.isFalse(since.containsRect(rects[i - 1]));
		}
		// Written on by somebody who doesn't say where
		page.revision++;
		Assert.isNull(page.dirtyPixelsSince(first));
		page.markGlyphPixelsChanged(new Rectangle(1, 1, 2, 2));
		Assert.isNull(page.dirtyPixelsSince(first));
		Assert.equals(2.0, page.dirtyPixelsSince(first + 4).width);
		// Held for the card, and no more than it was
		Assert.raises(() -> page.releaseBacking(), StateError);
		page.retainBacking();
		page.releaseBacking();
		Assert.raises(() -> page.releaseBacking(), StateError);
		kept.dispose();
		Assert.raises(() -> page.retainBacking(), StateError);
	}

	// -- What the tests are made with

	static function pageOf(info:GlyphRenderInfo):AtlasObject return cast info.tileset;

	static function inkOf(info:GlyphRenderInfo):Int {
		var page = pageOf(info), ink = 0;
		if (page.bitmapData == null || page.bitmapData.width == 0) return 0;
		var rect = page.getRect(info.tileIndex);
		for (y in Std.int(rect.y)...Std.int(rect.bottom)) for (x in Std.int(rect.x)...Std.int(rect.right)) if (page.bitmapData.getPixel32(x, y) >>> 24 > 0) ink++;
		return ink;
	}

	/** How many pixels of a page aren't as they were drawn. A canvas may bring a clear one back a step off. */
	static function differing(page:BitmapData, rect:Rectangle, drawn:BitmapData):Int {
		var wrong = 0;
		for (y in 0...drawn.height) for (x in 0...drawn.width) {
			if (Math.abs((page.getPixel32(Std.int(rect.x) + x, Std.int(rect.y) + y) >>> 24) - (drawn.getPixel32(x, y) >>> 24)) > 1) wrong++;
		}
		return wrong;
	}

	static function fits(page:AtlasObject):Bool {
		for (i in 0...page.numRects) if (!page.bitmapData.rect.containsRect(page.getRect(i))) return false;
		return true;
	}

	/** Everything within the page, with a clear pixel between any two, and nothing written beside them. */
	static function checkApart(page:AtlasObject):Void {
		Assert.isTrue(fits(page));
		var rects = [for (i in 0...page.numRects) page.getRect(i)], close = 0, stray = 0, width = page.bitmapData.width, taken = haxe.io.Bytes.alloc(width * page.bitmapData.height);
		for (i in 0...rects.length) {
			var a = rects[i];
			for (j in 0...i) {
				var b = rects[j];
				if (a.x < b.right + 1 && b.x < a.right + 1 && a.y < b.bottom + 1 && b.y < a.bottom + 1) close++;
			}
			for (y in Std.int(a.y)...Std.int(a.bottom)) taken.fill(y * width + Std.int(a.x), Std.int(a.width), 1);
		}
		for (y in 0...page.bitmapData.height) for (x in 0...width) if (taken.get(y * width + x) == 0 && page.bitmapData.getPixel32(x, y) != 0) stray++;
		Assert.equals(0, close);
		Assert.equals(0, stray);
	}
}
