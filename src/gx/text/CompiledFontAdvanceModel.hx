package gx.text;

import haxe.Json;
import haxe.ds.IntMap;
import lime.utils.Assets;
import gx.text.RichTextFormat;
import gx.text.engine.TextShapingSettings;

@:access(gx.text.RichTextFormat)
@:access(gx.text.Font)
@:dox(hide)
final class CompiledFontAdvanceModel {
	private static inline var TWIPS_PER_PIXEL:Float = 20.0;
	private static inline var FONT_EM_SCALE:Int = 1024;
	private static inline var GENERATED_METRICS_ASSET_ID:String = "assets/generated/compiled-font-metrics.json";
	private static var _compiledMetricsByFont:Map<String, CompiledFontMetrics>;
	private static var _generatedMetricsRegistry:Dynamic;
	private static var _generatedMetricsLoaded:Bool = false;

	public static function buildCompiledCharBoundaryPositions(format:RichTextFormat, chars:String, rawCharBoundaryPositions:Array<Float>, isNewline:Bool,
			?shapingSettings:TextShapingSettings):Array<Float> {
		if (chars == null || chars.length == 0 || rawCharBoundaryPositions == null || rawCharBoundaryPositions.length == 0) {
			return [0.0];
		}

		if (isNewline) {
			return rawCharBoundaryPositions.copy();
		}

		var compiledMetrics:CompiledFontMetrics = _getCompiledMetrics(format, shapingSettings);
		if (compiledMetrics == null || compiledMetrics.advances == null) {
			return rawCharBoundaryPositions.copy();
		}

		var font = @:privateAccess format.__font;
		var limeFont = font != null ? @:privateAccess font._font : null;
		var glyphIndices:Array<Int> = null;
		if (limeFont != null) {
			var glyphs = limeFont.getGlyphs(chars);
			if (glyphs != null && glyphs.length == chars.length) {
				glyphIndices = [for (glyph in glyphs) cast glyph];
			}
		}
		if (glyphIndices == null && compiledMetrics.hasGeneratedGlyphIndices(chars)) {
			glyphIndices = compiledMetrics.resolveGeneratedGlyphIndices(chars);
		}

		var boundaries:Array<Float> = [0.0];
		var currentX:Float = 0.0;
		var letterSpacing:Float = format != null && format.letterSpacing != null ? format.letterSpacing : 0.0;
		for (i in 0...chars.length) {
			var rawWidth:Float = rawCharBoundaryPositions[i + 1] - rawCharBoundaryPositions[i];
			var charCode:Int = chars.charCodeAt(i);
			if (charCode >= 0 && compiledMetrics.advances.exists(charCode)) {
				currentX += _scaleAdvanceToTwips(compiledMetrics.advances.get(charCode), format.__resolvedSize) / TWIPS_PER_PIXEL;
				if (glyphIndices != null && i + 1 < glyphIndices.length) {
					currentX += _scaleAdvanceToTwips(compiledMetrics.getKerning(glyphIndices[i], glyphIndices[i + 1]), format.__resolvedSize) / TWIPS_PER_PIXEL;
				}
			} else {
				currentX += rawWidth;
			}
			currentX += letterSpacing;
			boundaries.push(currentX);
		}

		return boundaries;
	}

	public static function resolveCompiledLineMetrics(format:RichTextFormat):Null<{ ascent:Float, descent:Float, height:Float }> {
		if (format == null) {
			return null;
		}

		var font = @:privateAccess format.__font;
		return resolveCompiledLineMetricsForResolved(format.__fontCacheKey, format.__resolvedFont, format.font, font, format.__resolvedSize);
	}

	public static function resolveCompiledLineMetricsForResolved(fontCacheKey:String, resolvedFont:String, requestedFont:String, font:Font,
			size:Int):Null<{ ascent:Float, descent:Float, height:Float }> {
		_ensureGeneratedMetricsLoaded();
		if (_generatedMetricsRegistry == null) {
			return null;
		}

		var fontEntry:Dynamic = _resolveGeneratedFontEntryForResolved(fontCacheKey, resolvedFont, requestedFont, font);
		if (fontEntry == null) {
			return null;
		}

		var lineMetrics:Dynamic = Reflect.field(fontEntry, "lineMetrics");
		if (lineMetrics == null) {
			return null;
		}

		var unitsPerEM:Null<Int> = Std.parseInt(Std.string(Reflect.field(lineMetrics, "unitsPerEM")));
		var ascender:Null<Int> = Std.parseInt(Std.string(Reflect.field(lineMetrics, "ascender")));
		var descender:Null<Int> = Std.parseInt(Std.string(Reflect.field(lineMetrics, "descender")));
		if (unitsPerEM == null || ascender == null || descender == null || unitsPerEM <= 0) {
			return null;
		}

		var ascent:Float = (ascender / unitsPerEM) * size;
		var descent:Float = (Math.abs(descender) / unitsPerEM) * size;
		if (Math.isNaN(ascent) || Math.isNaN(descent) || ascent <= 0.0 || descent < 0.0) {
			return null;
		}

		return {
			ascent: ascent,
			descent: descent,
			height: ascent + descent
		};
	}

