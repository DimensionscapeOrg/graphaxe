package gx.text;

import StringTools;
import gx.text.Font;
import gx.text.extensions.format.TextFormatExtensionKey;
import gx.text.extensions.format.TextFormatExtensionValues;
#if (js && html5)
import gx.text._internal.html5.Html5TextTools;
#end
import lime.text.harfbuzz.HBDirection;

@:access(gx.text.Font)
/**
 * Describes character and paragraph formatting for `gx.text.RichTextField`.
 *
 * This type follows the familiar Flash/OpenFL `TextFormat` shape for the public API while also
 * supporting typed extension values for custom renderer features.
 */
class RichTextFormat extends TextFormat {
	private static inline var DEFAULT_FONT_NAME:String = Font.DEFAULT_FONT_NAME;
	private static inline var DEFAULT_SIZE:Int = 14;
	private static inline var DEFAULT_BOLD:Bool = false;
	private static inline var DEFAULT_ITALIC:Bool = false;
	private static inline var DEFAULT_UNDERLINE:Bool = false;
	private static inline var DEFAULT_COLOR:Int = 0x000000;
	private static inline var DEFAULT_ALIGN:TextAlign = LEFT;
	private static var _resolvedStateByKey:Map<String, TextFormatResolvedState>;

	/** Optional hyperlink URL associated with the range. */
	public var url:String;
	/** Optional hyperlink target associated with the range. */
	public var target:String;
	/** Left paragraph margin in pixels. */
	public var leftMargin:Null<Int>;
	/** Right paragraph margin in pixels. */
	public var rightMargin:Null<Int>;
	/** First-line indent in pixels. */
	public var indent:Null<Int>;
	/** Block indent applied to all lines in the paragraph. */
	public var blockIndent:Null<Int>;
	/** Enables bullet paragraph layout for the affected paragraph. */
	public var bullet:Null<Bool>;
	/** Optional tab stop positions in pixels. */
	public var tabStops:Array<Int>;
	/** Alias for `underline` kept for compatibility with earlier internal code. */
	public var underlined(get, set):Null<Bool>;

	@:dox(hide)
	public var __resolvedFont(get, never):String;
	@:dox(hide)
	public var __resolvedSize(get, never):Int;
	@:dox(hide)
	public var __resolvedBold(get, never):Bool;
	@:dox(hide)
	public var __resolvedItalic(get, never):Bool;
	@:dox(hide)
	public var __resolvedUnderlined(get, never):Bool;
	@:dox(hide)
	public var __resolvedColor(get, never):Int;
	@:dox(hide)
	public var __resolvedAlign(get, never):TextAlign;
	@:dox(hide)
	public var __fontCacheKey(get, never):String;

	private var __direction:HBDirection;
	private var __font:Font;
	private var __lineAscent:Float;
	private var __lineDescent:Float;
	private var __lineLeading:Float;
	private var __lineHeight:Float;
	private var __fontSourceKind:String;
	private var __usesCompiledFontMetricsSource:Bool;
	private var __resolvedFontCacheKey:String;
	private var __extensionValues:TextFormatExtensionValues;
	private var __strikethrough:Null<Bool>;

	/** Process-wide default format used for newly constructed text fields. */
	public static var defaultTextFormat(get, set):RichTextFormat;
	private static var _defaultTextFormat:RichTextFormat;

	private static inline function get_defaultTextFormat():RichTextFormat {
		if (_defaultTextFormat == null) {
			_defaultTextFormat = new RichTextFormat(DEFAULT_FONT_NAME, DEFAULT_SIZE, DEFAULT_COLOR, DEFAULT_BOLD, DEFAULT_ITALIC, DEFAULT_UNDERLINE);
			_defaultTextFormat.kerning = false;
			_defaultTextFormat.align = DEFAULT_ALIGN;
			_defaultTextFormat.leftMargin = 0;
			_defaultTextFormat.rightMargin = 0;
			_defaultTextFormat.indent = 0;
			_defaultTextFormat.leading = 0;
			_defaultTextFormat.blockIndent = 0;
			_defaultTextFormat.bullet = false;
			_defaultTextFormat.letterSpacing = 0.0;
			_defaultTextFormat.tabStops = [];
		}
		return _defaultTextFormat;
	}

