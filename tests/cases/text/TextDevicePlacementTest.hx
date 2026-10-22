package cases.text;

import gx.math.Matrix;
import gx.text.GridFitType;
import gx.text.RichTextField;
import gx.text.RichTextFormat;
import gx.text.TextField;
import gx.text.TextFieldType;
import gx.text.TextFormat;
import gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer;
import gx.textures.TextureSmoothing;
import gx.utils.Align;
import utest.Assert;
import utest.Test;

/**
	Vector glyphs are drawn where they land on the device: on whole device pixels and sampled 1:1 while
	the field maps to the device by translation alone, wherever it sits on the stage; smoothly when it
	is scaled or projected. This is the native path, so in the browser it runs with
	-D graphaxe_native_text_placement (test-text-placement.hxml).
**/
@:access(gx.text.TextField)
@:access(gx.text.RichTextField)
@:access(gx.text._internal.renderer.TilemapTextRenderer)
@:access(gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer)
@:access(gx.text._internal.GraphaxeTextMeshRenderer)
class TextDevicePlacementTest extends Test {
	static function field():RichTextField {
		var f = new RichTextField();
		f.type = TextFieldType.DYNAMIC;
		f.multiline = false;
		f.wordWrap = false;
		f.width = 400;
		f.height = 40;
		f.defaultTextFormat = new RichTextFormat("_sans", 15, 0xFFFFFF);
		f.text = "I fixed MathUtil.add, folder passed";
		f._update();
		return f;
	}

	static function translation(x:Float, y:Float):Matrix {
		var m = new Matrix();
		m.translate(x, y);
		return m;
	}

	/** Each glyph quad's top-left corner, in the field's coordinates. */
	static function glyphCorners(f:RichTextField):Array<{x:Float, y:Float}> {
		var renderer = f._tilemapTextRenderer._renderer, mesh = renderer._textMeshLayer;
		var offsetX = f._tilemapTextRenderer.x + renderer.view.x + mesh.x, offsetY = f._tilemapTextRenderer.y + renderer.view.y + mesh.y;
		var data = mesh.primaryContentBatch.vertexData.rawData;
		return [
			for (quad in 0...mesh.contentQuadCount) {
				var x = Math.POSITIVE_INFINITY, y = Math.POSITIVE_INFINITY;
				for (v in 0...4) {
					x = Math.min(x, data[(quad * 4 + v) * 8]);
					y = Math.min(y, data[(quad * 4 + v) * 8 + 1]);
				}
				{x: x + offsetX, y: y + offsetY};
			}
		];
	}

	static function offWholePixel(v:Float):Float
		return Math.abs(v - Math.round(v));

	public function testVectorGlyphsSampleNearestUnlessSmoothingIsSet():Void {
		var f = new TextField(200, 40, "folder passed", new TextFormat("_sans", 14, 0xFFFFFF, Align.LEFT, Align.TOP));
		Assert.equals(TextureSmoothing.NONE, f.__vectorTextureSmoothing());
		f.textureSmoothing = TextureSmoothing.BILINEAR;
		Assert.equals(TextureSmoothing.BILINEAR, f.__vectorTextureSmoothing());
		f.dispose();
	}

	public function testGlyphsLandOnWholeDevicePixelsAtAFractionalStagePosition():Void {
		var f = field();
		var x = 10.37, y = 5.61;
		f.__onRenderTransform(translation(x, y));
		var corners = glyphCorners(f);
		Assert.isTrue(corners.length > 20, 'drew ${corners.length} glyphs');
		var worst = 0.0;
		for (c in corners)
			worst = Math.max(worst, Math.max(offWholePixel(x + c.x), offWholePixel(y + c.y)));
		Assert.isTrue(worst < 0.001, 'a glyph corner is ${worst} px off the device grid');
		Assert.equals(TextureSmoothing.NONE, f._tilemapTextRenderer._renderer._resolveGlyphTextureSmoothing());
		f.dispose();
	}