	private static function _getCompiledMetrics(format:RichTextFormat, ?shapingSettings:TextShapingSettings):CompiledFontMetrics {
		if (format == null) {
			return null;
		}

		if (_compiledMetricsByFont == null) {
			_compiledMetricsByFont = [];
		}

		var resolvedShapingSettings:TextShapingSettings = TextShapingSettings.resolve(shapingSettings);
		var useHintedMetrics:Bool = false;
		var cacheKey:String = format.__fontCacheKey + "|" + (useHintedMetrics ? "hinted" : "unhinted");
		if (_compiledMetricsByFont.exists(cacheKey)) {
			return _compiledMetricsByFont.get(cacheKey);
		}

		var compiledMetrics:CompiledFontMetrics = new CompiledFontMetrics();
		var font = @:privateAccess format.__font;
		var limeFont = font != null ? @:privateAccess font._font : null;
		if (limeFont != null) {
			var nativeData = useHintedMetrics ? limeFont.decompose() : limeFont.decomposeUnhinted();
			if (nativeData != null) {
				if (nativeData.glyphs != null) {
					for (glyphData in nativeData.glyphs) {
						if (glyphData == null || glyphData.char_code < 0) {
							continue;
						}

						compiledMetrics.advances.set(glyphData.char_code, glyphData.advance);
					}
				}

				if (nativeData.kerning != null) {
					for (kerningData in nativeData.kerning) {
						if (kerningData == null || kerningData.x == 0) {
							continue;
						}

						compiledMetrics.setKerning(kerningData.left_glyph, kerningData.right_glyph, kerningData.x);
					}
				}
			} else {
				_populateGeneratedMetrics(compiledMetrics, format, useHintedMetrics);
			}
		} else {
			_populateGeneratedMetrics(compiledMetrics, format, useHintedMetrics);
		}

		_compiledMetricsByFont.set(cacheKey, compiledMetrics);
		return compiledMetrics;
	}

	private static function _populateGeneratedMetrics(target:CompiledFontMetrics, format:RichTextFormat, useHintedMetrics:Bool):Void {
		if (target == null || format == null) {
			return;
		}

		_ensureGeneratedMetricsLoaded();
		if (_generatedMetricsRegistry == null) {
			return;
		}

		var fontEntry:Dynamic = _resolveGeneratedFontEntry(format);
		if (fontEntry == null) {
			return;
		}

		var metricSet:Dynamic = Reflect.field(fontEntry, useHintedMetrics ? "hinted" : "unhinted");
		if (metricSet == null) {
			return;
		}

		var advances:Dynamic = Reflect.field(metricSet, "advances");
		if (advances != null) {
			for (charCodeKey in Reflect.fields(advances)) {
				var advanceValue:Dynamic = Reflect.field(advances, charCodeKey);
				var charCode:Null<Int> = Std.parseInt(charCodeKey);
				if (charCode != null && advanceValue != null) {
					target.advances.set(charCode, Std.int(advanceValue));
				}
			}
		}

		var kerningByLeftGlyph:Dynamic = Reflect.field(metricSet, "kerning");
		if (kerningByLeftGlyph != null) {
			for (leftKey in Reflect.fields(kerningByLeftGlyph)) {
				var leftGlyph:Null<Int> = Std.parseInt(leftKey);
				if (leftGlyph == null) {
					continue;
				}

				var rightMap:Dynamic = Reflect.field(kerningByLeftGlyph, leftKey);
				if (rightMap == null) {
					continue;
				}

				for (rightKey in Reflect.fields(rightMap)) {
					var rightGlyph:Null<Int> = Std.parseInt(rightKey);
					var kerningValue:Dynamic = Reflect.field(rightMap, rightKey);
					if (rightGlyph != null && kerningValue != null) {
						target.setKerning(leftGlyph, rightGlyph, Std.int(kerningValue));
					}
				}
			}
		}

		var glyphIndices:Dynamic = Reflect.field(metricSet, "glyphIndices");
		if (glyphIndices != null) {
			for (charCodeKey in Reflect.fields(glyphIndices)) {
				var glyphIndexValue:Dynamic = Reflect.field(glyphIndices, charCodeKey);
				var charCode:Null<Int> = Std.parseInt(charCodeKey);
				if (charCode != null && glyphIndexValue != null) {
					target.setGlyphIndex(charCode, Std.int(glyphIndexValue));
				}
			}
		}
	}

