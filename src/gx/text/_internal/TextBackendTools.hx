package gx.text._internal;

import gx.text.BitmapFont;
import gx.text.EmbeddedFontRenderMode;
import gx.text.Font;
import gx.text.RichTextFormat;
import gx.text.TextFormat;
import gx.utils.Align;

enum abstract ResolvedTextFaceKind(String) from String to String {
	public static inline final BITMAP:ResolvedTextFaceKind = "bitmap";
	public static inline final RUNTIME_ALPHA:ResolvedTextFaceKind = "runtimeAlpha";
	public static inline final ATLAS_MSDF:ResolvedTextFaceKind = "atlasMsdf";
}

final class ResolvedTextFace {
	public var kind(default, null):ResolvedTextFaceKind;
	public var source(default, null):String;
	public var bitmapFont(default, null):BitmapFont;
	public var runtimeFont(default, null):Font;
	public var requestedEmbeddedRenderMode(default, null):EmbeddedFontRenderMode;

	public function new(kind:ResolvedTextFaceKind, source:String, bitmapFont:BitmapFont, runtimeFont:Font, requestedEmbeddedRenderMode:EmbeddedFontRenderMode) {
		this.kind = kind;
		this.source = source;
		this.bitmapFont = bitmapFont;
		this.runtimeFont = runtimeFont;
		this.requestedEmbeddedRenderMode = requestedEmbeddedRenderMode;
	}

	public var usesBitmap(get, never):Bool;
	public var usesRuntimeAlpha(get, never):Bool;
	public var usesEmbeddedMsdf(get, never):Bool;

	private inline function get_usesBitmap():Bool {
		return kind == ResolvedTextFaceKind.BITMAP;
	}

	private inline function get_usesRuntimeAlpha():Bool {
		return kind == ResolvedTextFaceKind.RUNTIME_ALPHA;
	}

	private inline function get_usesEmbeddedMsdf():Bool {
		return kind == ResolvedTextFaceKind.ATLAS_MSDF;
	}
}

final class TextBackendTools {
	public static function toRichTextFormat(format:TextFormat):RichTextFormat {
		if (format == null) {
			return RichTextFormat.defaultTextFormat.cloneResolved();
		}

		var richFormat = new RichTextFormat(
			format.font,
			format.size,
			format.color,
			format.bold,
			format.italic,
			format.underline,
			null,
			null,
			format.align,
			null,
			null,
			null,
			format.leading
		);
		richFormat.kerning = format.kerning;
		richFormat.letterSpacing = format.letterSpacing;
		return richFormat.cloneResolved();
	}

	public static function toSimpleTextFormat(format:RichTextFormat):TextFormat {
		if (format == null) {
			return new TextFormat();
		}

		var simpleFormat = new TextFormat(format.font, format.size, format.color, format.horizontalAlign, format.verticalAlign);
		simpleFormat.bold = format.bold;
		simpleFormat.italic = format.italic;
		simpleFormat.underline = format.underline;
		simpleFormat.kerning = format.kerning;
		simpleFormat.leading = format.leading;
		simpleFormat.letterSpacing = format.letterSpacing;
		return simpleFormat;
	}

	public static function resolveTextFace(format:TextFormat, requestedEmbeddedRenderMode:EmbeddedFontRenderMode = null):ResolvedTextFace {
		var source:String = resolveRequestedSource(format);
		var bitmapFont:BitmapFont = source != null && source.length > 0 ? gx.text.TextField.getBitmapFont(source) : null;
		if (bitmapFont != null) {
			return new ResolvedTextFace(ResolvedTextFaceKind.BITMAP, source, bitmapFont, null, EmbeddedFontRenderMode.AUTO);
		}

		var resolvedRequestedMode:EmbeddedFontRenderMode = requestedEmbeddedRenderMode == null ? EmbeddedFontRenderMode.AUTO : requestedEmbeddedRenderMode;
		var bold:Bool = format != null && format.bold == true;
		var italic:Bool = format != null && format.italic == true;
		var runtimeFont:Font = Font.resolve(source, bold, italic);
		if (runtimeFont == null) return null;
		var kind:ResolvedTextFaceKind = ResolvedTextFaceKind.RUNTIME_ALPHA;
		if (resolvedRequestedMode == EmbeddedFontRenderMode.ATLAS_MSDF && runtimeFont != null && runtimeFont.hasEmbeddedMsdfData()) {
			kind = ResolvedTextFaceKind.ATLAS_MSDF;
		}

		return new ResolvedTextFace(kind, source, null, runtimeFont, resolvedRequestedMode);
	}

	public static function resolveRequestedSource(format:TextFormat):String {
		if (format == null || format.font == null || format.font.length == 0) {
			return BitmapFont.MINI;
		}

		return format.font;
	}

	public static function resolveVerticalAlign(format:TextFormat):Align {
		return format == null || format.verticalAlign == null ? Align.CENTER : format.verticalAlign;
	}
}
