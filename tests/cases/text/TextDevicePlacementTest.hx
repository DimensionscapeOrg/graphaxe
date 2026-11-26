package cases.text;

import gx.math.Matrix;
import gx.text.GlyphCacheManager;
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
	Vector glyphs are rasterized at the size they come out on the screen, and drawn on whole pixels of it and
	sampled 1:1, wherever the field is and at whatever scale; smoothly where it is turned, projected, or growing.
**/
@:access(gx.text.TextField)
@:access(gx.text.RichTextField)
@:access(gx.text._internal.renderer.TilemapTextRenderer)
@:access(gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer)
@:access(gx.text._internal.GraphaxeTextMeshRenderer)
@:access(gx.display.MeshBatch)
class TextDevicePlacementTest extends Test {
	public function setup():Void
		GraphaxeTextRenderer._usualScale = 1.0;

	public function teardown():Void
		GraphaxeTextRenderer._usualScale = 1.0;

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

	static function placed(scaleX:Float, scaleY:Float, x:Float, y:Float):Matrix
		return new Matrix(scaleX, 0, 0, scaleY, x, y);

	static function label(text = "Fix MathUtil.add so the test passes", size = 16):TextField {
		var f = new TextField(400, 40, text, new TextFormat("_sans", size, 0xFFFFFF, Align.LEFT, Align.TOP));
		f.setRequiresRecomposition();
		return f;
	}

	static inline function rendererOf(f:TextField):GraphaxeTextRenderer
		return f._sharedTextRenderer._renderer;

	/** Each of a label's glyph quads, in pixels of the screen. */
	static function quads(f:TextField, world:Matrix):Array<{x:Float, y:Float, width:Float, height:Float}> {
		var renderer = rendererOf(f), mesh = renderer._textMeshLayer;
		var offsetX = f._sharedTextRenderer.x + renderer.view.x, offsetY = f._sharedTextRenderer.y + renderer.view.y;
		var data = mesh.primaryContentBatch.vertexData.rawData;
		return [
			for (quad in 0...mesh.contentQuadCount) {
				var xs = [for (v in 0...4) (data[(quad * 4 + v) * 8] + offsetX) * world.a + world.tx];
				var ys = [for (v in 0...4) (data[(quad * 4 + v) * 8 + 1] + offsetY) * world.d + world.ty];
				var left = Math.min(xs[0], xs[2]), top = Math.min(ys[0], ys[2]);
				{x: left, y: top, width: Math.max(xs[0], xs[2]) - left, height: Math.max(ys[0], ys[2]) - top};
			}
		];
	}

	/** That a label drawn so has each pixel of its glyphs on one of the screen's. */
	static function isExact(f:TextField, world:Matrix, what:String, ?pos:haxe.PosInfos):Void {
		f.__onRenderTransform(world);
		var off = 0.0, stretched = 0.0, all = quads(f, world), textures = tiles(f);
		Assert.isTrue(all.length > 20, '$what: ${all.length} glyphs', pos);
		for (i in 0...all.length) {
			var q = all[i], t = textures[i];
			off = Math.max(off, Math.max(offWholePixel(q.x), offWholePixel(q.y)));
			stretched = Math.max(stretched, Math.max(Math.abs(q.width - t.width), Math.abs(q.height - t.height)));
		}
		Assert.isTrue(off < 0.01, '$what: a glyph is $off px off the grid', pos);
		Assert.isTrue(stretched < 0.06, '$what: a glyph is $stretched px larger than its raster', pos);
		Assert.equals(TextureSmoothing.NONE, smoothingOf(f), what, pos);
	}

	/** The texture of each of a label's glyphs. */
	static function tiles(f:TextField):Array<gx.textures.Texture>
		return Reflect.field(rendererOf(f)._textMeshLayer._contentLayer, "quadTextures");

	/** How a label's glyphs are sampled, as they're drawn. */
	static function smoothingOf(f:TextField):TextureSmoothing {
		var batch = rendererOf(f)._textMeshLayer.primaryContentBatch;
		return batch.activePacketCount > 0 ? batch.packetMeshes[0].textureSmoothing : batch.textureSmoothing;
	}

