package cases.text;

import gx.display.BitmapData;
import gx.rendering.SDFMaterial;
import gx.text.EmbeddedFontRenderMode;
import gx.text.Font;
import gx.text.RichTextField;
import gx.text.TextGlyphRasterizer;
import gx.text._internal.EmbeddedMsdfFontData;
import gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer;
import gx.text.extensions.TextDecorationLayer;
import gx.text.extensions.TextFieldExtensions;
import gx.text.extensions.builtin.TextStrokeFormatExtension;
import gx.text.extensions.decoration.TextStrokeDecorationExtension;
import utest.Assert;
import utest.Test;

/**
 * A format's stroke draws by itself: a field whose text carries one draws its outline under the text with no
 * decoration attached, as it draws HTML strikethrough; attaching the decoration only overrides it. The outline is one
 * quad per glyph: an outline tile (the glyph's raster grown round by the thickness) for raster glyphs, and the glyph's
 * own distance field, filled further out, for text drawn from an MSDF atlas. Never a ring of glyph copies.
 */
@:access(gx.text.RichTextField)
@:access(gx.text.RichTextFormat)
@:access(gx.text.Font)
@:access(gx.text._internal.EmbeddedMsdfFontData)
@:access(gx.text._internal.renderer.TilemapTextRenderer)
@:access(gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer)
class TextStrokeTest extends Test {
	static inline final STROKE = 0x112233;
	static inline final TEXT = "Stroke";

	static function field(stroke:Int, ?mode:EmbeddedFontRenderMode):RichTextField {
		var field = new RichTextField();
		var format = field.defaultTextFormat;
		format.size = 20;
		format.color = 0xFFFFFF;
		if (stroke > 0) TextStrokeFormatExtension.setTextStroke(format, STROKE, stroke);
		field.defaultTextFormat = format;
		if (mode != null) field.embeddedFontRenderMode = mode;
		field.text = TEXT;
		field._update();
		return field;
	}

	static function glyphCommands(field:RichTextField):Int {
		return field._decorationContext == null ? 0 : field._decorationContext.glyphCommands.length;
	}

	static function outlineCommands(field:RichTextField):Int {
		return field._decorationContext == null ? 0 : field._decorationContext.outlineCommands.length;
	}

	static function renderer(field:RichTextField):GraphaxeTextRenderer {
		return field._tilemapTextRenderer._renderer;
	}

	public function testAFormatsStrokeDrawsWithNoDecorationAttached():Void {
		var stroked = field(2);
		Assert.isNull(stroked.extensions);
		Assert.equals(1, outlineCommands(stroked), "a stroked format drew no outline");
		Assert.equals(0, glyphCommands(stroked), "a stroke drew glyph copies");
		var command = stroked._decorationContext.outlineCommands[0];
		Assert.equals(STROKE, command.color);
		Assert.equals(2, command.thickness);
		Assert.equals(TextDecorationLayer.UNDER_TEXT, command.layer);
		stroked.dispose();
	}

	public function testTextWithNoStrokeDrawsNoOutline():Void {
		var plain = field(0);
		Assert.equals(0, outlineCommands(plain));
		Assert.equals(0, glyphCommands(plain));
		Assert.equals(0, renderer(plain).decorationQuadCount);
		plain.dispose();
	}

	public function testAnAttachedStrokeDecorationReplacesTheBuiltInOne():Void {
		var builtIn = field(2);
		var attached = new RichTextField();
		attached.extensions = new TextFieldExtensions(null, [new TextStrokeDecorationExtension(0x445566)]);
		var format = attached.defaultTextFormat;
		format.size = 20;
		TextStrokeFormatExtension.setTextStroke(format, STROKE, 2);
		attached.defaultTextFormat = format;
		attached.text = TEXT;
		attached._update();
		// Drawn once, by the attached decoration, with its color: not again by the field
		Assert.equals(outlineCommands(builtIn), outlineCommands(attached));
		Assert.equals(renderer(builtIn).decorationQuadCount, renderer(attached).decorationQuadCount);
		for (command in attached._decorationContext.outlineCommands) Assert.equals(0x445566, command.color);
		builtIn.dispose();
		attached.dispose();
	}

