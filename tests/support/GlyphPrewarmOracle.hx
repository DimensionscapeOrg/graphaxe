package support;

import gx.text.Font;
import gx.text.engine.TextShapingSettings;
import gx.utils.TimeTools;

/** Compares character prewarming with the raster glyph IDs requested by a backend.
 * Caller supplies an isolated font; no shared font registries are reset.
 */
@:access(gx.text.Font)
@:access(gx.text.FontAtlas)
class GlyphPrewarmOracle
{
	public static function run(font:Font):Dynamic
	{
		var checks = 0, errors:Array<String> = [], timings:Array<Dynamic> = [];
		function check(ok:Bool, label:String):Void { checks++; if (!ok && errors.length < 16) errors.push(label); }
		function cached(size:Int):Map<Int, Bool>
		{
			var result:Map<Int, Bool> = [], collection = font._fontAtlas._atlasMap.get(size);
			if (collection != null) for (bucket in @:privateAccess collection._bucketsByKey)
				for (id in @:privateAccess bucket._glyphMap.keys()) result.set(id, true);
			return result;
		}
		var text = "WéΩЖWé", settings = new TextShapingSettings(gx.text.AntiAliasType.SUBPIXEL);
		#if (js && html5)
		var expected:Array<Int> = [for (i in 0...text.length) text.charCodeAt(i)];
		#else
		var expected:Array<Int> = [for (glyph in font._font.getGlyphs(text)) (cast glyph:Int)];
		#end
		try
		{
			for (phases in [1, 4])
			{
				settings = new TextShapingSettings(phases == 1 ? gx.text.AntiAliasType.NORMAL : gx.text.AntiAliasType.SUBPIXEL);
				var size = phases == 1 ? 37 : 39, start = TimeTools.nowSeconds();
				font.prewarmCharacters(size, text, settings, 1, phases, false);
				var prewarmMs = (TimeTools.nowSeconds() - start) * 1000, ids = cached(size);
				var missing = 0; for (id in expected) if (!ids.exists(id)) missing++;
				check(missing == 0, 'Prewarm prepares backend glyph IDs ($phases phases); missing=$missing');
				var before = Lambda.count(ids), revisions = [for (page in font._fontAtlas._atlasMap.get(size).atlases) page.revision];
				start = TimeTools.nowSeconds();
				for (id in expected) for (phase in 0...phases) font.getGlyphTileInfo(cast id, size, 1, phase, phases, settings);
				var lookupMs = (TimeTools.nowSeconds() - start) * 1000, after = cached(size), pages = font._fontAtlas._atlasMap.get(size).atlases;
				check(Lambda.count(after) == before, "First real glyph lookup creates no additional cached glyphs");
				check(pages.length == revisions.length, "First real glyph lookup allocates no additional pages");
				var changed = pages.length != revisions.length;
				for (i in 0...Std.int(Math.min(pages.length, revisions.length))) if (pages[i].revision != revisions[i]) changed = true;
				check(!changed, "First real glyph lookup performs no new raster writes");
				start = TimeTools.nowSeconds(); font.prewarmCharacters(size, text, settings, 1, phases, false);
				var repeatMs = (TimeTools.nowSeconds() - start) * 1000;
				for (id in expected) for (phase in 0...phases) {
					var info = font.getGlyphTileInfo(cast id, size, 1, phase, phases, settings);
					var rect = info.tileset.getRect(info.tileIndex), raster = gx.text.TextGlyphRasterizer.rasterize(font, cast id, size, 1, phase, phases, settings);
					var equal = rect.width == raster.bitmapData.width && rect.height == raster.bitmapData.height
						&& info.offsetX == raster.offsetX && info.offsetY == raster.offsetY && info.renderScale == raster.renderScale;
					if (equal) for (y in 0...raster.bitmapData.height) for (x in 0...raster.bitmapData.width) {
						var a = info.tileset.bitmapData.getPixel32(Std.int(rect.x) + x, Std.int(rect.y) + y), b = raster.bitmapData.getPixel32(x, y);
						var aa = (a >>> 24) & 255, ba = (b >>> 24) & 255;
						if (aa != ba) equal = false;
						for (shift in [0, 8, 16]) if (Math.abs(((a >>> shift) & 255) * aa - ((b >>> shift) & 255) * ba) > 255) equal = false;
					}
					check(equal, "Prewarmed pixels and offsets match independent rasterization"); raster.bitmapData.dispose();
				}
				timings.push({phases:phases, prewarmMilliseconds:prewarmMs, lookupMilliseconds:lookupMs,
					repeatMilliseconds:repeatMs, missing:missing,
					cachedBefore:before, cachedAfter:Lambda.count(after), expected:expected});
			}
			var controlText = "!\t\n A\u0378\u0379AA";
			#if (js && html5)
			var controlGlyphs:Array<Int> = [33, 65, 0x378, 0x379, 65, 65];
			#else
			var controlGlyphs:Array<Int> = [for (glyph in font._font.getGlyphs("!A\u0378\u0379AA")) (cast glyph:Int)];
			#end
			settings = new TextShapingSettings();
			var pinKey = "test|glyph-prewarm-oracle";
			font.prewarmCharacters(43, controlText, settings, 1, 1, true, pinKey);
			var ids = cached(43), unique:Map<Int, Bool> = [];
			for (id in controlGlyphs) unique.set(id, true);
			check(Lambda.count(ids) == Lambda.count(unique), "Controls are ignored and duplicate or missing native glyphs share one cache entry");
			for (id in unique.keys()) check(ids.exists(id), "Native low-index and missing glyphs are valid prewarm targets");
			var pages = font._fontAtlas._atlasMap.get(43).atlases;
			check(pages.length > 0, "Prewarm produced a raster page");
			for (page in pages) check(page.isPinned, "Prewarm pins the actual cached pages");
			// Other text's glyphs may be on those pages, and hold them.
			var others = [for (page in pages) @:privateAccess page._pinCount - 1];
			font.prewarmCharacters(43, controlText, settings, 1, 1, true, pinKey);
			Font.releasePrewarm(pinKey);
			for (i in 0...pages.length) check(@:privateAccess pages[i]._pinCount == others[i], "Repeated requests do not leak pins after release");
		}
		catch (error:Dynamic) errors.push(Std.string(error));
		return {success:errors.length == 0, assertions:checks, errors:errors, timings:timings};
	}
}