	public function testGlyphsAreRasterizedAtTheSizeTheyComeOut():Void {
		for (scale in [0.8, 1.0, 1.1, 1.25, 1.333333, 2.0, 3.7]) {
			GraphaxeTextRenderer._usualScale = 1.0;
			var f = label();
			isExact(f, placed(scale, scale, 10.37, 5.61), 'at $scale');
			Assert.floatEquals(scale, rendererOf(f)._rasterScale);
			f.dispose();
		}
	}

	public function testMirroredTextIsExactToo():Void {
		// what a filter is given is drawn bottom up
		var f = label();
		isExact(f, placed(1.25, -1.25, 10.37, 80.61), "upside down");
		isExact(f, placed(-1.25, 1.25, 300.2, 5.5), "back to front");
		f.dispose();
	}

	public function testMovingTextMovesByWholePixelsAndIsNotDrawnAgain():Void {
		var f = label(), renderer = rendererOf(f);
		isExact(f, placed(1.25, 1.25, 10.0, 5.0), "still");
		var revision = renderer._geometryRevision;
		for (i in 0...40) isExact(f, placed(1.25, 1.25, 10.0 + i * 0.37, 5.0 - i * 0.61), 'moved $i');
		Assert.equals(revision, renderer._geometryRevision, "its glyphs are left as they are");
		var first = quads(f, placed(1.25, 1.25, 0, 0)), then = quads(f, placed(1.25, 1.25, 0, 0));
		Assert.equals(first.length, then.length);
		// never half a pixel from where it's asked for
		Assert.isTrue(Math.abs(renderer.view.x * 1.25) <= 0.5 && Math.abs(renderer.view.y * 1.25) <= 0.5);
		f.dispose();
	}

	public function testTextThatGrowsKeepsItsGlyphsUntilItStops():Void {
		var f = label(), renderer = rendererOf(f);
		isExact(f, placed(1, 1, 0, 0), "to begin with");
		var revision = renderer._geometryRevision;
		for (i in 1...20) {
			f.__onRenderTransform(placed(1 + i * 0.02, 1 + i * 0.02, 0, 0));
			Assert.equals(1.0, renderer._rasterScale);
			Assert.equals(TextureSmoothing.BILINEAR, smoothingOf(f), "it's stretched, so sampled smoothly");
		}
		Assert.equals(revision, renderer._geometryRevision);
		for (_ in 0...4) f.__onRenderTransform(placed(1.38, 1.38, 0, 0));
		isExact(f, placed(1.38, 1.38, 0, 0), "once it has stopped");
		f.dispose();
	}

	public function testTextThatGrowsToTwiceItsSizeIsRasterizedAgainOnTheWay():Void {
		var f = label(), renderer = rendererOf(f), scales = new Map<Int, Bool>();
		isExact(f, placed(1, 1, 0, 0), "to begin with");
		for (i in 1...81) {
			f.__onRenderTransform(placed(1 + i * 0.1, 1 + i * 0.1, 0, 0));
			Assert.isTrue((1 + i * 0.1) / renderer._rasterScale < 2.0);
			scales.set(Math.round(renderer._rasterScale * 10), true);
		}
		Assert.equals(4, [for (s in scales.keys()) s].length, "at 1, 2, 4 and 8 times");
		f.dispose();
	}

	public function testTextThatPopsUpFromNothingIsNotRasterizedTiny():Void {
		var f = label(), renderer = rendererOf(f);
		for (i in 1...21) {
			f.__onRenderTransform(placed(i * 0.05, i * 0.05, 0, 0));
			Assert.equals(1.0, renderer._rasterScale);
		}
		isExact(f, placed(1, 1, 0, 0), "up");
		f.dispose();
	}

	public function testTurnedTextIsRasterizedAtItsSizeAndSampledSmoothly():Void {
		var f = label(), turned = new Matrix();
		turned.rotate(0.3);
		turned.scale(1.5, 1.5);
		f.__onRenderTransform(turned);
		Assert.floatEquals(1.5, rendererOf(f)._rasterScale);
		Assert.equals(TextureSmoothing.BILINEAR, smoothingOf(f));
		var revision = rendererOf(f)._geometryRevision;
		for (i in 0...10) {
			turned.rotate(0.1);
			f.__onRenderTransform(turned);
		}
		Assert.equals(revision, rendererOf(f)._geometryRevision, "turning on, it's not drawn again");
		isExact(f, placed(1.5, 1.5, 3, 4), "upright again");
		f.__onRenderTransform(turned);
		Assert.equals(TextureSmoothing.BILINEAR, smoothingOf(f));
		f.dispose();
	}

