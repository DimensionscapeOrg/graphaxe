package gx.text._internal.html5;

import StringTools;
import haxe.ds.StringMap;
import gx.text.RichTextFormat;

#if (js && html5)
import js.Browser;
import js.html.CanvasElement;
import js.html.CanvasRenderingContext2D;
#end

@:access(gx.text.RichTextFormat)
final class Html5TextTools {
	private static inline var LINE_METRIC_SAMPLE:String = "Mg";
	private static var _lineMetricsByFontKey:StringMap<{ ascent:Float, descent:Float, height:Float }> = new StringMap();
	#if (js && html5)
	private static var _canvas:CanvasElement;
	private static var _context:CanvasRenderingContext2D;
	private static var _appliedTextStyleKey:String;
	#end

	public static function getCssFont(format:RichTextFormat):String {
		var size:Int = format != null ? format.__resolvedSize : 12;
		var family:String = resolveCssFontFamily(format);
		var useItalic:Bool = format != null && format.__resolvedItalic;
		var useBold:Bool = format != null && format.__resolvedBold;
		return buildCssFont(family, size, useBold, useItalic);
	}

	public static function getCssFontForResolvedText(requestedFont:String, resolvedFontName:String, size:Int, useBold:Bool, useItalic:Bool):String {
		return buildCssFont(resolveCssFontFamilyForResolved(requestedFont, resolvedFontName), size, useBold, useItalic);
	}

	public static function getCssFontForResolvedFont(fontFamily:String, size:Float, fontStyle:String):String {
		var useBold:Bool = false;
		var useItalic:Bool = false;
		switch (fontStyle) {
			case gx.text.Font.FONT_STYLE_BOLD:
				useBold = true;
			case gx.text.Font.FONT_STYLE_ITALIC:
				useItalic = true;
			case gx.text.Font.FONT_STYLE_BOLD_ITALIC:
				useBold = true;
				useItalic = true;
			default:
		}
		return buildCssFont(resolveCssFontFamilyName(fontFamily), size, useBold, useItalic);
	}

	public static function buildCssFont(fontFamily:String, size:Float, useBold:Bool, useItalic:Bool):String {
		var parts:Array<String> = [];
		var familyEncodesStyle:Bool = _familyEncodesStyle(fontFamily);
		if (!familyEncodesStyle && useItalic) {
			parts.push("italic");
		}

		if (!familyEncodesStyle && useBold) {
			parts.push("bold");
		}

		parts.push(size + "px");
		parts.push(fontFamily);
		return parts.join(" ");
	}

	public static function resolveCssFontFamily(format:RichTextFormat):String {
		var requestedFont:String = format != null ? format.__resolvedFont : null;
		return resolveCssFontFamilyForResolved(requestedFont, format != null && format.__font != null ? format.__font.fontName : null);
	}

	public static function resolveCssFontFamilyForResolved(requestedFont:String, resolvedFontName:String):String {
		if (requestedFont != null) {
			var normalizedRequested:String = StringTools.trim(requestedFont).toLowerCase();
			if (normalizedRequested == "_sans" || normalizedRequested == "_serif" || normalizedRequested == "_typewriter") {
				return resolveCssFontFamilyName(requestedFont);
			}
		}

		return resolveCssFontFamilyName(resolvedFontName != null ? resolvedFontName : requestedFont);
	}

	public static function resolveCssFontFamilyName(value:String):String {
		var normalizedValue:String = value == null ? "" : StringTools.trim(value).toLowerCase();
		return switch (normalizedValue) {
			case "_sans": "sans-serif";
			case "_serif": "serif";
			case "_typewriter": "monospace";
			default:
				quoteCssFontFamily(value);
		}
	}

	public static function quoteCssFontFamily(value:String):String {
		var trimmed:String = value == null ? "" : StringTools.trim(value);
		if (trimmed.length == 0) {
			return "serif";
		}

		if (trimmed.indexOf(" ") == -1 && trimmed.indexOf(",") == -1 && trimmed.indexOf("'") == -1 && trimmed.indexOf("\"") == -1) {
			return trimmed;
		}

		return "'" + StringTools.replace(trimmed, "'", "\\'") + "'";
	}

	private static function _familyEncodesStyle(value:String):Bool {
		var normalized:String = value == null ? "" : StringTools.trim(value).toLowerCase();
		return normalized.indexOf(" bold") != -1
			|| normalized.indexOf(" italic") != -1
			|| normalized.indexOf(" oblique") != -1
			|| StringTools.endsWith(normalized, "bold")
			|| StringTools.endsWith(normalized, "italic")
			|| StringTools.endsWith(normalized, "oblique");
	}