	private static inline function set_defaultTextFormat(value:RichTextFormat):RichTextFormat {
		return _defaultTextFormat = value;
	}

	/** Returns `true` when the source refers to a runtime-loaded font lane. */
	public static function isRuntimeLoadedFontSource(source:String):Bool {
		return Font.isRuntimeLoadedSource(source);
	}

	/** Returns `true` when the source can use compiled font metrics. */
	public static function usesCompiledFontMetricsSource(source:String):Bool {
		return Font.usesCompiledMetricsSource(source);
	}

	@:dox(hide)
	public static function __invalidateResolvedStateCache():Void {
		_resolvedStateByKey = [];
	}

	/** Creates a new `RichTextFormat`. Unspecified values remain `null` until resolved. */
	public function new(font:String = null, size:Null<Int> = null, color:Null<Int> = null, bold:Null<Bool> = null, italic:Null<Bool> = null,
			underline:Null<Bool> = null, url:String = null, target:String = null, align:TextAlign = null, leftMargin:Null<Int> = null,
			rightMargin:Null<Int> = null, indent:Null<Int> = null, leading:Null<Int> = null) {
		super(DEFAULT_FONT_NAME, DEFAULT_SIZE, DEFAULT_COLOR, DEFAULT_ALIGN, gx.utils.Align.CENTER);
		this.font = font;
		this.size = size;
		this.color = color;
		this.bold = bold;
		this.italic = italic;
		this.underline = underline;
		this.url = url;
		this.target = target;
		this.align = align;
		this.leftMargin = leftMargin;
		this.rightMargin = rightMargin;
		this.indent = indent;
		this.leading = leading;
		this.blockIndent = null;
		this.bullet = null;
		this.kerning = null;
		this.letterSpacing = null;
		this.tabStops = null;
		__extensionValues = null;
		__strikethrough = null;

		__direction = LTR;
		var resolvedState = _resolveCachedState(
			_resolveFontValue(font, null),
			_resolveIntValue(size, null, DEFAULT_SIZE),
			_resolveBoolValue(bold, null, DEFAULT_BOLD),
			_resolveBoolValue(italic, null, DEFAULT_ITALIC)
		);
		_applyResolvedState(resolvedState);
		__lineLeading = leading == null ? 0.0 : leading;
		__lineHeight = __lineAscent + __lineDescent;
	}

	/** Returns a shallow authoring clone of this format. */
	public override function clone():RichTextFormat {
		var cloned = new RichTextFormat(font, size, color, bold, italic, underline, url, target, align, leftMargin, rightMargin, indent, leading);
		cloned.blockIndent = blockIndent;
		cloned.bullet = bullet;
		cloned.kerning = kerning;
		cloned.letterSpacing = letterSpacing;
		cloned.tabStops = tabStops;
		cloned.align = align;
		cloned.__extensionValues = TextFormatExtensionValues.cloneValues(__extensionValues);
		cloned.__strikethrough = __strikethrough;
		return cloned;
	}