	public function testHugeTextIsNotRasterizedAtItsWholeSize():Void {
		var f = label("Huge text that is drawn twenty times", 40);
		f.__onRenderTransform(placed(20, 20, 0, 0));
		var textures = tiles(f);
		for (t in textures) Assert.isTrue(t.height < 400, 'a glyph is ${t.height} px tall');
		Assert.equals(TextureSmoothing.BILINEAR, smoothingOf(f));
		f.dispose();
	}

	/** An auto-sized, centred field is laid out in a box far wider than it comes out. */
	public function testAnAutoSizedFieldIsDrawnAgainWhole():Void {
		for (align in [Align.LEFT, Align.CENTER, Align.RIGHT]) {
			var f = new TextField(10, 10, "Centred words", new TextFormat("_sans", 16, 0xFFFFFF, align, Align.CENTER));
			f.autoSize = gx.text.TextFieldAutoSize.CENTER;
			var count = rendererOf(f)._textMeshLayer.contentQuadCount;
			Assert.equals(12, count);
			f.__onRenderTransform(placed(1.25, 1.25, 0.5, 0.5));
			Assert.equals(count, rendererOf(f)._textMeshLayer.contentQuadCount, '$align');
			f.dispose();
		}
	}

	/** New text is laid out before it's anywhere: it's rasterized as what was last drawn was, which is likely to be right. */
	public function testNewTextIsRasterizedAsTheLastDrawnWas():Void {
		var f = label();
		f.__onRenderTransform(placed(1.25, 1.25, 0, 0));
		var next = label(), renderer = rendererOf(next), revision = renderer._geometryRevision;
		isExact(next, placed(1.25, 1.25, 0, 0), "the next");
		Assert.equals(revision, renderer._geometryRevision, "it's not drawn again");
		f.dispose();
		next.dispose();
	}

	public function testUnderlinesAreOnWholePixels():Void {
		var f = new RichTextField();
		f.width = 400;
		f.height = 60;
		f.defaultTextFormat = new RichTextFormat("_sans", 15, 0xFFFFFF, null, null, true);
		f.text = "Underlined";
		f._update();
		var world = placed(1.3, 1.3, 10.37, 5.61), renderer = f._tilemapTextRenderer._renderer;
		f.__onRenderTransform(world);
		var line = renderer._underlineQuads[0];
		var top = (line.y + renderer.view.y + f._tilemapTextRenderer.y) * world.d + world.ty;
		Assert.isTrue(offWholePixel(top) < 0.01, 'it is at $top');
		Assert.isTrue(offWholePixel(line.height * world.d) < 0.01 && line.height * world.d > 0.99, 'it is ${line.height * world.d} thick');
		f.dispose();
	}

	/** The same letter, the same size on the screen, however it got to be: the same pixels. */
	public function testScaledTextLooksAsTextOfThatSizeDoes():Void {
		#if (js && html5)
		var pictures = [], seen = [];
		for (way in [[20.0, 1.0], [16.0, 1.25], [10.0, 2.0], [25.0, 0.8]]) {
			GraphaxeTextRenderer._usualScale = 1.0;
			var canvas = js.Browser.document.createCanvasElement();
			canvas.width = canvas.height = 64;
			var native = canvas.getContextWebGL();
			var previous = @:privateAccess lime.graphics.opengl.GL.context;
			@:privateAccess lime.graphics.opengl.GL.context = cast native;
			var context = new support.CountingContext(0), scene = new gx.display.Sprite();
			var word = new TextField(40, 40, "O", new TextFormat("_sans", way[0], 0xFFFFFF, Align.LEFT, Align.TOP));
			word.scaleX = word.scaleY = way[1];
			word.x = 8 - 2 * way[1];
			word.y = 12;
			scene.addChild(word);
			var picture = ink(support.PictureFixture.drawn(new gx.rendering.Painter(), context, scene, 64, 64)), tile = tiles(word)[0];
			pictures.push(picture);
			var rows = picture.split("\n");
			seen.push('${way[0]} at ${way[1]}: ${rows.length} by ${rows[0].split(" ").length}, rasterized at ${rendererOf(word)._rasterScale}, '
				+ 'a tile of ${tile == null ? 0 : tile.width} by ${tile == null ? 0 : tile.height}, drawn ${context.draws}, '
				+ 'error ${native == null ? -1 : native.getError()}, ${native == null || native.isContextLost() ? "no context" : "a context"}');
			word.dispose();
			context.dispose();
			@:privateAccess lime.graphics.opengl.GL.context = previous;
		}
		var all = seen.join("; ");
		Assert.isTrue(pictures[0].split("\n").length > 12, all);
		for (picture in pictures) Assert.isTrue(picture == pictures[0], all);
		#end
		Assert.pass();
	}