	public static function getMeasurementStyleKey(format:RichTextFormat):String {
		var cssFont:String = getCssFont(format);
		var kerningKey:String = format != null && format.kerning == true ? "k1" : "k0";
		return cssFont + "|" + kerningKey;
	}

	public static function prepareTextMeasurement(format:RichTextFormat):String {
		#if !(js && html5)
		return "";
		#else
		return _prepareCssFontMeasurement(getCssFont(format), format != null && format.kerning == true);
		#end
	}

	public static function applyTextStyle(format:RichTextFormat):Void {
		#if (js && html5)
		prepareTextMeasurement(format);
		#end
	}

	public static function measurePreparedTextWidth(text:String):Float {
		#if (js && html5)
		if (text == null || text.length == 0) {
			return 0.0;
		}

		return getContext().measureText(text).width;
		#else
		return 0.0;
		#end
	}

	public static function measureTextWidth(text:String, format:RichTextFormat):Float {
		#if (js && html5)
		if (text == null || text.length == 0) {
			return 0.0;
		}

		prepareTextMeasurement(format);
		return measurePreparedTextWidth(text);
		#else
		return 0.0;
		#end
	}

	public static function toCanvasColor(color:Int, alpha:Float = 1.0):String {
		var red:Int = (color >> 16) & 0xFF;
		var green:Int = (color >> 8) & 0xFF;
		var blue:Int = color & 0xFF;
		return "rgba(" + red + "," + green + "," + blue + "," + alpha + ")";
	}

	public static function measureLineMetrics(format:RichTextFormat):{ ascent:Float, descent:Float, height:Float } {
		#if (js && html5)
		return measureLineMetricsForResolved(
			format != null ? format.__resolvedFont : null,
			format != null && format.__font != null ? format.__font.fontName : null,
			format != null ? format.__resolvedSize : 12,
			format != null && format.__resolvedBold,
			format != null && format.__resolvedItalic
		);
		#else
		return { ascent: 0.0, descent: 0.0, height: 0.0 };
		#end
	}

	public static function measureLineMetricsForResolved(requestedFont:String, resolvedFontName:String, size:Int, useBold:Bool,
			useItalic:Bool):{ ascent:Float, descent:Float, height:Float } {
		#if (js && html5)
		var cssFont:String = getCssFontForResolvedText(requestedFont, resolvedFontName, size, useBold, useItalic);
		var cacheKey:String = cssFont;
		var cached = _lineMetricsByFontKey.get(cacheKey);
		if (cached != null) {
			return cached;
		}

		_prepareCssFontMeasurement(cssFont, false);
		var metrics:Dynamic = getContext().measureText(LINE_METRIC_SAMPLE);
		var resolvedSize:Float = size;
		var ascent:Float = _readMetric(metrics, "fontBoundingBoxAscent",
			_readMetric(metrics, "actualBoundingBoxAscent", resolvedSize * 0.8));
		var descent:Float = _readMetric(metrics, "fontBoundingBoxDescent",
			_readMetric(metrics, "actualBoundingBoxDescent", resolvedSize * 0.2));
		if (ascent <= 0.0 && descent <= 0.0) {
			ascent = resolvedSize * 0.8;
			descent = resolvedSize * 0.2;
		}
		var resolved = {
			ascent: ascent,
			descent: descent,
			height: ascent + descent
		};
		_lineMetricsByFontKey.set(cacheKey, resolved);
		return resolved;
		#else
		return { ascent: 0.0, descent: 0.0, height: 0.0 };
		#end
	}

	#if (js && html5)
	public static function getContext():CanvasRenderingContext2D {
		if (_context == null) {
			_canvas = cast Browser.document.createElement("canvas");
			_canvas.width = 1;
			_canvas.height = 1;
			_context = cast _canvas.getContext("2d");
		}

		return _context;
	}

	private static function _prepareCssFontMeasurement(cssFont:String, kerning:Bool):String {
		var styleKey:String = cssFont + "|" + (kerning ? "k1" : "k0");
		if (_appliedTextStyleKey == styleKey) {
			return styleKey;
		}

		var context = getContext();
		context.font = cssFont;
		context.textAlign = "start";
		context.textBaseline = "alphabetic";
		Reflect.setField(context, "fontKerning", kerning ? "normal" : "none");
		_appliedTextStyleKey = styleKey;
		return styleKey;
	}

	private static function _readMetric(metrics:Dynamic, fieldName:String, fallback:Float):Float {
		var value:Dynamic = Reflect.field(metrics, fieldName);
		return value == null ? fallback : value;
	}
	#end
}