	/**
	 * Returns a fully resolved clone using this format overlaid onto an optional fallback.
	 */
	public function cloneResolved(?fallback:RichTextFormat):RichTextFormat {
		var resolved = new RichTextFormat(
			_resolveFontValue(font, fallback),
			_resolveIntValue(size, fallback != null ? fallback.size : null, DEFAULT_SIZE),
			_resolveIntValue(color, fallback != null ? fallback.color : null, DEFAULT_COLOR),
			_resolveBoolValue(bold, fallback != null ? fallback.bold : null, DEFAULT_BOLD),
			_resolveBoolValue(italic, fallback != null ? fallback.italic : null, DEFAULT_ITALIC),
			_resolveBoolValue(underline, fallback != null ? fallback.underline : null, DEFAULT_UNDERLINE),
			_mergeStringValue(url, fallback != null ? fallback.url : null),
			_mergeStringValue(target, fallback != null ? fallback.target : null),
			_resolveAlignValue(this.align, fallback != null ? fallback.align : null),
			_mergeIntValue(leftMargin, fallback != null ? fallback.leftMargin : null),
			_mergeIntValue(rightMargin, fallback != null ? fallback.rightMargin : null),
			_mergeIntValue(indent, fallback != null ? fallback.indent : null),
			_mergeIntValue(leading, fallback != null ? fallback.leading : null)
		);
		resolved.blockIndent = _mergeIntValue(blockIndent, fallback != null ? fallback.blockIndent : null);
		resolved.bullet = _mergeBoolValue(bullet, fallback != null ? fallback.bullet : null);
		resolved.kerning = _mergeBoolValue(kerning, fallback != null ? fallback.kerning : null);
		resolved.letterSpacing = _mergeFloatValue(letterSpacing, fallback != null ? fallback.letterSpacing : null);
		resolved.tabStops = _mergeTabStops(tabStops, fallback != null ? fallback.tabStops : null);
		resolved.__extensionValues = TextFormatExtensionValues.mergeValues(__extensionValues, fallback != null ? fallback.__extensionValues : null);
		resolved.__strikethrough = _mergeBoolValue(__strikethrough, fallback != null ? fallback.__strikethrough : null);
		return resolved;
	}

	/** Resolves an overlay format against a base format and returns the merged result. */
	public static function merge(base:RichTextFormat, overlay:RichTextFormat):RichTextFormat {
		if (overlay == null) {
			return base == null ? RichTextFormat.defaultTextFormat.cloneResolved() : base.cloneResolved();
		}

		return overlay.cloneResolved(base);
	}

	/** Returns `true` when two formats are equivalent for styling and extension values. */
	public static function equals(left:RichTextFormat, right:RichTextFormat):Bool {
		return _equals(left, right, true);
	}

	@:allow(gx.text.engine.TextEngine)
	private static function __equalsExceptColor(left:RichTextFormat, right:RichTextFormat):Bool {
		return _equals(left, right, false);
	}
	@:allow(gx.text.engine.TextEngine)
	private function __isColorOnlyOverlay():Bool {
		return color != null && font == null && size == null && bold == null && italic == null && underline == null
			&& url == null && target == null && align == null && leftMargin == null && rightMargin == null
			&& indent == null && leading == null && blockIndent == null && bullet == null && kerning == null
			&& letterSpacing == null && tabStops == null && __strikethrough == null
			&& (__extensionValues == null || __extensionValues.isEmpty());
	}

	private static function _equals(left:RichTextFormat, right:RichTextFormat, compareColor:Bool):Bool {
		if (left == right) {
			return true;
		}

		if (left == null || right == null) {
			return false;
		}

		return left.font == right.font
			&& left.size == right.size
			&& (!compareColor || left.color == right.color)
			&& left.bold == right.bold
			&& left.italic == right.italic
			&& left.underline == right.underline
			&& left.url == right.url
			&& left.target == right.target
			&& left.align == right.align
			&& left.leftMargin == right.leftMargin
			&& left.rightMargin == right.rightMargin
			&& left.indent == right.indent
			&& left.leading == right.leading
			&& left.blockIndent == right.blockIndent
			&& left.bullet == right.bullet
			&& left.kerning == right.kerning
			&& left.letterSpacing == right.letterSpacing
			&& left.__strikethrough == right.__strikethrough
			&& TextFormatExtensionValues.equals(left.__extensionValues, right.__extensionValues)
			&& _tabStopsEqual(left.tabStops, right.tabStops);
	}