	public function testRemovingTheStrokeClearsTheOutline():Void {
		var stroked = field(2);
		Assert.isTrue(renderer(stroked).decorationQuadCount > 0);
		var format = stroked.defaultTextFormat;
		TextStrokeFormatExtension.setTextStroke(format, null, null);
		stroked.defaultTextFormat = format;
		stroked.setTextFormat(format);
		stroked._update();
		Assert.equals(0, outlineCommands(stroked));
		Assert.equals(0, renderer(stroked).decorationQuadCount);
		stroked.dispose();
	}

	public function testARasterStrokeIsOneQuadPerGlyph():Void {
		for (thickness in [1, 3, 4]) {
			var stroked = field(thickness);
			var drawn = renderer(stroked);
			Assert.equals(EmbeddedFontRenderMode.RUNTIME_ALPHA, drawn.getActiveEmbeddedFontRenderMode());
			Assert.equals(TEXT.length, drawn._textMeshLayer.contentQuadCount);
			// as many outline quads as glyphs, whatever the thickness, and no display object per copy
			Assert.equals(drawn._textMeshLayer.contentQuadCount, drawn.decorationQuadCount, 'thickness $thickness');
			Assert.equals(0, drawn._underTextExtensionLayer.numChildren);
			stroked.dispose();
		}
	}

	public function testAnOutlineTileIsTheGlyphGrownRound():Void {
		// one opaque pixel, grown by 2: solid 2 px out along the axes and diagonally (2.24 px away, 1 px over: 0.76),
		// faint at the 45 degree corner 2 px out on each axis (2.83 px away: 0.17), where a square ring of copies drew
		// in full
		var pixel = new BitmapData(1, 1, true, 0xFFFFFFFF);
		var glyph = new gx.text.TextGlyphRasterizer.RasterizedGlyph(pixel, 4.0, 10.0, 1.0, 0.0, 0.0, 1.0, 1.0);
		var outline = TextGlyphRasterizer.stroke(glyph, 2);
		var tile = outline.bitmapData;
		var pad = 2;
		Assert.equals(1 + pad * 2, tile.width);
		Assert.equals(1 + pad * 2, tile.height);
		// the tile moves out by its padding, so it lines up with the glyph's own
		Assert.equals(4.0 - pad, outline.offsetX);
		Assert.equals(10.0 + pad, outline.offsetY);
		inline function alpha(bitmap:BitmapData, dx:Int, dy:Int):Int return (bitmap.getPixel32(pad + dx, pad + dy) >>> 24) & 0xFF;
		for (point in [[0, 0], [1, 0], [1, 1], [0, -1], [2, 0], [0, -2], [-2, 0]]) {
			Assert.equals(255, alpha(tile, point[0], point[1]), 'at $point');
		}
		Assert.isTrue(Math.abs(alpha(tile, 2, 1) - 195) <= 1, 'one over ${alpha(tile, 2, 1)}');
		Assert.isTrue(Math.abs(alpha(tile, 2, 2) - 44) <= 1, 'corner ${alpha(tile, 2, 2)}');
		Assert.isTrue(Math.abs(alpha(tile, -2, -2) - 44) <= 1, 'corner ${alpha(tile, -2, -2)}');
		// white, so the stroke's color comes from its quad
		Assert.equals(0xFFFFFF, tile.getPixel32(pad, pad) & 0xFFFFFF);
		tile.dispose();

		// a pixel a quarter covered has its edge further off: the outline stops sooner
		var faint = new BitmapData(1, 1, true, 0x40FFFFFF);
		var faintTile = TextGlyphRasterizer.stroke(new gx.text.TextGlyphRasterizer.RasterizedGlyph(faint, 0.0, 0.0, 1.0), 2).bitmapData;
		Assert.equals(255, alpha(faintTile, 1, 0));
		Assert.isTrue(Math.abs(alpha(faintTile, 2, 0) - 64) <= 1, 'faint edge ${alpha(faintTile, 2, 0)}');
		Assert.equals(0, alpha(faintTile, 2, 2));
		pixel.dispose();
		faint.dispose();
		faintTile.dispose();
	}