	private static function _addCandidateKey(keys:Array<String>, value:String):Void {
		if (value == null || value.length == 0) {
			return;
		}

		for (existing in keys) {
			if (existing == value) {
				return;
			}
		}

		keys.push(value);
	}

	private static function _resolveGeneratedFontEntry(format:RichTextFormat):Dynamic {
		if (_generatedMetricsRegistry == null || format == null) {
			return null;
		}

		var font = @:privateAccess format.__font;
		return _resolveGeneratedFontEntryForResolved(format.__fontCacheKey, format.__resolvedFont, format.font, font);
	}

	private static function _resolveGeneratedFontEntryForResolved(fontCacheKey:String, resolvedFont:String, requestedFont:String, font:Font):Dynamic {
		if (_generatedMetricsRegistry == null) {
			return null;
		}

		var candidateKeys:Array<String> = [];
		_addCandidateKey(candidateKeys, fontCacheKey);
		_addCandidateKey(candidateKeys, resolvedFont);
		if (font != null) {
			_addCandidateKey(candidateKeys, font.fontName);
		}
		_addCandidateKey(candidateKeys, requestedFont);

		for (candidateKey in candidateKeys) {
			var fontEntry:Dynamic = Reflect.field(_generatedMetricsRegistry, candidateKey);
			if (fontEntry != null) {
				return fontEntry;
			}
		}

		return null;
	}

	private static function _ensureGeneratedMetricsLoaded():Void {
		if (_generatedMetricsLoaded) {
			return;
		}

		_generatedMetricsLoaded = true;
		try {
			if (Assets.exists(GENERATED_METRICS_ASSET_ID)) {
				_generatedMetricsRegistry = Json.parse(Assets.getText(GENERATED_METRICS_ASSET_ID));
			}
		} catch (_:Dynamic) {}
	}

	private static inline function _scaleAdvanceToTwips(nativeAdvance:Int, fontSize:Int):Int {
		return Std.int(Math.floor(((nativeAdvance * fontSize) / FONT_EM_SCALE) + 1e-6));
	}
}

private final class CompiledFontMetrics {
	public var advances:IntMap<Int>;
	private var glyphIndicesByCharCode:IntMap<Int>;
	private var kerningByLeftGlyph:Map<Int, IntMap<Int>>;

	public function new() {
		advances = new IntMap();
		glyphIndicesByCharCode = new IntMap();
		kerningByLeftGlyph = [];
	}

	public function setGlyphIndex(charCode:Int, glyphIndex:Int):Void {
		glyphIndicesByCharCode.set(charCode, glyphIndex);
	}

	public function hasGeneratedGlyphIndices(chars:String):Bool {
		if (chars == null || chars.length == 0) {
			return false;
		}

		for (i in 0...chars.length) {
			var charCode:Int = chars.charCodeAt(i);
			if (charCode < 0 || !glyphIndicesByCharCode.exists(charCode)) {
				return false;
			}
		}

		return true;
	}

	public function resolveGeneratedGlyphIndices(chars:String):Array<Int> {
		if (!hasGeneratedGlyphIndices(chars)) {
			return null;
		}

		var glyphIndices:Array<Int> = [];
		for (i in 0...chars.length) {
			glyphIndices.push(glyphIndicesByCharCode.get(chars.charCodeAt(i)));
		}
		return glyphIndices;
	}

	public function setKerning(leftGlyph:Int, rightGlyph:Int, value:Int):Void {
		var rightMap:IntMap<Int> = kerningByLeftGlyph.get(leftGlyph);
		if (rightMap == null) {
			rightMap = new IntMap();
			kerningByLeftGlyph.set(leftGlyph, rightMap);
		}

		rightMap.set(rightGlyph, value);
	}

	public function getKerning(leftGlyph:Int, rightGlyph:Int):Int {
		var rightMap:IntMap<Int> = kerningByLeftGlyph.get(leftGlyph);
		if (rightMap == null || !rightMap.exists(rightGlyph)) {
			return 0;
		}

		return rightMap.get(rightGlyph);
	}
}