	/** Returns the stored value for a typed extension key, or `null` when unset. */
	public inline function getExtensionValue(key:TextFormatExtensionKey):Dynamic {
		return __extensionValues == null ? null : __extensionValues.getValue(key);
	}

	/** Stores a typed extension value on this format. */
	public function setExtensionValue(key:TextFormatExtensionKey, value:Dynamic):Void {
		if (key == null) {
			return;
		}

		if (value == null) {
			if (__extensionValues != null) {
				__extensionValues.setValue(key, null);
				if (__extensionValues.isEmpty()) {
					__extensionValues = null;
				}
			}
			return;
		}

		if (__extensionValues == null) {
			__extensionValues = new TextFormatExtensionValues();
		}

		__extensionValues.setValue(key, value);
		if (__extensionValues.isEmpty()) {
			__extensionValues = null;
		}
	}

	/** Returns whether two tab-stop arrays contain the same values. */
	public static function tabStopsEqual(left:Array<Int>, right:Array<Int>):Bool {
		return _tabStopsEqual(left, right);
	}

	#if (js && html5)
	private static function _resolveHtml5LineMetrics(resolvedFont:Font, requestedFont:String, resolvedSize:Int, resolvedBold:Bool, resolvedItalic:Bool,
			resolvedFontCacheKey:String):{ ascent:Float, descent:Float, height:Float } {
		var resolvedFontName:String = resolvedFont != null ? resolvedFont.fontName : requestedFont;
		var compiledMetrics = CompiledFontAdvanceModel.resolveCompiledLineMetricsForResolved(resolvedFontCacheKey, resolvedFontName, requestedFont, resolvedFont,
			resolvedSize);
		if (compiledMetrics != null) {
			return compiledMetrics;
		}

		var nativeMetrics = _resolveNativeLineMetrics(resolvedFont, resolvedSize);
		if (nativeMetrics != null) {
			return nativeMetrics;
		}

		return Html5TextTools.measureLineMetricsForResolved(requestedFont, resolvedFontName, resolvedSize, resolvedBold, resolvedItalic);
	}

	private static function _resolveNativeLineMetrics(resolvedFont:Font, resolvedSize:Int):Null<{ ascent:Float, descent:Float, height:Float }> {
		if (resolvedFont == null || resolvedFont._font == null) {
			return null;
		}

		var shouldPreferNative:Bool = @:privateAccess resolvedFont._usesCompiledFontMetricsSource || resolvedFont.fontType == Font.FONT_TYPE_EMBEDDED;
		if (!shouldPreferNative) {
			return null;
		}

		var unitsPerEM:Float = resolvedFont._font.unitsPerEM;
		if (unitsPerEM <= 0) {
			return null;
		}

		var ascent:Float = (resolvedFont._font.ascender / unitsPerEM) * resolvedSize;
		var descent:Float = (Math.abs(resolvedFont._font.descender) / unitsPerEM) * resolvedSize;
		if (Math.isNaN(ascent) || Math.isNaN(descent) || ascent <= 0.0 || descent < 0.0) {
			return null;
		}

		return {
			ascent: ascent,
			descent: descent,
			height: ascent + descent
		};
	}
	#end

	private inline function get___resolvedFont():String {
		return _resolveFontValue(font, null);
	}

	private inline function get___resolvedSize():Int {
		return _resolveIntValue(size, null, DEFAULT_SIZE);
	}

	private inline function get___resolvedBold():Bool {
		return _resolveBoolValue(bold, null, DEFAULT_BOLD);
	}

	private inline function get___resolvedItalic():Bool {
		return _resolveBoolValue(italic, null, DEFAULT_ITALIC);
	}

	private inline function get___resolvedUnderlined():Bool {
		return _resolveBoolValue(underline, null, DEFAULT_UNDERLINE);
	}

	private inline function get___resolvedColor():Int {
		return _resolveIntValue(color, null, DEFAULT_COLOR);
	}

	private inline function get___resolvedAlign():TextAlign {
		return _resolveAlignValue(align, null);
	}