	/** A picture without the black round what is in it. */
	static function ink(picture:String):String {
		var rows = [for (row in picture.split("\n")) if (row != "") row.split(" ")];
		var isInk = (pixel:String) -> pixel != "000000";
		var left = rows[0].length, right = 0;
		for (row in rows) for (x in 0...row.length) if (isInk(row[x])) {
			if (x < left) left = x;
			if (x >= right) right = x + 1;
		}
		return [for (row in rows) if (Lambda.exists(row, isInk)) row.slice(left, right).join(" ")].join("\n");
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

	public function testPlacementIsDrawnAgainOnlyForAnotherScale():Void {
		var f = field();
		var renderer = f._tilemapTextRenderer;
		renderer.setDevicePlacement(translation(10.5, 3.0));
		Assert.isFalse(renderer.setDevicePlacement(translation(10.5, 3.0)), "the same position is not a change");
		Assert.isFalse(renderer.setDevicePlacement(translation(42.5, 7.0)), "a whole-pixel move keeps the placement");
		Assert.isFalse(renderer.setDevicePlacement(translation(42.75, 7.0)), "and any other moves the glyphs as they are");
		Assert.isTrue(renderer.setDevicePlacement(placed(2.5, 2.5, 42.75, 7.0)), "another scale is a change");
		f.dispose();
	}

	public function testProjectedFieldSamplesSmoothly():Void {
		var f = field();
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
		var phases = GlyphCacheManager.GLYPH_PHASES, worst = 0.0, offGrid = 0.0, seen = new Map<Int, Bool>();
		for (origin in [0.0, 0.3, 10.37, 99.875]) {
			renderer._drawnBefore = false;
			renderer.setDevicePlacement(translation(origin, 0.0));
			for (i in 0...300) {
				var x = i * 7.0156 + i * i * 0.001;
				var whole = renderer._resolveGlyphBaselineX(x);
				var step = renderer._glyphDeviceStep(x);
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

	public function testNewFieldsHaveTheDefaultGridFit():Void {
		GridFitType.defaultGridFitType = GridFitType.SUBPIXEL;
		var plain = label(), rich = field(), input = new gx.ui.TextInput("word", false);
		Assert.equals(GridFitType.SUBPIXEL, plain.gridFitType);
		Assert.equals(GridFitType.SUBPIXEL, rendererOf(plain)._gridFitType);
		Assert.equals(GridFitType.SUBPIXEL, rich._tilemapTextRenderer._renderer._gridFitType);
		Assert.equals(GridFitType.SUBPIXEL, input.textDisplay.gridFitType);
		GridFitType.defaultGridFitType = "advanced";
		Assert.equals(GridFitType.PIXEL, GridFitType.defaultGridFitType);
		plain.dispose();
		rich.dispose();
		input.dispose();
	}

	public function testPixelGridFitStartsEachGlyphOnTheNearestWholePixel():Void {
		var f = field();
		var renderer = f._tilemapTextRenderer._renderer;
		var worst = 0.0, offGrid = 0.0;
		for (origin in [0.0, 0.3, 10.37, 99.875]) {
			renderer._drawnBefore = false;
			renderer.setDevicePlacement(translation(origin, 0.0));
			for (i in 0...300) {
				var x = i * 7.0156 + i * i * 0.001;
				var whole = renderer._resolveGlyphBaselineX(x);
				Assert.equals(1, renderer._glyphPhases());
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
		renderer.setDevicePlacement(null);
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