	public function testMsdfTextIsOutlinedFromItsDistanceField():Void {
		var plain = field(0);
		var font:Font = plain._textLayout.lineBoxes[0].runs[0].format.__font;
		plain.dispose();
		var atlas = new BitmapData(64, 64, true, 0xFFFFFFFF);
		var glyphs:Array<Dynamic> = [];
		for (i in 0...TEXT.length) {
			var code = TEXT.charCodeAt(i);
			glyphs.push({
				index: code,
				unicode: code,
				advance: 0.5,
				planeBounds: {left: 0.0, bottom: -0.1, right: 0.5, top: 0.75},
				atlasBounds: {left: i * 10.0, bottom: 0.0, right: i * 10.0 + 10.0, top: 16.0}
			});
		}
		// 8 px of distance range on a 32 px em: at 20 px it reaches (0.5 - softness) * 8 * 20 / 32 = 1.875 px out
		var parsed:Dynamic = {atlas: {type: "msdf", distanceRange: 8, size: 32, width: 64, height: 64}, glyphs: glyphs};
		var data = new EmbeddedMsdfFontData("stroke-test.ttf", "stroke-test.msdf.json", "stroke-test.msdf.png", parsed, atlas);
		var savedData = font._embeddedMsdfData, savedAttempted = font._embeddedMsdfLookupAttempted;
		font._embeddedMsdfData = data;
		font._embeddedMsdfLookupAttempted = true;
		try {
			var stroked = field(1, EmbeddedFontRenderMode.ATLAS_MSDF);
			var drawn = renderer(stroked);
			Assert.equals(EmbeddedFontRenderMode.ATLAS_MSDF, drawn.getActiveEmbeddedFontRenderMode());
			Assert.equals(0, glyphCommands(stroked));
			Assert.equals(TEXT.length, drawn.decorationQuadCount);
			// drawn from the atlas, through the field's MSDF material with its threshold lowered by 1 px in distance
			// units: 1 * 32 / (20 * 8) = 0.2
			var batch = drawn._underTextDecorationMesh.primaryContentBatch;
			Assert.isTrue(batch.material.isSdfMaterial());
			var material:SDFMaterial = cast batch.material;
			Assert.isTrue(material.multiChannel);
			Assert.equals(SDFMaterial.MODE_BASIC, material.mode);
			Assert.floatEquals(0.3, material.threshold, 0.0005);
			Assert.isTrue(batch.texture != null && batch.texture.data == drawn._getTextureForTile(data.tileset, 0).data);
			// the stroke's color is the quads'
			Assert.floatEquals(0x11 / 255, batch.vertexData.rawData[4], 0.002);
			Assert.floatEquals(0x33 / 255, batch.vertexData.rawData[6], 0.002);
			stroked.dispose();

			// wider than the atlas reaches at this size: the layout renders from rasters, outlined by outline tiles
			var wide = field(3, EmbeddedFontRenderMode.ATLAS_MSDF);
			var wideDrawn = renderer(wide);
			Assert.equals(EmbeddedFontRenderMode.RUNTIME_ALPHA, wideDrawn.getActiveEmbeddedFontRenderMode());
			Assert.equals(TEXT.length, wideDrawn.decorationQuadCount);
			Assert.isFalse(wideDrawn._underTextDecorationMesh.primaryContentBatch.material.isSdfMaterial());
			wide.dispose();
		} catch (error:Dynamic) {
			font._embeddedMsdfData = savedData;
			font._embeddedMsdfLookupAttempted = savedAttempted;
			atlas.dispose();
			throw error;
		}
		font._embeddedMsdfData = savedData;
		font._embeddedMsdfLookupAttempted = savedAttempted;
		atlas.dispose();
	}
}