	private inline function get___fontCacheKey():String {
		var styleSuffix:String = "|" + (__resolvedBold ? "b1" : "b0") + "|" + (__resolvedItalic ? "i1" : "i0");
		if (__resolvedFontCacheKey != null && __resolvedFontCacheKey.length > 0) {
			return __resolvedFontCacheKey + styleSuffix;
		}

		return __resolvedFont + styleSuffix;
	}

	private inline function get_underlined():Null<Bool> {
		return underline;
	}

	private inline function set_underlined(value:Null<Bool>):Null<Bool> {
		underline = value;
		return underline;
	}

	private inline function __getExtensionValuesCacheKey():String {
		return __extensionValues == null ? "" : __extensionValues.getCacheKey();
	}

	private inline function __reduceSharedExtensionValues(comparison:RichTextFormat):Void {
		if (__extensionValues == null) {
			return;
		}

		__extensionValues.reduceSharedWith(comparison == null ? null : comparison.__extensionValues);
		if (__extensionValues.isEmpty()) {
			__extensionValues = null;
		}
	}

	private function _applyResolvedState(state:TextFormatResolvedState):Void {
		__font = state.font;
		__fontSourceKind = state.fontSourceKind;
		__usesCompiledFontMetricsSource = state.usesCompiledFontMetricsSource;
		__resolvedFontCacheKey = state.resolvedFontCacheKey;
		__lineAscent = state.lineAscent;
		__lineDescent = state.lineDescent;
	}

	private static function _resolveCachedState(resolvedFontName:String, resolvedSize:Int, resolvedBold:Bool, resolvedItalic:Bool):TextFormatResolvedState {
		if (_resolvedStateByKey == null) {
			_resolvedStateByKey = [];
		}

		var cacheKey:String = resolvedFontName + "|" + resolvedSize + "|" + (resolvedBold ? "b1" : "b0") + "|" + (resolvedItalic ? "i1" : "i0");
		var cachedState = _resolvedStateByKey.get(cacheKey);
		if (cachedState != null) {
			return cachedState;
		}

		var resolvedState = _createResolvedState(resolvedFontName, resolvedSize, resolvedBold, resolvedItalic);
		// A source that fell back may resolve once its library is registered: only real resolutions are cached
		if (!resolvedState.fellBack) _resolvedStateByKey.set(cacheKey, resolvedState);
		return resolvedState;
	}

	private static var _warnedMissingSources:Map<String, Bool>;

	private static function _createResolvedState(resolvedFontName:String, resolvedSize:Int, resolvedBold:Bool, resolvedItalic:Bool):TextFormatResolvedState {
		var resolvedFont:Font = Font.resolveFontRequest(resolvedFontName, resolvedBold, resolvedItalic);
		var fellBack = false;
		if (resolvedFont == null) {
			// A format names a face it wants; when that face isn't there the text still has to draw. Say so once and
			// draw in the fallback face rather than failing whoever built the format.
			if (Font.isExplicitFontSource(resolvedFontName)) {
				if (_warnedMissingSources == null) _warnedMissingSources = [];
				if (!_warnedMissingSources.exists(resolvedFontName)) {
					_warnedMissingSources.set(resolvedFontName, true);
					haxe.Log.trace('Font source "${resolvedFontName}" is not available; drawing with the fallback font', null);
				}
			}
			resolvedFont = Font.resolveFallbackFont(resolvedFontName);
			fellBack = true;
		}

		var resolvedFontCacheKey:String = resolvedFont != null ? @:privateAccess resolvedFont._cacheKey : resolvedFontName;
		#if (js && html5)
		var lineMetrics = _resolveHtml5LineMetrics(resolvedFont, resolvedFontName, resolvedSize, resolvedBold, resolvedItalic, resolvedFontCacheKey);
		var ascent:Float = lineMetrics.ascent;
		var descent:Float = lineMetrics.descent;
		#else
		var ascent:Float = resolvedSize * 0.8;
		var descent:Float = resolvedSize * 0.2;
		if (resolvedFont != null && resolvedFont._font != null && resolvedFont._font.unitsPerEM > 0) {
			ascent = (resolvedFont._font.ascender / resolvedFont._font.unitsPerEM) * resolvedSize;
			descent = ((-resolvedFont._font.descender) / resolvedFont._font.unitsPerEM) * resolvedSize;
		}
		#end

		var state = new TextFormatResolvedState(
			resolvedFont,
			resolvedFont != null ? @:privateAccess resolvedFont._sourceKind : null,
			resolvedFont != null ? @:privateAccess resolvedFont._usesCompiledFontMetricsSource : false,
			resolvedFontCacheKey,
			ascent,
			descent
		);
		state.fellBack = fellBack;
		return state;
	}