	public function testPlainTextFieldGlyphsLandOnWholeDevicePixels():Void {
		var f = new TextField(400, 40, "Fix MathUtil.add so the test passes", new TextFormat("_sans", 14, 0xFFFFFF, Align.LEFT, Align.TOP));
		f.setRequiresRecomposition();
		Assert.isTrue(f._usingSharedTextRenderer && f._richProxy == null, "a plain label draws through the shared renderer");
		var x = 12.6, y = 140.33;
		f.__onRenderTransform(translation(x, y));
		var tilemap = f._sharedTextRenderer, renderer = tilemap._renderer, mesh = renderer._textMeshLayer;
		var data = mesh.primaryContentBatch.vertexData.rawData, worst = 0.0;
		Assert.isTrue(mesh.contentQuadCount > 20, 'drew ${mesh.contentQuadCount} glyphs');
		for (quad in 0...mesh.contentQuadCount) {
			var left = Math.POSITIVE_INFINITY, top = Math.POSITIVE_INFINITY;
			for (v in 0...4) {
				left = Math.min(left, data[(quad * 4 + v) * 8]);
				top = Math.min(top, data[(quad * 4 + v) * 8 + 1]);
			}
			worst = Math.max(worst, Math.max(offWholePixel(x + tilemap.x + renderer.view.x + mesh.x + left), offWholePixel(y + tilemap.y + renderer.view.y + mesh.y + top)));
		}
		Assert.isTrue(worst < 0.001, 'a glyph corner is ${worst} px off the device grid');
		f.dispose();
	}

	public function testGlyphsFollowAMoveToAnotherFraction():Void {
		var f = field();
		f.__onRenderTransform(translation(3.0, 4.0));
		f.__onRenderTransform(translation(3.25, 4.75));
		var worst = 0.0;
		for (c in glyphCorners(f))
			worst = Math.max(worst, Math.max(offWholePixel(3.25 + c.x), offWholePixel(4.75 + c.y)));
		Assert.isTrue(worst < 0.001, 'after the move a glyph corner is ${worst} px off the device grid');
		f.dispose();
	}

	public function testPlacementChangesOnlyWithTheFraction():Void {
		var f = field();
		var renderer = f._tilemapTextRenderer;
		renderer.setDevicePlacement(translation(10.5, 3.0));
		Assert.isFalse(renderer.setDevicePlacement(translation(10.5, 3.0)), "the same position is not a change");
		Assert.isFalse(renderer.setDevicePlacement(translation(42.5, 7.0)), "a whole-pixel move keeps the placement");
		Assert.isTrue(renderer.setDevicePlacement(translation(42.75, 7.0)), "a new fraction is a change");
		f.dispose();
	}

	public function testScaledOrProjectedFieldSamplesSmoothly():Void {
		var f = field();
		var scaled = new Matrix();
		scaled.scale(1.5, 1.5);
		f.__onRenderTransform(scaled);
		Assert.equals(TextureSmoothing.BILINEAR, f._tilemapTextRenderer._renderer._resolveGlyphTextureSmoothing());
		f.__onRenderTransform(null);
		Assert.equals(TextureSmoothing.BILINEAR, f._tilemapTextRenderer._renderer._resolveGlyphTextureSmoothing());
		f.__onRenderTransform(translation(2.0, 2.0));
		Assert.equals(TextureSmoothing.NONE, f._tilemapTextRenderer._renderer._resolveGlyphTextureSmoothing());
		f.dispose();
	}

	public function testSubpixelPhasesPlaceGlyphsWithinAnEighthOfAPixel():Void {
		// a glyph is drawn at a whole device pixel from a raster shifted by its phase; together they
		// must stand for its laid-out position to within half a phase step
		var f = field();
		f.gridFitType = GridFitType.SUBPIXEL;
		var renderer = f._tilemapTextRenderer._renderer;
		var phases = GraphaxeTextRenderer.NATIVE_SUBPIXEL_PHASES, worst = 0.0, offGrid = 0.0, seen = new Map<Int, Bool>();
		for (origin in [0.0, 0.3, 10.37, 99.875]) {
			renderer.setDevicePlacement(true, origin, 0.0);
			for (i in 0...300) {
				var x = i * 7.0156 + i * i * 0.001;
				var whole = renderer._resolveHtml5GlyphBaselineX(x);
				var step = renderer._nativeGlyphDeviceStep(x);
				var phase = step - Math.floor(step / phases) * phases;
				seen.set(phase, true);
				offGrid = Math.max(offGrid, offWholePixel(origin + whole));
				worst = Math.max(worst, Math.abs((origin + whole + phase / phases) - (origin + x)));
			}
		}
		Assert.isTrue(offGrid < 0.001, 'a glyph origin is ${offGrid} px off the device grid');
		Assert.isTrue(worst <= 0.5 / phases + 0.000001, 'a glyph stands ${worst} px from its laid-out position');
		Assert.equals(phases, [for (k in seen.keys()) k].length);
		f.dispose();
	}