	private static inline function _resolveFontValue(value:String, fallback:RichTextFormat):String {
		if (value != null && StringTools.trim(value).length > 0) {
			return value;
		}

		if (fallback != null && fallback.font != null && StringTools.trim(fallback.font).length > 0) {
			return fallback.font;
		}

		return DEFAULT_FONT_NAME;
	}

	private static inline function _resolveBoolValue(value:Null<Bool>, fallback:Null<Bool>, defaultValue:Bool):Bool {
		if (value != null) {
			return value;
		}

		if (fallback != null) {
			return fallback;
		}

		return defaultValue;
	}

	private static inline function _resolveIntValue(value:Null<Int>, fallback:Null<Int>, defaultValue:Int):Int {
		if (value != null) {
			return value;
		}

		if (fallback != null) {
			return fallback;
		}

		return defaultValue;
	}

	private static inline function _resolveAlignValue(value:Null<TextAlign>, fallback:Null<TextAlign>):TextAlign {
		if (value != null) {
			return value;
		}

		if (fallback != null) {
			return fallback;
		}

		return DEFAULT_ALIGN;
	}

	private static inline function _mergeStringValue(value:String, fallback:String):String {
		return value != null ? value : fallback;
	}

	private static inline function _mergeBoolValue(value:Null<Bool>, fallback:Null<Bool>):Null<Bool> {
		return value != null ? value : fallback;
	}

	private static inline function _mergeIntValue(value:Null<Int>, fallback:Null<Int>):Null<Int> {
		return value != null ? value : fallback;
	}

	private static inline function _mergeFloatValue(value:Null<Float>, fallback:Null<Float>):Null<Float> {
		return value != null ? value : fallback;
	}

	private static inline function _mergeTabStops(value:Array<Int>, fallback:Array<Int>):Array<Int> {
		return value != null ? value : fallback;
	}

	private static function _tabStopsEqual(left:Array<Int>, right:Array<Int>):Bool {
		if (left == right) {
			return true;
		}

		if (left == null || right == null || left.length != right.length) {
			return false;
		}

		for (i in 0...left.length) {
			if (left[i] != right[i]) {
				return false;
			}
		}

		return true;
	}
}

@:dox(hide)
private final class TextFormatResolvedState {
	public var font:Font;
	public var fontSourceKind:String;
	public var usesCompiledFontMetricsSource:Bool;
	public var resolvedFontCacheKey:String;
	public var lineAscent:Float;
	public var lineDescent:Float;
	/** The requested face was missing and this is the fallback. **/
	public var fellBack:Bool = false;

	public function new(font:Font, fontSourceKind:String, usesCompiledFontMetricsSource:Bool, resolvedFontCacheKey:String, lineAscent:Float, lineDescent:Float) {
		this.font = font;
		this.fontSourceKind = fontSourceKind;
		this.usesCompiledFontMetricsSource = usesCompiledFontMetricsSource;
		this.resolvedFontCacheKey = resolvedFontCacheKey;
		this.lineAscent = lineAscent;
		this.lineDescent = lineDescent;
	}
}