	public function testGridFitTypeDefaultsToPixelAsInFlash():Void {
		var plain = new TextField(100, 20, "a");
		var rich = field();
		Assert.equals(GridFitType.PIXEL, plain.gridFitType);
		Assert.equals(GridFitType.PIXEL, rich.gridFitType);
		Assert.equals(GridFitType.PIXEL, rich._tilemapTextRenderer._renderer._gridFitType);
		Assert.raises(() -> plain.gridFitType = "advanced");
		plain.dispose();
		rich.dispose();
	}

	public function testPixelGridFitStartsEachGlyphOnTheNearestWholePixel():Void {
		var f = field();
		var renderer = f._tilemapTextRenderer._renderer;
		var worst = 0.0, offGrid = 0.0;
		for (origin in [0.0, 0.3, 10.37, 99.875]) {
			renderer.setDevicePlacement(true, origin, 0.0);
			for (i in 0...300) {
				var x = i * 7.0156 + i * i * 0.001;
				var whole = renderer._resolveHtml5GlyphBaselineX(x);
				Assert.equals(1, renderer._nativeGlyphPhases());
				offGrid = Math.max(offGrid, offWholePixel(origin + whole));
				worst = Math.max(worst, Math.abs((origin + whole) - (origin + x)));
			}
		}
		Assert.isTrue(offGrid < 0.001, 'a glyph origin is ${offGrid} px off the device grid');
		Assert.isTrue(worst <= 0.5 + 0.000001, 'a glyph moved ${worst} px from its laid-out position');
		f.dispose();
	}

	public function testNoneGridFitKeepsLaidOutPositionsAndSamplesSmoothly():Void {
		var f = field();
		f.__onRenderTransform(translation(0.0, 0.0));
		var renderer = f._tilemapTextRenderer._renderer;
		renderer.setDevicePlacement(false, 0.0, 0.0);
		f._textVisualDirty = true;
		f._update();
		var free = glyphCorners(f);
		f.gridFitType = GridFitType.NONE;
		f.__onRenderTransform(translation(10.37, 5.61));
		f._textVisualDirty = true;
		f._update();
		var none = glyphCorners(f);
		Assert.equals(TextureSmoothing.BILINEAR, renderer._resolveGlyphTextureSmoothing());
		var moved = 0.0;
		for (i in 0...free.length)
			moved = Math.max(moved, Math.max(Math.abs(none[i].x - free[i].x), Math.abs(none[i].y - free[i].y)));
		Assert.isTrue(moved < 0.001, 'NONE moved a glyph ${moved} px');
		f.dispose();
	}

	public function testChangingGridFitTypeRedrawsTheGlyphs():Void {
		// (Where phase rasters land is the native rasterizer's part: Lime keeps the image origin on the
		// whole pixel and shifts the ink, while the browser rasterizer used here folds the phase into
		// its draw offset, so quad corners can't show it here; the placement math is tested above.)
		var f = field();
		f.__onRenderTransform(translation(10.37, 5.61));
		f._update();
		var renderer = f._tilemapTextRenderer._renderer, revision = renderer._geometryRevision;
		f.gridFitType = GridFitType.SUBPIXEL;
		Assert.equals(revision + 1, renderer._geometryRevision);
		Assert.isTrue(f._textVisualDirty, "the field redraws its glyphs");
		f._update();
		f.gridFitType = GridFitType.SUBPIXEL;
		Assert.equals(revision + 1, renderer._geometryRevision);
		Assert.isFalse(f._textVisualDirty, "setting the same value again redraws nothing");
		f.dispose();
	}

	public function testPlainTextFieldPassesGridFitTypeToItsRenderers():Void {
		var label = new TextField(200, 20, "label", new TextFormat("_sans", 14, 0xFFFFFF, Align.LEFT, Align.TOP));
		label.setRequiresRecomposition();
		label.gridFitType = GridFitType.SUBPIXEL;
		Assert.equals(GridFitType.SUBPIXEL, label._sharedTextRenderer._renderer._gridFitType);
		var input = new TextField(200, 20, "input", new TextFormat("_sans", 14, 0xFFFFFF, Align.LEFT, Align.TOP));
		input.type = TextFieldType.INPUT;
		input.setRequiresRecomposition();
		input.gridFitType = GridFitType.NONE;
		Assert.isTrue(input._richProxy != null, "an input field draws through its rich proxy");
		Assert.equals(GridFitType.NONE, input._richProxy.gridFitType);
		label.dispose();
		input.dispose();
	}
}
