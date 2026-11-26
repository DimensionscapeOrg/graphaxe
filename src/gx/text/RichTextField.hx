package gx.text;

#if (flash || air)
#error "gx.text.TextField is not supported on flash or AIR targets."
#end

import haxe.ds.StringMap;
import haxe.CallStack;
import gx.text.engine.TextSpanTree;
import StringTools;
import gx.text.layout.TextLayout;
import gx.text.layout.LayoutRun;
import gx.text.layout.LineBox;
import gx.text.engine.Caret;
import gx.text.engine.TextShaper;
import gx.text.engine.TextShapingSettings;
import gx.text.engine.TextInlineAttachment;
import gx.text._internal.TextBackendTools;
import gx.text._internal.html.HtmlTextParser;
import gx.text._internal.html.HtmlTextParseResult;
import gx.text._internal.html.HtmlTextStyleApplicationMode;
import lime.utils.Assets;
import lime.utils.AssetType;
#if (js && html5)
import gx.text._internal.html5.Html5GlyphRasterizer;
import gx.text._internal.html5.Html5DomTextBridge;
#end
import gx.text.extensions.TextDecorationContext;
import gx.text.extensions.TextDecorationLayer;
import gx.text.extensions.TextDecorationRect;
import gx.text.extensions.TextFieldExtensions;
import gx.text.extensions.builtin.StrikethroughFormatExtension;
import gx.text.extensions.builtin.TextStrokeFormatExtension;
import gx.text.extensions.decoration.StrikethroughDecorationExtension;
import gx.text.extensions.decoration.TextStrokeDecorationExtension;
import gx.errors.RangeError;
import gx.events.Event;
import gx.events.FocusEvent;
import gx.events.KeyboardEvent;
import gx.events.MouseEvent;
import gx.text.events.TextEvent;
import gx.display.Stage;
import gx.utils.CursorStyle;
import gx.math.Point;
import gx.math.Rectangle;
import lime.system.System;
import lime.ui.KeyModifier;
import lime.ui.KeyCode;
import gx.text.engine.GlyphRun;
import gx.text.FontAtlas.GlyphRenderInfo;
import gx.text.Font;
import gx.text.engine.TextEngine;
import gx.display.DisplayObject;
import gx.text._internal.renderer.TilemapTextRenderer;
import gx.text.AntiAliasType;
import gx.system.Clipboard;
import gx.text.StyleSheet;
import gx.text.TextFieldAutoSize;
import gx.text.TextLineMetrics;
import lime.text.Glyph;
import lime.text.Font as LimeFont;
import lime.ui.KeyCode;
import gx.text._internal.ui.TextContextMenuOverlay;
import gx.text._internal.ui.LinkContextMenu;
import gx.text._internal.ui.TextContextMenuOverlay.TextContextMenuAction;
import gx.text.EmbeddedFontRenderMode;

/**
 * Cross-target Graphaxe-native rich text field implementation.
 *
 * This class supports plain text, `htmlText`, selection, input, scrolling, custom extensions,
 * and full renderer-hosted presentation inside the canonical `gx.text` API.
 *
 * @event TextEvent.LINK Dispatched when an `event:` hyperlink run is activated.
 * @event softKeyboardActivating Dispatched before the field requests the platform soft keyboard.
 * @event softKeyboardActivate Dispatched after the field activates soft-keyboard input.
 * @event softKeyboardDeactivate Dispatched after the field deactivates soft-keyboard input.
 */
@:access(gx.text._internal.renderer.TilemapTextRenderer)
@:access(gx.text.RichTextFormat)
@:access(gx.text.Font)
@:access(gx.text.TextField)
@:access(gx.events.Pointer)
@:allow(gx.text._internal.html5.Html5DomTextBridge)
class RichTextField extends TextField {
	private static inline var __selectionColor:Int = 0xB5D5FF;
	private static inline var __selectionAlpha:Float = 0.35;
	private static inline var __horizontalGutter:Float = 2.0;
	private static inline var __verticalGutter:Float = 2.0;
	private static inline var __hitTestEpsilon:Float = 0.005;
	private static inline var __autoSizeWidthPadding:Float = 7.85;
	private static inline var __autoSizeHeightPadding:Float = 4.0;
	private static inline var __maxHtmlParseCacheEntries:Int = 16;
	private static inline var __softKeyboardActivatingEventType:String = "softKeyboardActivating";
	private static inline var __softKeyboardActivateEventType:String = "softKeyboardActivate";
	private static inline var __softKeyboardDeactivateEventType:String = "softKeyboardDeactivate";
	private static inline var __extensionsEnabled:Bool = #if disable_textfield_extensions false #else true #end;
	private static var __cursorOwner:RichTextField;
	private static var __textInputOwner:RichTextField;
	private static var _defaultExtensions:Null<TextFieldExtensions>;

	private var _tilemapTextRenderer:TilemapTextRenderer;
	private var _textEngine:TextEngine;
	private var _textLayout:TextLayout;
	private var _defaultTextformat:RichTextFormat;
	private var _linkContextMenu:LinkContextMenu;
	private var _extensions:Null<TextFieldExtensions>;
	private var _decorationContext:Null<TextDecorationContext>;
	private var _type:TextFieldType;
	private var _caret:Caret;
	private var _layoutDirty:Bool = true;
	private var _textVisualDirty:Bool = true;
	private var _layoutDirtyStartIndex:Int = 0;
	private var _layoutChangeStartIndex:Int = 0;
	private var _layoutReuseOldStartIndex:Int = -1;
	private var _layoutReuseNewStartIndex:Int = -1;
	private var _renderQueued:Bool = false;
	private var _isSetup:Bool = false;
	private var _isMouseSelecting:Bool = false;
	private var _deferImmediateVisualFlush:Bool = false;
	private var _isHoveringWindow:Bool = false;
	private var _isHoveringHtmlLink:Bool = false;
	private var _cursorIsHtmlLink:Bool = false;
	private var _mouseSelectionDidMove:Bool = false;
	private var _mouseWordSelection:Bool = false;
	private var _mouseLineSelection:Bool = false;
	private var _softKeyboardActive:Bool = false;
	private var _mouseSelectionAnchorIndex:Int = 0;
	private var _selectionAnchorIndex:Null<Int> = null;
	private var _selectionActiveIndex:Null<Int> = null;
	private var _selectionDragCandidate:Bool = false;
	private var _selectionDragActive:Bool = false;
	private var _selectionDragSourceStartIndex:Int = 0;
	private var _selectionDragSourceEndIndex:Int = 0;
	private var _selectionDragInitialIndex:Int = 0;
	private var _selectionDragTargetIndex:Null<Int> = null;
	private var _mouseSelectionStartStageX:Float = 0.0;
	private var _mouseSelectionStartStageY:Float = 0.0;
	private var _scratchStagePoint:Point = new Point();
	private var _scratchLocalPoint:Point = new Point();
	private var _scratchSecondaryLocalPoint:Point = new Point();
	private var _specialSelectionInitialIndex:Int = 0;
	private var _selectionClickRawCount:Int = 0;
	private var _selectionClickStreakCount:Int = 0;
	private var _selectionClickWordStart:Int = -1;
	private var _selectionClickWordEnd:Int = -1;
	private var _selectionClickLineIndex:Int = -1;
	private var __debugLastPointerTapCount:Int = 0;
	private var __debugLastNativeClickCount:Int = 0;
	private var __debugLastResolvedSelectionClickCount:Int = 0;
	private var __debugPreviousSelectionClickRawCount:Int = 0;
	private var __debugPreviousSelectionClickStreakCount:Int = 0;
	private var __debugPreviousSelectionWordStart:Int = -1;
	private var __debugPreviousSelectionWordEnd:Int = -1;
	private var __debugPreviousSelectionLineIndex:Int = -1;
	private var __debugLastSelectionIndex:Int = -1;
	private var __debugLastSelectionWordStart:Int = -1;
	private var __debugLastSelectionWordEnd:Int = -1;
	private var __debugLastSelectionLineIndex:Int = -1;
	private var __debugLastMouseButton:Int = -1;
	private var __debugLastMouseDownX:Float = 0.0;
	private var __debugLastMouseDownY:Float = 0.0;
	private var __debugLastMouseDownLocalX:Float = 0.0;
	private var __debugLastMouseDownLocalY:Float = 0.0;
	private var __debugLastMouseMoved:Bool = false;
	private var __debugLastSelectionMode:String = "caret";
	private var __debugLastInteractionPhase:String = "idle";
	private var __debugSelectionRawProgressed:Bool = false;
	private var __debugSelectionHadStreak:Bool = false;
	private var __debugSelectionWordMatched:Bool = false;
	private var __debugSelectionLineMatched:Bool = false;
	private var __debugSelectionResetCount:Int = 0;
	private var __debugLastSelectionResetReason:String = "none";
	private var __debugWindowDeactivateCount:Int = 0;
	private var __debugTextEditEventCount:Int = 0;
	private var __debugTextInputEventCount:Int = 0;
	private var __debugLastTextEditText:String = "";
	private var __debugLastTextEditStart:Int = -1;
	private var __debugLastTextEditLength:Int = -1;
	private var __debugLastTextInputText:String = "";
	private var __debugVisualScheduleCount:Int = 0;
	private var __debugVisualFlushCount:Int = 0;
	private var __debugVisualEnterFrameCount:Int = 0;
	private var _lastRenderedSelectionBeginIndex:Int = -1;
	private var _lastRenderedSelectionEndIndex:Int = -1;
	private var _imeCompositionActive:Bool = false;
	private var _imeCompositionBaseStartIndex:Int = -1;
	private var _imeCompositionText:String = "";
	private var _background:Bool = false;
	private var _backgroundColor:Int = 0xffffff;
	private var _border:Bool = false;
	private var _borderColor:Int = 0x000000;
	private var _embedFonts:Bool = false;
	private var _useCompiledFontMetrics:Bool = false;
	private var _rawText:String = "";
	private var _htmlSource:String = "";
	private var _isHTML:Bool = false;
	private var _condenseWhite:Bool = false;
	private var _htmlHasLinks:Bool = false;
	private var _styleSheet:StyleSheet;
	private var _htmlStyleSheetInfluenced:Bool = false;
	private var _htmlParsedWithFullStyleSheet:Bool = false;
	private var _htmlHasStrikethrough:Bool = false;
	private var _htmlParseCacheBuckets:StringMap<HtmlTextParseCacheBucket>;
	private var _htmlParseCacheSize:Int = 0;
	private var _htmlParseCacheUsageTick:Int = 0;
	private var _displayAsPassword:Bool = false;
	private var _maxChars:Int = 0;
	private var _selectable:Bool = true;
	private var _mouseWheelEnabled:Bool = true;
	private var _restrictValue:String;
	private var _restrictRegexp:EReg;
	private var _passwordChar:String;
	private var _passwordAdvanceCache:StringMap<Float>;
	private var _verticalCaretTargetX:Null<Float>;
	private var _autoSize:TextFieldAutoSize = TextFieldAutoSize.NONE;
	private var _sharpness:Float = 0.0;
	private var _thickness:Float = 0.0;
	#if (js && html5)
	private var _html5DomTextBridge:Html5DomTextBridge;
	#end
	private var _autoSizeContentOffsetX:Float = 0.0;
	private var __thisWidth:Float = 400;
	private var __thisHeight:Float = 200;
	private var __layoutWidth:Float = 400;
	private var __layoutHeight:Float = 200;

	/** Whether a background fill should be drawn. */
	public var background(get, set):Bool;
	/** Background fill color. */
	public var backgroundColor(get, set):Int;
	/** Border color. */
	public var borderColor(get, set):Int;
	/** Bottom-most visible line index. */
	public var bottomScrollV(get, never):Int;
	/** Whether whitespace should be condensed when parsing `htmlText`. */
	public var condenseWhite(get, set):Bool;
	/** Whether embedded font resolution should be preferred over device fonts. */
	public var embedFonts(get, set):Bool;
	/** Rich HTML contents of the field. Setting this replaces plain `text`. */
	public var htmlText(get, set):String;
	/** Total logical character count. */
	public var length(get, never):Int;
	/** Maximum horizontal scroll position. */
	public var maxScrollH(get, never):Int;
	/** Maximum vertical scroll position. */
	public var maxScrollV(get, never):Int;
	/** Whether wheel scrolling is enabled while the pointer is over the field. */
	public var mouseWheelEnabled(get, set):Bool;
	/** Whether compiled font metrics should be used when available. Disabled by default. */
	public var useCompiledFontMetrics(get, set):Bool;
	/** Whether multiple lines are allowed. */
	public var multiline(get, set):Bool;
	/** Horizontal scroll position in character columns. */
	public var scrollH(get, set):Int;
	/** Vertical scroll position in line units. */
	public var scrollV(get, set):Int;
	/** Alpha-mask sharpness hint applied during glyph rasterization. */
	public var sharpness(get, set):Float;
	/** Alpha-mask thickness hint applied during glyph rasterization. */
	public var thickness(get, set):Float;
	/** Optional stylesheet used when parsing `htmlText`. */
	public var styleSheet(get, set):StyleSheet;
	/** Default text color for the field. */
	public var textColor(get, set):Int;
	/** Single-character mask used when `displayAsPassword` is enabled. */
	public var passwordChar(get, set):String;
	/** Default format applied to new text and as a fallback for HTML parsing. */
	public var defaultTextFormat(get, set):RichTextFormat;
	/** Optional semantic and decoration extensions applied to this field. */
	public var extensions(get, set):Null<TextFieldExtensions>;
	/** Global extension bundle applied to newly constructed fields by default. */
	public static var defaultExtensions(get, set):Null<TextFieldExtensions>;

	// TODO priority guide:
	// P0 = core edit/selection behavior required for basic TextField input parity
	// P1 = line model and metrics needed by caret movement, measurement, and inspection APIs
	// P2 = hit testing and geometry helpers built on top of the line model
	// P3 = formatting APIs that depend on stable span/range behavior
	// P4 = outer object semantics and lower-priority visual/config parity
	// Optional parity-tuned font lane: embedded asset-backed fonts using compiled asset-font advances.
	// This must be opted into on the custom field with useCompiledFontMetrics = true.
	// Asset ids and registered asset-font names only use compiled asset-font metrics when embedFonts = true
	// and useCompiledFontMetrics = true.
	// Loose file-path font loads and system/device-font name resolution stay on the raw runtime shaping path.
	// embedFonts=true is accepted on the public API.
	// AntiAliasType/sharpness/thickness are part of the public surface, but parity between
	// target-specific text backends is still evolving.
	private inline function __notImplemented<T>():T {
			throw("not implemented yet");
	}

	private static inline function __getExtensionsDisabledErrorMessage():String {
		return "TextField extensions are disabled in this build. Remove -D disable_textfield_extensions to use TextField.defaultExtensions or field.extensions.";
	}

	override function __onAntiAliasTypeChanged():Void {
		_textEngine.setShapingSettings(__getEffectiveShapingSettings());
		_textLayout.antiAliasType = __getEffectiveLayoutAntiAliasType();
		__invalidateLayout();
		__scheduleVisualUpdate();
	}

	override function __onGridFitTypeChanged():Void {
		if (_tilemapTextRenderer != null && _tilemapTextRenderer.setGridFitType(_gridFitType)) {
			_textVisualDirty = true;
			__scheduleVisualUpdate();
			__setRenderDirty();
		}
	}

	override function __onTextureSmoothingChanged():Void {
		if (_renderer != null) {
			_renderer.contentSmoothing = _textureSmoothing;
		}
		if (_tilemapTextRenderer != null) {
			_tilemapTextRenderer.setTextureSmoothing(__vectorTextureSmoothing());
			if (_tilemapTextRenderer.textureSmoothingRequiresRedraw || (_extensions != null && _extensions.hasDecorations) || __hasInternalTextStroke()) {
				_textVisualDirty = true;
				__scheduleVisualUpdate();
			}
			__setRenderDirty();
		}
	}

	private static inline function get_defaultExtensions():Null<TextFieldExtensions> {
		return _defaultExtensions;
	}

	private static function set_defaultExtensions(value:Null<TextFieldExtensions>):Null<TextFieldExtensions> {
		if (!__extensionsEnabled && value != null) {
			throw(__getExtensionsDisabledErrorMessage());
		}

		return _defaultExtensions = value;
	}

	private static inline function __normalizeIncomingText(value:String):String {
		if (value == null || value.length == 0) {
			return value == null ? "" : value;
		}

		if (value.indexOf("\r") == -1) {
			return value;
		}

		return StringTools.replace(StringTools.replace(value, "\r\n", "\n"), "\r", "\n");
	}

	private static inline function __collapseHtmlWhitespace(value:String):String {
		return value == null || value.length == 0 ? (value == null ? "" : value) : ~/\s+/g.replace(value, " ");
	}

	private static inline function __toPublicText(value:String):String {
		if (value == null || value.length == 0) {
			return value == null ? "" : value;
		}

		return StringTools.replace(value, "\n", "\r");
	}

	private inline function __clearHtmlSource():Void {
		_isHTML = false;
		_htmlSource = "";
		_htmlHasLinks = false;
		_htmlStyleSheetInfluenced = false;
		_htmlParsedWithFullStyleSheet = false;
		_htmlHasStrikethrough = false;
		_textLayout.excludeTrailingEmptyHtmlParagraphFromTextHeight = false;
	}

	private static function __parseResultHasStrikethrough(parseResult:HtmlTextParseResult):Bool {
		if (parseResult == null || parseResult.slices == null || parseResult.slices.length == 0) {
			return false;
		}

		for (slice in parseResult.slices) {
			if (slice != null && slice.format != null && StrikethroughFormatExtension.getStrikethrough(slice.format) == true) {
				return true;
			}
		}

		return false;
	}

	private static function __parseResultHasLinks(parseResult:HtmlTextParseResult):Bool {
		if (parseResult == null || parseResult.slices == null || parseResult.slices.length == 0) {
			return false;
		}

		for (slice in parseResult.slices) {
			if (slice != null && slice.format != null && slice.format.url != null && slice.format.url.length > 0) {
				return true;
			}
		}

		return false;
	}

	private inline function __clearHtmlParseCache():Void {
		_htmlParseCacheBuckets = null;
		_htmlParseCacheSize = 0;
		_htmlParseCacheUsageTick = 0;
	}

	private inline function __getHtmlParseCacheBuckets():StringMap<HtmlTextParseCacheBucket> {
		if (_htmlParseCacheBuckets == null) {
			_htmlParseCacheBuckets = new StringMap();
		}

		return _htmlParseCacheBuckets;
	}

	private inline function __touchHtmlParseCacheEntry(entry:HtmlTextParseCacheEntry):Void {
		_htmlParseCacheUsageTick++;
		entry.lastUsedTick = _htmlParseCacheUsageTick;
	}

	private function __getHtmlParseCacheBucket(stateKey:String, create:Bool = true):HtmlTextParseCacheBucket {
		var buckets = __getHtmlParseCacheBuckets();
		var bucket = buckets.get(stateKey);
		if (bucket == null && create) {
			bucket = new HtmlTextParseCacheBucket(stateKey);
			buckets.set(stateKey, bucket);
		}
		return bucket;
	}

	private function __evictLeastRecentlyUsedHtmlParseResult():Void {
		if (_htmlParseCacheSize <= 0 || _htmlParseCacheBuckets == null) {
			return;
		}

		var oldestBucket:HtmlTextParseCacheBucket = null;
		var oldestParseInput:String = null;
		var oldestEntry:HtmlTextParseCacheEntry = null;
		for (bucket in _htmlParseCacheBuckets) {
			for (parseInput in bucket.entries.keys()) {
				var entry = bucket.entries.get(parseInput);
				if (entry == null) {
					continue;
				}

				if (oldestEntry == null || entry.lastUsedTick < oldestEntry.lastUsedTick) {
					oldestBucket = bucket;
					oldestParseInput = parseInput;
					oldestEntry = entry;
				}
			}
		}

		if (oldestBucket == null || oldestParseInput == null) {
			return;
		}

		if (oldestBucket.entries.remove(oldestParseInput)) {
			oldestBucket.entryCount--;
			_htmlParseCacheSize--;
			if (oldestBucket.entryCount <= 0) {
				_htmlParseCacheBuckets.remove(oldestBucket.stateKey);
			}
		}
	}

	private static inline function __getHtmlStyleApplicationModeCacheKey(styleApplicationMode:HtmlTextStyleApplicationMode):String {
		return styleApplicationMode == LinkOnly ? "link" : "full";
	}

	private static inline function __getHtmlCacheKeyPart(value:String):String {
		var resolvedValue:String = value == null ? "" : value;
		return resolvedValue.length + ":" + resolvedValue;
	}

	private static function __compareCacheKeyStrings(left:String, right:String):Int {
		if (left == right) {
			return 0;
		}

		return left < right ? -1 : 1;
	}

	private static function __buildTextFormatCacheKey(format:RichTextFormat):String {
		var resolvedFormat:RichTextFormat = format == null ? RichTextFormat.defaultTextFormat : format;
		var tabStopsKey:String = "";
		if (resolvedFormat.tabStops != null && resolvedFormat.tabStops.length > 0) {
			var tabStopParts:Array<String> = [];
			for (tabStop in resolvedFormat.tabStops) {
				tabStopParts.push(Std.string(tabStop));
			}
			tabStopsKey = tabStopParts.join(",");
		}

		var parts:Array<String> = [];
		parts.push(__getHtmlCacheKeyPart(resolvedFormat.font));
		parts.push(__getHtmlCacheKeyPart(resolvedFormat.size == null ? "" : Std.string(resolvedFormat.size)));
		parts.push(__getHtmlCacheKeyPart(resolvedFormat.color == null ? "" : Std.string(resolvedFormat.color)));
		parts.push(__getHtmlCacheKeyPart(resolvedFormat.bold == null ? "" : (resolvedFormat.bold ? "1" : "0")));
		parts.push(__getHtmlCacheKeyPart(resolvedFormat.italic == null ? "" : (resolvedFormat.italic ? "1" : "0")));
		parts.push(__getHtmlCacheKeyPart(resolvedFormat.underline == null ? "" : (resolvedFormat.underline ? "1" : "0")));
		parts.push(__getHtmlCacheKeyPart(resolvedFormat.url));
		parts.push(__getHtmlCacheKeyPart(resolvedFormat.target));
		parts.push(__getHtmlCacheKeyPart(resolvedFormat.align == null ? "" : Std.string(resolvedFormat.align)));
		parts.push(__getHtmlCacheKeyPart(resolvedFormat.leftMargin == null ? "" : Std.string(resolvedFormat.leftMargin)));
		parts.push(__getHtmlCacheKeyPart(resolvedFormat.rightMargin == null ? "" : Std.string(resolvedFormat.rightMargin)));
		parts.push(__getHtmlCacheKeyPart(resolvedFormat.indent == null ? "" : Std.string(resolvedFormat.indent)));
		parts.push(__getHtmlCacheKeyPart(resolvedFormat.leading == null ? "" : Std.string(resolvedFormat.leading)));
		parts.push(__getHtmlCacheKeyPart(resolvedFormat.blockIndent == null ? "" : Std.string(resolvedFormat.blockIndent)));
		parts.push(__getHtmlCacheKeyPart(resolvedFormat.bullet == null ? "" : (resolvedFormat.bullet ? "1" : "0")));
		parts.push(__getHtmlCacheKeyPart(resolvedFormat.kerning == null ? "" : (resolvedFormat.kerning ? "1" : "0")));
		parts.push(__getHtmlCacheKeyPart(resolvedFormat.letterSpacing == null ? "" : Std.string(resolvedFormat.letterSpacing)));
		parts.push(__getHtmlCacheKeyPart(@:privateAccess resolvedFormat.__getExtensionValuesCacheKey()));
		parts.push(__getHtmlCacheKeyPart(tabStopsKey));
		return parts.join("|");
	}

	private static function __buildHtmlStyleObjectCacheKey(styleObject:Dynamic):String {
		if (styleObject == null) {
			return "";
		}

		var fieldNames:Array<String> = Reflect.fields(styleObject);
		if (fieldNames == null || fieldNames.length == 0) {
			return "";
		}

		fieldNames.sort(__compareCacheKeyStrings);
		var parts:Array<String> = [];
		for (fieldName in fieldNames) {
			parts.push(__getHtmlCacheKeyPart(fieldName));
			parts.push(__getHtmlCacheKeyPart(Std.string(Reflect.field(styleObject, fieldName))));
		}
		return parts.join("|");
	}

	private static function __buildHtmlStyleSheetCacheKey(styleSheet:StyleSheet, styleApplicationMode:HtmlTextStyleApplicationMode):String {
		if (styleSheet == null) {
			return "";
		}

		var selectorNames:Array<String> = styleApplicationMode == LinkOnly ? ["a:link"] : styleSheet.styleNames;
		if (selectorNames == null || selectorNames.length == 0) {
			return "";
		}

		selectorNames = selectorNames.copy();
		selectorNames.sort(__compareCacheKeyStrings);
		var parts:Array<String> = [];
		for (selectorName in selectorNames) {
			parts.push(__getHtmlCacheKeyPart(selectorName));
			parts.push(__getHtmlCacheKeyPart(__buildHtmlStyleObjectCacheKey(styleSheet.getStyle(selectorName))));
		}
		return parts.join("|");
	}

	private function __getHtmlParseStateCacheKey(styleApplicationMode:HtmlTextStyleApplicationMode):String {
		var baseFormat:RichTextFormat = _defaultTextformat == null ? RichTextFormat.defaultTextFormat : _defaultTextformat;
		var parts:Array<String> = [];
		parts.push(__getHtmlCacheKeyPart(__getHtmlStyleApplicationModeCacheKey(styleApplicationMode)));
		parts.push(__getHtmlCacheKeyPart(_textLayout.multiline ? "1" : "0"));
		parts.push(__getHtmlCacheKeyPart(__buildTextFormatCacheKey(baseFormat)));
		parts.push(__getHtmlCacheKeyPart(__buildHtmlStyleSheetCacheKey(_styleSheet, styleApplicationMode)));
		return parts.join("|");
	}

	private function __getCompiledHtmlParseResult(parseInput:String, styleApplicationMode:HtmlTextStyleApplicationMode):HtmlTextParseResult {
		var stateKey:String = __getHtmlParseStateCacheKey(styleApplicationMode);
		var bucket = __getHtmlParseCacheBucket(stateKey, false);
		var cachedEntry:HtmlTextParseCacheEntry = bucket == null ? null : bucket.entries.get(parseInput);
		if (cachedEntry != null) {
			__touchHtmlParseCacheEntry(cachedEntry);
			return cachedEntry.result;
		}

		var parseResult:HtmlTextParseResult = HtmlTextParser.parse(parseInput, _textLayout.multiline, _styleSheet, _defaultTextformat, styleApplicationMode);
		bucket = __getHtmlParseCacheBucket(stateKey);
		cachedEntry = bucket.entries.get(parseInput);
		if (cachedEntry == null) {
			if (_htmlParseCacheSize >= __maxHtmlParseCacheEntries) {
				__evictLeastRecentlyUsedHtmlParseResult();
			}

			bucket = __getHtmlParseCacheBucket(stateKey);
			cachedEntry = new HtmlTextParseCacheEntry(0, parseResult);
			bucket.entries.set(parseInput, cachedEntry);
			bucket.entryCount++;
			_htmlParseCacheSize++;
		} else {
			cachedEntry.result = parseResult;
		}

		__touchHtmlParseCacheEntry(cachedEntry);
		return parseResult;
	}

	private function __applyHtmlTextSource(source:String, styleApplicationMode:HtmlTextStyleApplicationMode = Full):Void {
		__clearVerticalCaretTargetX();
		_textLayout.enableAutoScrollToCaret();
		__clearImeCompositionState();
		__invalidateLayout();
		_isHTML = true;
		_htmlSource = source == null ? "" : source;

		var parseInput:String = __normalizeIncomingText(_htmlSource);
		if (_condenseWhite) {
			parseInput = __collapseHtmlWhitespace(parseInput);
		}

		var parseResult:HtmlTextParseResult = __getCompiledHtmlParseResult(parseInput, styleApplicationMode);
		_rawText = parseResult.text;
		_htmlHasLinks = __parseResultHasLinks(parseResult);
		_htmlHasStrikethrough = __parseResultHasStrikethrough(parseResult);
		_textEngine.setFormattedText(_rawText, parseResult.slices);
		_htmlParsedWithFullStyleSheet = _styleSheet != null && styleApplicationMode == Full;
		_htmlStyleSheetInfluenced = _styleSheet != null;
		_textLayout.excludeTrailingEmptyHtmlParagraphFromTextHeight = _htmlStyleSheetInfluenced;
		_textLayout.usesCompiledFontMetrics = __usesCompiledFontMetrics();
	}

	private inline function __reapplyHtmlTextIfNeeded():Void {
		if (_isHTML) {
			__applyHtmlTextSource(_htmlSource);
		}
	}

	private inline function __clampRawIndex(value:Int):Int {
		var maxIndex:Int = _rawText == null ? 0 : _rawText.length;
		if (value < 0) {
			return 0;
		}

		if (value > maxIndex) {
			return maxIndex;
		}

		return value;
	}

	private function __createRestrictRegexp(restrict:String):EReg {
		var declinedRange:EReg = ~/\^([^\^]+)/g;
		var declined:String = "";
		var accepting:Bool = false;
		var accepted:String = declinedRange.map(restrict, function(ereg:EReg):String {
			if (accepting) {
				accepting = false;
				return ereg.matched(1);
			}

			declined += ereg.matched(1);
			accepting = true;
			return "";
		});

		var testRegexpParts:Array<String> = [];
		if (accepted.length > 0) {
			testRegexpParts.push('[^' + accepted + ']');
		}

		if (declined.length > 0) {
			testRegexpParts.push('[' + declined + ']');
		}

		return testRegexpParts.length > 0 ? new EReg('(' + testRegexpParts.join('|') + ')', "g") : null;
	}

	private inline function __sanitizePasswordChar(value:String):String {
		if (value == null || value.length == 0) {
			return "*";
		}

		return value.substr(0, 1);
	}

	private static inline function __quantizeToTwips(value:Float):Float {
		return Math.round(value * 20.0) / 20.0;
	}

	private static inline function __hasTextContextMenu():Bool {
		return gx.ui.ContextMenu.isShowing;
	}

	private static function __hideTextContextMenu(owner:Null<RichTextField> = null):Void {
		if (owner != null) gx.ui.ContextMenu.dismissFor(owner); else gx.ui.ContextMenu.dismiss();
	}

	private inline function __hasStageWindow():Bool {
		return stage != null && stage.window != null;
	}

	private static inline function __supportsDesktopTextContextMenuTarget():Bool {
		#if (windows || mac || linux)
		return true;
		#else
		return false;
		#end
	}

	private inline function __usesPasswordGeometry():Bool {
		return _displayAsPassword;
	}

	private function __handleRuntimeFailure(context:String, error:Dynamic):Void {
		trace('gx.text.TextField runtime failure [' + context + ']: ' + Std.string(error) + "\n" + CallStack.toString(CallStack.exceptionStack()));
		__cancelVisualUpdate();
		_renderQueued = false;
		interactive = false;
		tabEnabled = false;
		_textVisualDirty = false;
		if (_caret != null) {
			_caret.hide();
		}
	}

	private inline function __usesCompiledLayoutMetrics():Bool {
		return _textLayout != null && _textLayout.usesCompiledLayoutMetrics();
	}

	private inline function __getPasswordAdvanceCacheKey(run:LayoutRun):String {
		return run.format.__fontCacheKey + "|" + run.format.__resolvedSize + "|" + (__usesCompiledLayoutMetrics() ? "compiled" : "raw") + "|" + _passwordChar;
	}

	private function __getPasswordCharAdvance(run:LayoutRun):Float {
		if (run == null || run.length == 0) {
			return 0.0;
		}

		var cacheKey:String = __getPasswordAdvanceCacheKey(run);
		var cachedAdvance:Null<Float> = _passwordAdvanceCache.get(cacheKey);
		if (cachedAdvance != null) {
			return cachedAdvance;
		}

		var passwordRun = TextShaper.shape(_passwordChar, run.format, run.source != null ? run.source.shapingSettings : null);
		var advance:Float = 0.0;
		if (passwordRun != null && passwordRun.length > 0) {
			advance = __usesCompiledLayoutMetrics() ? passwordRun.compiledWidth : passwordRun.getCharWidthAt(0);
		}

		if (advance <= 0.0) {
			advance = __usesCompiledLayoutMetrics() ? run.getLayoutCharWidthAt(0) : run.getCharWidthAt(0);
		}

		_passwordAdvanceCache.set(cacheKey, advance);
		return advance;
	}

	private inline function __isWithinHorizontalContentBounds(x:Float):Bool {
		return x >= __horizontalGutter && x < (width - __horizontalGutter - 1.0);
	}

	private inline function __isLineVisible(line:LineBox):Bool {
		return line != null && line.y >= __verticalGutter - 0.001 && line.y < height;
	}

	private inline function __getLineContentTop(line:LineBox):Float {
		return line.baselineY - line.ascent;
	}

	private inline function __getLineContentHeight(line:LineBox):Float {
		var contentHeight:Float = line.ascent + line.descent;
		return contentHeight > 0 ? contentHeight : line.height;
	}

	private inline function __getLineBottom(line:LineBox):Float {
		return line.y + line.height;
	}

	private inline function __isVisualViewportRectVisible(y:Float, heightValue:Float):Bool {
		if (y < __verticalGutter - __hitTestEpsilon) {
			return false;
		}

		if (y <= __verticalGutter + __hitTestEpsilon) {
			return true;
		}

		return y + heightValue <= height + __hitTestEpsilon;
	}

	private function __getPasswordLineXAtCharIndex(line:LineBox, charIndex:Int):Float {
		if (line == null) {
			return 0.0;
		}

		var visibleEndIndex:Int = line.startIndex + line.visibleLength;
		if (line.visibleLength <= 0 || charIndex <= line.startIndex) {
			return line.x;
		}

		if (charIndex >= visibleEndIndex) {
			return __getPasswordLineVisualEndX(line);
		}

		var currentX:Float = line.x;
		var currentIndex:Int = line.startIndex;
		for (i in 0...line.runs.length) {
			var run:LayoutRun = line.runs[i];
			if (currentIndex >= visibleEndIndex) {
				break;
			}

			var runVisibleLength:Int = run.length;
			var remainingVisibleLength:Int = visibleEndIndex - currentIndex;
			if (runVisibleLength > remainingVisibleLength) {
				runVisibleLength = remainingVisibleLength;
			}

			if (runVisibleLength <= 0) {
				currentIndex += run.length;
				continue;
			}

			var passwordAdvance:Float = __getPasswordCharAdvance(run);
			for (j in 0...runVisibleLength) {
				var globalCharIndex:Int = currentIndex + j;
				if (charIndex == globalCharIndex) {
					return currentX;
				}

				var nextX:Float = currentX + passwordAdvance;
				if (nextX < currentX) {
					nextX = currentX;
				}
				currentX = nextX;
			}

			currentIndex += run.length;
		}

		return __getPasswordLineVisualEndX(line);
	}

	private function __getPasswordLineVisualEndX(line:LineBox):Float {
		if (line == null || line.visibleLength <= 0) {
			return line != null ? line.x : 0.0;
		}

		var currentX:Float = line.x;
		var currentIndex:Int = line.startIndex;
		var visibleEndIndex:Int = line.startIndex + line.visibleLength;
		var lastVisibleCharIndex:Int = visibleEndIndex - 1;
		for (i in 0...line.runs.length) {
			var run:LayoutRun = line.runs[i];
			if (currentIndex >= visibleEndIndex) {
				break;
			}

			var runVisibleLength:Int = run.length;
			var remainingVisibleLength:Int = visibleEndIndex - currentIndex;
			if (runVisibleLength > remainingVisibleLength) {
				runVisibleLength = remainingVisibleLength;
			}

			if (runVisibleLength <= 0) {
				currentIndex += run.length;
				continue;
			}

			var passwordAdvance:Float = __getPasswordCharAdvance(run);
			currentX += passwordAdvance * runVisibleLength;
			currentIndex += run.length;
		}

		return currentX;
	}

	private function __getPasswordLineWidth(line:LineBox):Float {
		return line == null ? 0.0 : __getPasswordLineVisualEndX(line) - line.x;
	}

	private inline function __syncDrawnLineWidth():Void {
		_textLayout.drawnLineWidth = __usesPasswordGeometry() ? __getPasswordLineWidth : null;
	}

	private function __getPasswordCaretXAtCharIndex(line:LineBox, charIndex:Int):Float {
		if (line == null) {
			return 0.0;
		}

		var visibleEndIndex:Int = line.startIndex + line.visibleLength;
		if (line.visibleLength <= 0 || charIndex <= line.startIndex) {
			return line.x;
		}

		if (charIndex >= visibleEndIndex) {
			charIndex = visibleEndIndex;
		}

		var currentX:Float = line.x;
		var currentIndex:Int = line.startIndex;
		for (i in 0...line.runs.length) {
			var run:LayoutRun = line.runs[i];
			if (currentIndex >= visibleEndIndex) {
				break;
			}

			var runVisibleLength:Int = run.length;
			var remainingVisibleLength:Int = visibleEndIndex - currentIndex;
			if (runVisibleLength > remainingVisibleLength) {
				runVisibleLength = remainingVisibleLength;
			}

			if (runVisibleLength <= 0) {
				currentIndex += run.length;
				continue;
			}

			var passwordAdvance:Float = __getPasswordCharAdvance(run);
			for (j in 0...runVisibleLength) {
				if (charIndex <= currentIndex + j) {
					return currentX;
				}

				currentX += passwordAdvance;
			}

			currentIndex += run.length;
		}

		return currentX;
	}

	private function __getPasswordCharBoundaries(charIndex:Int):Rectangle {
		if (charIndex < 0 || charIndex >= length) {
			return null;
		}

		var lineIndex:Int = _textLayout.getLineIndexOfChar(charIndex, length);
		if (lineIndex == -1) {
			return null;
		}

		var line:LineBox = _textLayout.getLine(lineIndex);
		if (!__isLineVisible(line)) {
			return null;
		}

		var visibleEndIndex:Int = line.startIndex + line.visibleLength;
		if (charIndex < line.startIndex || charIndex >= visibleEndIndex) {
			return null;
		}

		var rectX:Float = __getPasswordLineXAtCharIndex(line, charIndex);
		var rectEndX:Float = __getPasswordLineXAtCharIndex(line, charIndex + 1);
		var rectWidth:Float = rectEndX - rectX;
		if (rectWidth < 0.0) {
			rectWidth = 0.0;
		}

		return new Rectangle(rectX, __getLineContentTop(line), rectWidth, __getLineContentHeight(line));
	}

	private function __isPastLastPasswordCharHitBoundary(line:LineBox, x:Float):Bool {
		if (line == null || line.visibleLength <= 0) {
			return false;
		}

		var lastVisibleCharIndex:Int = line.startIndex + line.visibleLength - 1;
		var lastCharStartX:Float = __getPasswordLineXAtCharIndex(line, lastVisibleCharIndex);
		if (x < lastCharStartX) {
			return false;
		}

		var lastCharEndX:Float = __getPasswordLineXAtCharIndex(line, lastVisibleCharIndex + 1);
		if (lastCharEndX <= lastCharStartX) {
			return true;
		}

		var hitBoundaryX:Float = LayoutRun.getNearestHitBoundaryX(lastCharStartX, lastCharEndX, _passwordChar);
		return x >= hitBoundaryX - __hitTestEpsilon;
	}

	private function __getPasswordCharIndexAtPoint(x:Float, y:Float):Int {
		if (length == 0 || !__isWithinHorizontalContentBounds(x)) {
			return -1;
		}

		var lineIndex:Int = _textLayout.getLineIndexAtPoint(x, y);
		if (lineIndex == -1) {
			return -1;
		}

		var line:LineBox = _textLayout.getLine(lineIndex);
		var lineEndX:Float = __getPasswordLineVisualEndX(line);
		if (!__isLineVisible(line) || line.visibleLength <= 0 || x < line.x || x >= lineEndX || __isPastLastPasswordCharHitBoundary(line, x)) {
			return -1;
		}

		var currentX:Float = line.x;
		var currentIndex:Int = line.startIndex;
		var visibleEndIndex:Int = line.startIndex + line.visibleLength;
		var lastVisibleCharIndex:Int = visibleEndIndex - 1;
		for (i in 0...line.runs.length) {
			var run:LayoutRun = line.runs[i];
			if (currentIndex >= visibleEndIndex) {
				break;
			}

			var runVisibleLength:Int = run.length;
			var remainingVisibleLength:Int = visibleEndIndex - currentIndex;
			if (runVisibleLength > remainingVisibleLength) {
				runVisibleLength = remainingVisibleLength;
			}

			if (runVisibleLength <= 0) {
				currentIndex += run.length;
				continue;
			}

			var passwordAdvance:Float = __getPasswordCharAdvance(run);
			for (j in 0...runVisibleLength) {
				var globalCharIndex:Int = currentIndex + j;
				var endX:Float = currentX + passwordAdvance;
				if (endX < currentX) {
					endX = currentX;
				}

				if (x < endX || globalCharIndex == lastVisibleCharIndex) {
					var hitBoundaryX:Float = LayoutRun.getNearestHitBoundaryX(currentX, endX, _passwordChar);
					return x < hitBoundaryX - __hitTestEpsilon ? globalCharIndex : globalCharIndex + 1;
				}

				currentX = endX;
			}

			currentIndex += run.length;
		}

		return -1;
	}

	private function __getFirstVisibleLineIndex():Int {
		for (i in 0..._textLayout.lineBoxes.length) {
			if (__isLineVisible(_textLayout.lineBoxes[i])) {
				return i;
			}
		}

		return -1;
	}

	private function __getLastVisibleLineIndex():Int {
		for (i in 0..._textLayout.lineBoxes.length) {
			var reverseIndex:Int = _textLayout.lineBoxes.length - 1 - i;
			if (__isLineVisible(_textLayout.lineBoxes[reverseIndex])) {
				return reverseIndex;
			}
		}

		return -1;
	}

	private function __getNearestVisibleLineIndexAtY(y:Float):Int {
		if (_textLayout.lineBoxes.length == 0) {
			return -1;
		}

		var firstVisibleLineIndex:Int = __getFirstVisibleLineIndex();
		if (firstVisibleLineIndex == -1) {
			return -1;
		}

		var firstVisibleLine:LineBox = _textLayout.lineBoxes[firstVisibleLineIndex];
		if (y <= firstVisibleLine.y) {
			return firstVisibleLineIndex;
		}

		var lastVisibleLineIndex:Int = __getLastVisibleLineIndex();
		if (lastVisibleLineIndex == -1) {
			return -1;
		}

		var lastVisibleLine:LineBox = _textLayout.lineBoxes[lastVisibleLineIndex];
		if (y >= __getLineBottom(lastVisibleLine)) {
			return lastVisibleLineIndex;
		}

		var targetLineIndex:Int = lastVisibleLineIndex;
		for (i in firstVisibleLineIndex...lastVisibleLineIndex + 1) {
			var line:LineBox = _textLayout.lineBoxes[i];
			if (!__isLineVisible(line)) {
				continue;
			}

			if (y >= line.y && y <= __getLineBottom(line)) {
				return i;
			}

			if (i < lastVisibleLineIndex) {
				var nextLine:LineBox = _textLayout.lineBoxes[i + 1];
				if (!__isLineVisible(nextLine)) {
					return i;
				}

				if (y < nextLine.y) {
					var distanceToCurrent:Float = Math.abs(y - __getLineBottom(line));
					var distanceToNext:Float = Math.abs(nextLine.y - y);
					return distanceToCurrent <= distanceToNext ? i : i + 1;
				}
			}
		}

		return targetLineIndex;
	}

	private function __getPasswordNearestCharIndexAtPoint(x:Float, y:Float):Int {
		if (length == 0 || _textLayout.lineBoxes.length == 0) {
			return 0;
		}

		var lineIndex:Int = __getNearestVisibleLineIndexAtY(y);
		if (lineIndex == -1) {
			return 0;
		}

		var line:LineBox = _textLayout.getLine(lineIndex);
		if (line == null || line.visibleLength <= 0) {
			return line != null ? line.startIndex : 0;
		}

		var visibleEndIndex:Int = line.startIndex + line.visibleLength;
		if (x <= line.x) {
			return line.startIndex;
		}

		var lineEndX:Float = __getPasswordLineVisualEndX(line);
		if (x >= lineEndX) {
			return visibleEndIndex;
		}

		var currentX:Float = line.x;
		var currentIndex:Int = line.startIndex;
		var lastVisibleCharIndex:Int = visibleEndIndex - 1;
		for (i in 0...line.runs.length) {
			var run:LayoutRun = line.runs[i];
			if (currentIndex >= visibleEndIndex) {
				break;
			}

			var runVisibleLength:Int = run.length;
			var remainingVisibleLength:Int = visibleEndIndex - currentIndex;
			if (runVisibleLength > remainingVisibleLength) {
				runVisibleLength = remainingVisibleLength;
			}

			if (runVisibleLength <= 0) {
				currentIndex += run.length;
				continue;
			}

			var passwordAdvance:Float = __getPasswordCharAdvance(run);
			for (j in 0...runVisibleLength) {
				var globalCharIndex:Int = currentIndex + j;
				var endX:Float = currentX + passwordAdvance;
				if (endX < currentX) {
					endX = currentX;
				}

				if (x <= endX || globalCharIndex == lastVisibleCharIndex) {
					var hitBoundaryX:Float = LayoutRun.getNearestHitBoundaryX(currentX, endX, _passwordChar);
					return x < hitBoundaryX - __hitTestEpsilon ? globalCharIndex : globalCharIndex + 1;
				}

				currentX = endX;
			}

			currentIndex += run.length;
		}

		return visibleEndIndex;
	}

	private function __getPasswordNearestCharIndexOnLine(line:LineBox, x:Float):Int {
		if (line == null) {
			return -1;
		}

		if (line.visibleLength <= 0) {
			return line.startIndex;
		}

		var visibleEndIndex:Int = line.startIndex + line.visibleLength;
		if (x <= line.x) {
			return line.startIndex;
		}

		var lineEndX:Float = __getPasswordLineVisualEndX(line);
		if (x >= lineEndX) {
			return visibleEndIndex;
		}

		var currentX:Float = line.x;
		var currentIndex:Int = line.startIndex;
		var lastVisibleCharIndex:Int = visibleEndIndex - 1;
		for (i in 0...line.runs.length) {
			var run:LayoutRun = line.runs[i];
			if (currentIndex >= visibleEndIndex) {
				break;
			}

			var runVisibleLength:Int = run.length;
			var remainingVisibleLength:Int = visibleEndIndex - currentIndex;
			if (runVisibleLength > remainingVisibleLength) {
				runVisibleLength = remainingVisibleLength;
			}

			if (runVisibleLength <= 0) {
				currentIndex += run.length;
				continue;
			}

			var passwordAdvance:Float = __getPasswordCharAdvance(run);
			for (j in 0...runVisibleLength) {
				var globalCharIndex:Int = currentIndex + j;
				var endX:Float = currentX + passwordAdvance;
				if (endX < currentX) {
					endX = currentX;
				}

				if (x <= endX || globalCharIndex == lastVisibleCharIndex) {
					var hitBoundaryX:Float = LayoutRun.getNearestHitBoundaryX(currentX, endX, _passwordChar);
					return x < hitBoundaryX - __hitTestEpsilon ? globalCharIndex : globalCharIndex + 1;
				}

				currentX = endX;
			}

			currentIndex += run.length;
		}

		return visibleEndIndex;
	}

	private function __getSelectionRectangles(beginIndex:Int, endIndex:Int):Array<Rectangle> {
		if (!__usesPasswordGeometry()) {
			return _textLayout.getSelectionRectangles(beginIndex, endIndex, length);
		}

		var rectangles:Array<Rectangle> = [];
		if (length == 0 || beginIndex == endIndex) {
			return rectangles;
		}

		var selectionStart:Int = beginIndex < endIndex ? beginIndex : endIndex;
		var selectionEnd:Int = beginIndex > endIndex ? beginIndex : endIndex;
		if (selectionStart < 0) {
			selectionStart = 0;
		}

		if (selectionEnd > length) {
			selectionEnd = length;
		}

		for (i in 0..._textLayout.lineBoxes.length) {
			var line:LineBox = _textLayout.lineBoxes[i];
			var visibleLength:Int = line.visibleLength;
			var selectableLength:Int = visibleLength;
			if (selectableLength == 0 && line.hasExplicitBreak) {
				selectableLength = 1;
			}
			if (!__isLineVisible(line) || selectableLength <= 0) {
				continue;
			}

			var lineSelectableStart:Int = line.startIndex;
			var lineSelectableEnd:Int = line.startIndex + selectableLength;
			if (selectionEnd <= lineSelectableStart || selectionStart >= lineSelectableEnd) {
				continue;
			}

			var rectX:Float;
			var rectEndX:Float;
			if (visibleLength == 0) {
				rectX = __getPasswordLineXAtCharIndex(line, line.startIndex);
				rectEndX = rectX + (__horizontalGutter * 2.0);
			} else {
				var rectStartIndex:Int = selectionStart > lineSelectableStart ? selectionStart : lineSelectableStart;
				var rectEndIndex:Int = selectionEnd < (line.startIndex + visibleLength) ? selectionEnd : (line.startIndex + visibleLength);
				rectX = __getPasswordLineXAtCharIndex(line, rectStartIndex);
				rectEndX = __getPasswordLineXAtCharIndex(line, rectEndIndex);
			}
			if (rectEndX > rectX) {
				rectangles.push(new Rectangle(rectX, __getLineContentTop(line), rectEndX - rectX, __getLineContentHeight(line)));
			}
		}

		return rectangles;
	}

	private function __getCaretPosition(caretIndex:Int, wrapCaretAffinity:Int):{x:Float, y:Float, height:Float} {
		if (!__usesPasswordGeometry()) {
			return _textLayout.getCaretPosition(caretIndex, wrapCaretAffinity);
		}

		if (_textLayout.lineBoxes.length == 0) {
			return {x: 0.0, y: 0.0, height: 0.0};
		}

		var lastLine:LineBox = _textLayout.lineBoxes[_textLayout.lineBoxes.length - 1];
		var totalTextLength:Int = lastLine.startIndex + lastLine.length;
		var targetIndex:Int = caretIndex;
		if (targetIndex < 0) {
			targetIndex = 0;
		} else if (targetIndex > totalTextLength) {
			targetIndex = totalTextLength;
		}

		var lineIndex:Int = _textLayout.getCaretLineIndex(targetIndex, wrapCaretAffinity);
		if (lineIndex == -1) {
			lineIndex = _textLayout.lineBoxes.length - 1;
		}

		var line:LineBox = _textLayout.getLine(lineIndex);
		if (line == null) {
			return {x: 0.0, y: 0.0, height: 0.0};
		}

		var visibleEndIndex:Int = line.startIndex + line.visibleLength;
		var clampedIndex:Int = targetIndex;
		if (clampedIndex < line.startIndex) {
			clampedIndex = line.startIndex;
		} else if (clampedIndex > visibleEndIndex) {
			clampedIndex = visibleEndIndex;
		}

		var caretFormat:RichTextFormat = _textEngine.getCaretFormatAtIndex(clampedIndex);
		var caretAscent:Float = caretFormat != null ? @:privateAccess caretFormat.__lineAscent : line.ascent;
		var caretDescent:Float = caretFormat != null ? @:privateAccess caretFormat.__lineDescent : line.descent;
		var caretHeight:Float = caretAscent + caretDescent;
		if (Math.isNaN(caretHeight) || caretHeight <= 0.0) {
			caretAscent = line.ascent;
			caretDescent = line.descent;
			caretHeight = __getLineContentHeight(line);
		}

		return {
			x: __getPasswordCaretXAtCharIndex(line, clampedIndex),
			y: line.baselineY - caretAscent,
			height: caretHeight
		};
	}

	private inline function __applyRestrict(value:String):String {
		if (value == null || value.length == 0 || _restrictValue == null) {
			return value == null ? "" : value;
		}

		if (_restrictValue.length == 0) {
			return "";
		}

		return _restrictRegexp != null ? _restrictRegexp.split(value).join("") : value;
	}

	private function __applyInputFilters(value:String, startIndex:Int, endIndex:Int):String {
		var filteredValue:String = __applyRestrict(value);
		if (_maxChars > 0) {
			var removeLength:Int = endIndex - startIndex;
			if (removeLength < 0) {
				removeLength = -removeLength;
			}

			var maxLength:Int = _maxChars - _rawText.length + removeLength;
			if (maxLength <= 0) {
				filteredValue = "";
			} else if (filteredValue.length > maxLength) {
				filteredValue = filteredValue.substr(0, maxLength);
			}
		}

		return filteredValue;
	}

	private inline function __getSelectionStartIndex():Int {
		return selectionBeginIndex < selectionEndIndex ? selectionBeginIndex : selectionEndIndex;
	}

	private inline function __getSelectionEndIndex():Int {
		return selectionBeginIndex > selectionEndIndex ? selectionBeginIndex : selectionEndIndex;
	}

	private inline function __getSelectedRawText():String {
		var startIndex:Int = __getSelectionStartIndex();
		var endIndex:Int = __getSelectionEndIndex();
		if (startIndex == endIndex) {
			return "";
		}

		return _rawText.substring(startIndex, endIndex);
	}

	private inline function __clearSelectionState():Void {
		_selectionAnchorIndex = null;
		_selectionActiveIndex = null;
	}

	private inline function __hasImeComposition():Bool {
		return _imeCompositionActive && _imeCompositionBaseStartIndex >= 0;
	}

	private inline function __clearImeCompositionState():Void {
		_imeCompositionActive = false;
		_imeCompositionBaseStartIndex = -1;
		_imeCompositionText = "";
	}

	private function __applyImeComposition(text:String, selectionStart:Int, selectionLength:Int):Void {
		__clearVerticalCaretTargetX();
		_textLayout.enableAutoScrollToCaret();
		__clearSelectionState();
		__resetSelectionClickStreak("imeComposition");

		var replacementText:String = __normalizeIncomingText(text);
		var replaceStartIndex:Int = __hasImeComposition() ? __clampRawIndex(_imeCompositionBaseStartIndex) : __getSelectionStartIndex();
		var replaceEndIndex:Int = __hasImeComposition() ? __clampRawIndex(_imeCompositionBaseStartIndex + _imeCompositionText.length) : __getSelectionEndIndex();

		__clearHtmlSource();
		_rawText = _rawText.substring(0, replaceStartIndex) + replacementText + _rawText.substring(replaceEndIndex);
		_textEngine.replace(replacementText, replaceStartIndex, replaceEndIndex);

		if (replacementText.length == 0) {
			__clearImeCompositionState();
			__setCollapsedSelection(replaceStartIndex);
			return;
		}

		var localSelectionStart:Int = selectionStart;
		if (localSelectionStart < 0) {
			localSelectionStart = 0;
		} else if (localSelectionStart > replacementText.length) {
			localSelectionStart = replacementText.length;
		}

		var localSelectionEnd:Int = localSelectionStart + selectionLength;
		if (localSelectionEnd < localSelectionStart) {
			localSelectionEnd = localSelectionStart;
		} else if (localSelectionEnd > replacementText.length) {
			localSelectionEnd = replacementText.length;
		}

		_imeCompositionActive = true;
		_imeCompositionBaseStartIndex = replaceStartIndex;
		_imeCompositionText = replacementText;
		__setCollapsedSelection(replaceStartIndex + localSelectionEnd);
	}

	private function __appendImeCompositionDecorationRects(commands:Array<TextDecorationRect>):Void {
		if (!__hasImeComposition() || _imeCompositionText.length == 0 || commands == null) {
			return;
		}

		var compositionStartIndex:Int = _imeCompositionBaseStartIndex;
		var compositionEndIndex:Int = compositionStartIndex + _imeCompositionText.length;
		var rectangles:Array<Rectangle> = __getSelectionRectangles(compositionStartIndex, compositionEndIndex);
		for (rect in rectangles) {
			if (rect == null || rect.width <= 0.0 || rect.height <= 0.0 || !__isVisualViewportRectVisible(rect.y, rect.height)) {
				continue;
			}

			var thickness:Float = Math.max(1.0, Math.min(2.0, Math.round(rect.height * 0.08)));
			var underlineY:Float = rect.y + rect.height - thickness;
			commands.push(new TextDecorationRect(rect.x, underlineY, rect.width, thickness, 0x111111, 0.9, TextDecorationLayer.OVER_TEXT));
		}
	}

	private inline function __clampSelectionStateIndex(value:Int):Int {
		return value < 0 ? 0 : (value > length ? length : value);
	}

	private inline function __setSelectionWithActiveEdge(anchorIndex:Int, activeIndex:Int):Void {
		var resolvedAnchorIndex:Int = __clampSelectionStateIndex(anchorIndex);
		var resolvedActiveIndex:Int = __clampSelectionStateIndex(activeIndex);
		_selectionAnchorIndex = resolvedAnchorIndex;
		_selectionActiveIndex = resolvedActiveIndex;
		_textEngine.setSelection(resolvedAnchorIndex, resolvedActiveIndex);
		#if (js && html5)
		if (__isHtml5DomTextBridgeActive()) {
			_html5DomTextBridge.syncFromField();
		}
		#end
	}

	private inline function __setCollapsedSelection(index:Int):Void {
		var resolvedIndex:Int = __clampSelectionStateIndex(index);
		_selectionAnchorIndex = resolvedIndex;
		_selectionActiveIndex = resolvedIndex;
		_textEngine.setSelection(resolvedIndex, resolvedIndex);
		#if (js && html5)
		if (__isHtml5DomTextBridgeActive()) {
			_html5DomTextBridge.syncFromField();
		}
		#end
	}

	private inline function __hasSelectionDrag():Bool {
		return _selectionDragCandidate || _selectionDragActive;
	}

	private inline function __canDragSelectedText():Bool {
		return _type == INPUT
			&& !_displayAsPassword
			&& __supportsUserTextInteraction()
			&& selectionBeginIndex != selectionEndIndex;
	}

	private inline function __isSelectionIndexWithinCurrentSelection(index:Int):Bool {
		var selectionStartIndex:Int = __getSelectionStartIndex();
		var selectionEndIndex:Int = __getSelectionEndIndex();
		return index >= selectionStartIndex && index <= selectionEndIndex;
	}

	private inline function __clearSelectionDragState():Void {
		_selectionDragCandidate = false;
		_selectionDragActive = false;
		_selectionDragSourceStartIndex = 0;
		_selectionDragSourceEndIndex = 0;
		_selectionDragInitialIndex = 0;
		_selectionDragTargetIndex = null;
	}

	private inline function __beginSelectionDragCandidate(selectionIndex:Int):Void {
		_selectionDragCandidate = true;
		_selectionDragActive = false;
		_selectionDragSourceStartIndex = __getSelectionStartIndex();
		_selectionDragSourceEndIndex = __getSelectionEndIndex();
		_selectionDragInitialIndex = selectionIndex;
		_selectionDragTargetIndex = null;
		_textEngine.caretDirty = true;
	}

	private function __updateSelectionDragFromLocalPoint(localPoint:Point):Bool {
		var previousScrollH:Int = _textLayout.getScrollH();
		var previousScrollV:Int = _textLayout.getScrollV();
		var previousTargetIndex:Null<Int> = _selectionDragTargetIndex;
		_deferImmediateVisualFlush = true;
		__updateMouseSelectionScroll(localPoint.x, localPoint.y);
		var nextTargetIndex:Int = _getNearestCharIndexAtLocalPoint(localPoint.x, localPoint.y);
		if (nextTargetIndex >= _selectionDragSourceStartIndex && nextTargetIndex <= _selectionDragSourceEndIndex) {
			_selectionDragTargetIndex = null;
		} else {
			_selectionDragTargetIndex = nextTargetIndex;
		}
		_deferImmediateVisualFlush = false;
		var viewportChanged:Bool = previousScrollH != _textLayout.getScrollH() || previousScrollV != _textLayout.getScrollV();
		var targetChanged:Bool = previousTargetIndex != _selectionDragTargetIndex;
		if (viewportChanged || targetChanged || _layoutDirty || _textVisualDirty || _selectionChanged() || _textEngine.caretDirty) {
			_textEngine.caretDirty = true;
			__flushVisualUpdate();
		}
		return __shouldContinueMouseSelectionAutoScroll(localPoint.x, localPoint.y);
	}

	private function __moveSelectedTextToIndex(targetIndex:Int):Bool {
		var selectionStartIndex:Int = __getSelectionStartIndex();
		var selectionEndIndex:Int = __getSelectionEndIndex();
		var resolvedTargetIndex:Int = __clampRawIndex(targetIndex);
		if (selectionStartIndex >= selectionEndIndex || (resolvedTargetIndex >= selectionStartIndex && resolvedTargetIndex <= selectionEndIndex)) {
			return false;
		}

		__clearImeCompositionState();
		__clearVerticalCaretTargetX();
		_textLayout.enableAutoScrollToCaret();
		__clearHtmlSource();
		__resetSelectionClickStreak("dragMoveText");
		_deferImmediateVisualFlush = true;
		var moved:Bool = _textEngine.moveRange(selectionStartIndex, selectionEndIndex, resolvedTargetIndex);
		_rawText = _textEngine.getText();
		_deferImmediateVisualFlush = false;
		if (!moved) {
			return false;
		}

		_selectionAnchorIndex = _textEngine.getSelectionBeginIndex();
		_selectionActiveIndex = _textEngine.getSelectionEndIndex();
		_textEngine.caretDirty = true;
		#if (js && html5)
		if (__isHtml5DomTextBridgeActive()) {
			_html5DomTextBridge.syncFromField();
		}
		#end
		if (__shouldFlushVisualUpdateImmediately()) {
			__flushVisualUpdate();
		} else {
			__scheduleVisualUpdate();
		}
		return true;
	}

	private inline function __getSelectionActiveIndex():Int {
		if (_selectionActiveIndex != null) {
			return __clampSelectionStateIndex(_selectionActiveIndex);
		}

		return _textEngine.getCaretIndex();
	}

	private inline function __getSelectionAnchorIndexForKeyboardNavigation():Int {
		if (_selectionAnchorIndex != null) {
			return __clampSelectionStateIndex(_selectionAnchorIndex);
		}

		var selectionStartIndex:Int = __getSelectionStartIndex();
		var selectionEndIndex:Int = __getSelectionEndIndex();
		var activeIndex:Int = __getSelectionActiveIndex();
		if (selectionStartIndex == selectionEndIndex) {
			return activeIndex;
		}

		return activeIndex == selectionStartIndex ? selectionEndIndex : selectionStartIndex;
	}

	private inline function __moveCaretToIndex(targetIndex:Int, extendSelection:Bool):Void {
		var resolvedTargetIndex:Int = __clampSelectionStateIndex(targetIndex);
		_textLayout.enableAutoScrollToCaret();
		if (extendSelection) {
			__setSelectionWithActiveEdge(__getSelectionAnchorIndexForKeyboardNavigation(), resolvedTargetIndex);
			return;
		}

		__setCollapsedSelection(resolvedTargetIndex);
	}

	private inline function __getPreviousCaretIndex(index:Int):Int {
		if (index <= 1) {
			return index - 1;
		}

		var low:Null<Int> = _rawText.charCodeAt(index - 1);
		var high:Null<Int> = _rawText.charCodeAt(index - 2);
		if (low != null && high != null && low >= 0xDC00 && low <= 0xDFFF && high >= 0xD800 && high <= 0xDBFF) {
			return index - 2;
		}

		return index - 1;
	}

	private inline function __getNextCaretIndex(index:Int):Int {
		if (index >= _rawText.length - 1) {
			return index + 1;
		}

		var high:Null<Int> = _rawText.charCodeAt(index);
		var low:Null<Int> = _rawText.charCodeAt(index + 1);
		if (high != null && low != null && high >= 0xD800 && high <= 0xDBFF && low >= 0xDC00 && low <= 0xDFFF) {
			return index + 2;
		}

		return index + 1;
	}

	private inline function __clearVerticalCaretTargetX():Void {
		_verticalCaretTargetX = null;
	}

	private inline function __isShortcutModifierPressed(modifier:KeyModifier):Bool {
		#if mac
		return modifier.metaKey;
		#elseif js
		return modifier.metaKey || modifier.ctrlKey;
		#else
		return modifier.ctrlKey && !modifier.altKey;
		#end
	}

	private inline function __supportsUserTextInteraction():Bool {
		return _type == INPUT || _selectable;
	}

	private inline function __acceptsPointerInteraction():Bool {
		return interactive;
	}

	private function __isEffectivelyVisibleForPointer():Bool {
		if (stage == null) {
			return false;
		}

		var current:DisplayObject = this;
		while (current != null) {
			if (!current.visible) {
				return false;
			}

			current = current.parent;
		}

		return true;
	}

	private inline function __hasActiveHtmlLinks():Bool {
		return _isHTML && _htmlHasLinks;
	}

	private function __getHtmlLinkFormatAtLocalPoint(x:Float, y:Float):Null<RichTextFormat> {
		if (!_isHTML) {
			return null;
		}

		var charIndex:Int = __getVisibleCharIndexAtPoint(x, y);
		if (charIndex < 0 || charIndex >= length) {
			return null;
		}

		var format:RichTextFormat = _textEngine.getFormatAtCharIndex(charIndex);
		if (format == null || format.url == null || format.url.length == 0) {
			return null;
		}

		return format;
	}

	private function __activateHtmlLinkFormat(format:RichTextFormat):Bool {
		if (format == null || format.url == null || format.url.length == 0) {
			return false;
		}

		if (StringTools.startsWith(format.url, "event:")) {
			dispatchEvent(new TextEvent(TextEvent.LINK, format.url.substr(6), true));
			return true;
		}

		System.openURL(format.url, format.target != null ? format.target : "_blank");
		return true;
	}

	private inline function __usesTextInteractionCursor():Bool {
		return __supportsUserTextInteraction();
	}

	private inline function __allowsMouseWheelHandling():Bool {
		return _mouseWheelEnabled;
	}

	private inline function __allowsMouseSelection():Bool {
		return _selectable;
	}

	private inline function __isTextInteractionFocused():Bool {
		return stage != null && stage.focus == this && __supportsUserTextInteraction();
	}

	private inline function __isEditableTextFocused():Bool {
		return stage != null && stage.focus == this && _type == INPUT;
	}

	private inline function __usesHtml5DomTextBridge():Bool {
		#if (js && html5)
		return _html5DomTextBridge != null;
		#else
		return false;
		#end
	}

	private inline function __activateHtml5DomTextBridge(interactive:Bool = true):Void {
		#if (js && html5)
		if (_html5DomTextBridge != null) {
			_html5DomTextBridge.activate(interactive);
		}
		#end
	}

	private inline function __isHtml5DomTextBridgeActive():Bool {
		#if (js && html5)
		return _html5DomTextBridge != null && _html5DomTextBridge.isActive();
		#else
		return false;
		#end
	}

	private inline function __deactivateHtml5DomTextBridge():Void {
		#if (js && html5)
		if (_html5DomTextBridge != null) {
			_html5DomTextBridge.deactivate();
		}
		#end
		__setSoftKeyboardActive(false);
	}

	private inline function __shouldUseSoftKeyboard():Bool {
		return _type == INPUT && needsSoftKeyboard && stage != null && __supportsUserTextInteraction();
	}

	private function __setSoftKeyboardActive(value:Bool):Void {
		if (_softKeyboardActive == value) {
			return;
		}

		_softKeyboardActive = value;
		dispatchEvent(new Event(value ? __softKeyboardActivateEventType : __softKeyboardDeactivateEventType));
	}

	private static inline function __asInputTextField(target:DisplayObject):Null<RichTextField> {
		if (!Std.isOfType(target, RichTextField)) {
			return null;
		}

		var field:RichTextField = cast target;
		return field != null && field._type == INPUT ? field : null;
	}

	private inline function __claimTextInputOwnership():Void {
		if (_type != INPUT || stage == null) {
			return;
		}
		if (__textInputOwner == this) {
			__syncTextInputRect();
			// the keyboard on the screen can have been put away since, with the field still focused
			if (stage.window != null) stage.window.showScreenKeyboard();
			return;
		}

		if (__textInputOwner != null && __textInputOwner != this) {
			__textInputOwner.__releaseTextInputOwnership();
		}

		__textInputOwner = this;
		// before input begins: Android shows its keyboard clear of the rectangle it had by then
		__syncTextInputRect();
		_textEngine.enableInput(stage);
		__syncTextInputRect();
	}

	private inline function __releaseTextInputOwnership():Void {
		if (__textInputOwner != this) {
			return;
		}

		__textInputOwner = null;
		if (stage != null) {
			_textEngine.disableInput(stage);
		}
		__setSoftKeyboardActive(false);
	}

	private inline function __getNearestCharIndexOnLine(lineIndex:Int, x:Float):Int {
		var line:LineBox = _textLayout.getLine(lineIndex);
		if (line == null) {
			return -1;
		}

		return __usesPasswordGeometry() ? __getPasswordNearestCharIndexOnLine(line, x) : _textLayout.getNearestCharIndexOnLine(lineIndex, x);
	}

	private inline function __getMouseTapCountAtStagePosition(stageX:Float, stageY:Float, button:Int):Int {
		if (stage == null) {
			return 0;
		}

		return stage.window != null ? stage.window.predictMouseTapCount(stageX, stageY, button) : 0;
	}

	private inline function __getNativeMouseClickCount():Int {
		return stage != null && stage.window != null ? stage.window.getNativeMouseClickCount() : 0;
	}

	private static inline function __resolveRawSelectionClickCount(pointerTapCount:Int, nativeClickCount:Int):Int {
		var resolvedCount:Int = nativeClickCount > 0 ? nativeClickCount : pointerTapCount;
		if (pointerTapCount > resolvedCount) {
			resolvedCount = pointerTapCount;
		}

		if (resolvedCount < 1) {
			resolvedCount = 1;
		}

		return resolvedCount > 3 ? 3 : resolvedCount;
	}

	private inline function __resetSelectionClickStreak(reason:String = "unknown"):Void {
		__debugSelectionResetCount++;
		__debugLastSelectionResetReason = reason;
		_selectionClickRawCount = 0;
		_selectionClickStreakCount = 0;
		_selectionClickWordStart = -1;
		_selectionClickWordEnd = -1;
		_selectionClickLineIndex = -1;
	}

	private inline function __syncTextInputRect():Void {
		#if lime
		if (_type != INPUT || stage == null || stage.window == null) {
			return;
		}

		#if(html5 && js)
		if (__isHtml5DomTextBridgeActive()) {
			_html5DomTextBridge.syncFromField();
		}
		#end

		var bounds:Rectangle = getBounds(stage);
		if (bounds == null) {
			return;
		}

		softKeyboardInputAreaOfInterest = bounds.clone();
		var inputRect = bounds.clone();
		#if openfl_dpi_aware
		var scale:Float = stage.window != null ? stage.window.scale : 1.0;
		if (scale != 1.0) {
			inputRect.x /= scale;
			inputRect.y /= scale;
			inputRect.width /= scale;
			inputRect.height /= scale;
		}
		#end
		stage.window.setTextInputRect(inputRect);
		#end
	}

	private inline function __isShortcutModifierPressedForKeyboardEvent(event:KeyboardEvent):Bool {
		#if mac
		return event.commandKey;
		#elseif js
		return event.commandKey || event.ctrlKey;
		#else
		return event.ctrlKey && !event.altKey;
		#end
	}

	private function __getIdentifierRangeAtIndex(charIndex:Int, lineSelection:Bool):{ start:Int, end:Int } {
		return gx.text._internal.TextSelection.range(_textEngine.getText(), charIndex, lineSelection);
	}

	private inline function __beginIdentifierSelection(charIndex:Int, lineSelection:Bool):Void {
		_mouseLineSelection = lineSelection;
		_mouseWordSelection = !lineSelection;
		_specialSelectionInitialIndex = charIndex;
		var selectionRange = __getIdentifierRangeAtIndex(charIndex, lineSelection);
		_mouseSelectionAnchorIndex = selectionRange.start;
		__setSelectionWithActiveEdge(selectionRange.start, selectionRange.end);
	}

	private function __updateIdentifierSelectionFromLocalPoint(localPoint:Point):Bool {
		var previousScrollH:Int = _textLayout.getScrollH();
		var previousScrollV:Int = _textLayout.getScrollV();
		var previousSelectionBeginIndex:Int = selectionBeginIndex;
		var previousSelectionEndIndex:Int = selectionEndIndex;
		_deferImmediateVisualFlush = true;
		__updateMouseSelectionScroll(localPoint.x, localPoint.y);
		var lineSelection:Bool = _mouseLineSelection;
		var currentIndex:Int = _getNearestCharIndexAtLocalPoint(localPoint.x, localPoint.y);
		var anchorRange = __getIdentifierRangeAtIndex(_specialSelectionInitialIndex, lineSelection);
		var currentRange = __getIdentifierRangeAtIndex(currentIndex, lineSelection);
		if (currentRange.start < anchorRange.start) {
			__setSelectionWithActiveEdge(anchorRange.end, currentRange.start);
		} else {
			__setSelectionWithActiveEdge(anchorRange.start, currentRange.end);
		}
		_deferImmediateVisualFlush = false;
		var viewportChanged:Bool = previousScrollH != _textLayout.getScrollH() || previousScrollV != _textLayout.getScrollV();
		var selectionChanged:Bool = previousSelectionBeginIndex != selectionBeginIndex || previousSelectionEndIndex != selectionEndIndex;
		if (viewportChanged || selectionChanged || _layoutDirty || _textVisualDirty || _selectionChanged() || _textEngine.caretDirty) {
			__flushVisualUpdate();
		}
		return __shouldContinueMouseSelectionAutoScroll(localPoint.x, localPoint.y);
	}

	private function __resolveSelectionClickLineIndex(selectionIndex:Int, localPoint:Point):Int {
		var lineIndex:Int = _textLayout.getLineIndexAtPoint(localPoint.x, localPoint.y);
		if (lineIndex >= 0 || length <= 0) {
			return lineIndex;
		}

		var fallbackIndex:Int = selectionIndex;
		if (fallbackIndex < 0) {
			fallbackIndex = 0;
		} else if (fallbackIndex >= length) {
			fallbackIndex = length - 1;
		}

		return _textLayout.getLineIndexOfChar(fallbackIndex, length);
	}

	private function __resolveSelectionClickCount(rawClickCount:Int, selectionIndex:Int, localPoint:Point):Int {
		var wordRange = __getIdentifierRangeAtIndex(selectionIndex, false);
		var lineIndex:Int = __resolveSelectionClickLineIndex(selectionIndex, localPoint);
		var previousRawCount:Int = _selectionClickRawCount;
		var previousStreakCount:Int = _selectionClickStreakCount;
		var previousWordStart:Int = _selectionClickWordStart;
		var previousWordEnd:Int = _selectionClickWordEnd;
		var previousLineIndex:Int = _selectionClickLineIndex;
		var rawProgressed:Bool = rawClickCount == previousRawCount + 1;
		var hadStreak:Bool = previousStreakCount > 0;
		var wordMatched:Bool = wordRange.start == previousWordStart && wordRange.end == previousWordEnd;
		var lineMatched:Bool = lineIndex == previousLineIndex;
		var continuesStreak:Bool = rawClickCount > 1
			&& rawProgressed
			&& hadStreak
			&& wordMatched
			&& lineMatched;

		__debugPreviousSelectionClickRawCount = previousRawCount;
		__debugPreviousSelectionClickStreakCount = previousStreakCount;
		__debugPreviousSelectionWordStart = previousWordStart;
		__debugPreviousSelectionWordEnd = previousWordEnd;
		__debugPreviousSelectionLineIndex = previousLineIndex;
		__debugSelectionRawProgressed = rawProgressed;
		__debugSelectionHadStreak = hadStreak;
		__debugSelectionWordMatched = wordMatched;
		__debugSelectionLineMatched = lineMatched;

		_selectionClickRawCount = rawClickCount;
		_selectionClickWordStart = wordRange.start;
		_selectionClickWordEnd = wordRange.end;
		_selectionClickLineIndex = lineIndex;
		_selectionClickStreakCount = continuesStreak ? _selectionClickStreakCount + 1 : 1;
		return _selectionClickStreakCount;
	}

	private inline function __getApiCharBoundaries(charIndex:Int):Rectangle {
		return __applyAutoSizeOffsetToRect(_textLayout.getCharBoundaries(charIndex, length));
	}

	private function __getAutoSizeHiddenLeadingCharCount():Int {
		if (_autoSizeContentOffsetX >= -0.0001) {
			return 0;
		}

		var hiddenCount:Int = 0;
		for (charIndex in 0...length) {
			var rect:Rectangle = _textLayout.getCharBoundaries(charIndex, length);
			if (rect == null) {
				break;
			}

			if ((rect.x + _autoSizeContentOffsetX + rect.width) <= __hitTestEpsilon) {
				hiddenCount++;
				continue;
			}

			break;
		}

		return hiddenCount;
	}

	private function __getAutoSizeOverflowHitAtPoint(x:Float, y:Float):Null<{ charIndex:Int, lineIndex:Int }> {
		var hiddenLeadingCharCount:Int = __getAutoSizeHiddenLeadingCharCount();
		if (hiddenLeadingCharCount <= 0) {
			return null;
		}

		for (charIndex in 0...length) {
			var rect:Rectangle = __getApiCharBoundaries(charIndex);
			if (rect == null || y < rect.y || y > rect.y + rect.height || x < rect.x || x >= rect.x + rect.width) {
				continue;
			}

			var resolvedIndex:Int = charIndex - hiddenLeadingCharCount;
			var isClippedLeadingRect:Bool = rect.x < __hitTestEpsilon;
			var handoffX:Float = isClippedLeadingRect
				? rect.x + (rect.width * 0.5)
				: rect.x + 0.5;
			if ((isClippedLeadingRect && x < handoffX - __hitTestEpsilon)
				|| (!isClippedLeadingRect && x < handoffX + __hitTestEpsilon)) {
				resolvedIndex -= 1;
			}

			if (resolvedIndex < 0) {
				return { charIndex: -1, lineIndex: -1 };
			}

			return {
				charIndex: resolvedIndex,
				lineIndex: _textLayout.getLineIndexOfChar(charIndex, length)
			};
		}

		return null;
	}

	private static inline function __isTrailingWrapWhitespaceChar(value:String):Bool {
		return value == " " || value == "\t";
	}

	private function __getTrailingWrapWhitespaceGutterHit(x:Float, y:Float):Null<{ charIndex:Int, lineIndex:Int }> {
		var gutterStartX:Float = width - __horizontalGutter - 1.0;
		var gutterEndX:Float = width - __horizontalGutter;
		if (length == 0 || x < gutterStartX || x >= gutterEndX) {
			return null;
		}

		var value:String = _textEngine.getText();
		if (value == null || value.length == 0) {
			return null;
		}

		for (lineIndex in 0..._textLayout.lineBoxes.length) {
			var line:LineBox = _textLayout.lineBoxes[lineIndex];
			if (!__isLineVisible(line) || line.visibleLength <= 0 || y < line.y || y > __getLineBottom(line)) {
				continue;
			}

			if (line.align != CENTER && line.align != RIGHT) {
				continue;
			}

			var lastVisibleCharIndex:Int = line.startIndex + line.visibleLength - 1;
			if (lastVisibleCharIndex < 0 || lastVisibleCharIndex >= value.length) {
				continue;
			}

			if (!__isTrailingWrapWhitespaceChar(value.charAt(lastVisibleCharIndex))) {
				continue;
			}

			if (lastVisibleCharIndex + 1 >= length || _textLayout.getLineIndexOfChar(lastVisibleCharIndex + 1, length) == lineIndex) {
				continue;
			}

			var rect:Rectangle = __getApiCharBoundaries(lastVisibleCharIndex);
			if (rect == null || x < rect.x || x >= rect.x + rect.width || y < rect.y || y > rect.y + rect.height) {
				continue;
			}

			var handoffX:Float = rect.x + (rect.width * 0.5);
			// AIR will still hand the left half of a centered/right-aligned soft
			// wrapped trailing whitespace slot to the line, even though that slot
			// spills into the final clipped gutter pixel.
			if (x >= handoffX - __hitTestEpsilon) {
				continue;
			}

			return {
				charIndex: lastVisibleCharIndex,
				lineIndex: lineIndex
			};
		}

		return null;
	}

	private function __isSuppressedStyledTrailingWrapWhitespaceHit(x:Float, y:Float, logicalCharIndex:Int):Bool {
		if (logicalCharIndex < 0 || logicalCharIndex >= length) {
			return false;
		}

		var value:String = _textEngine.getText();
		if (value == null || logicalCharIndex >= value.length || !__isTrailingWrapWhitespaceChar(value.charAt(logicalCharIndex))) {
			return false;
		}

		var lineIndex:Int = _textLayout.getLineIndexOfChar(logicalCharIndex, length);
		if (lineIndex < 0 || lineIndex >= _textLayout.lineBoxes.length) {
			return false;
		}

		var line:LineBox = _textLayout.getLine(lineIndex);
		if (line == null || line.align == TextAlign.LEFT) {
			return false;
		}

		if (logicalCharIndex + 1 >= length || _textLayout.getLineIndexOfChar(logicalCharIndex + 1, length) == lineIndex) {
			return false;
		}

		var rect:Rectangle = __getApiCharBoundaries(logicalCharIndex);
		if (rect == null || x < rect.x || x >= rect.x + rect.width || y < rect.y || y > rect.y + rect.height) {
			return false;
		}

		var leftNoHitBoundaryX:Float = rect.x + Math.min(rect.width * 0.25, 0.6);
		if (x >= leftNoHitBoundaryX) {
			return false;
		}

		var trailingFormat:RichTextFormat = _textEngine.getTextFormatRange(logicalCharIndex, logicalCharIndex + 1);
		var trailingFont:String = __normalizeQueryableFontName(trailingFormat != null ? trailingFormat.font : null);
		if (trailingFont == null) {
			trailingFont = "";
		}
		return trailingFont.indexOf("Bold") != -1 || trailingFont.indexOf("Italic") != -1;
	}

	private function __isSuppressedStyledTrailingWrapWhitespaceLineHit(x:Float, y:Float, lineIndex:Int):Bool {
		if (lineIndex < 0 || lineIndex >= _textLayout.lineBoxes.length) {
			return false;
		}

		var line:LineBox = _textLayout.getLine(lineIndex);
		if (line == null) {
			return false;
		}

		var candidateCharIndex:Int = line.startIndex;
		while (candidateCharIndex + 1 < length && _textLayout.getLineIndexOfChar(candidateCharIndex + 1, length) == lineIndex) {
			candidateCharIndex++;
		}
		var result:Bool = __isSuppressedStyledTrailingWrapWhitespaceHit(x, y, candidateCharIndex);
		return result;
	}

	private function __getUniformRangeFont(beginIndex:Int, endIndex:Int):String {
		var value:String = _textEngine.getText();
		if (value == null || beginIndex < 0 || endIndex > value.length || beginIndex >= endIndex) {
			return null;
		}

		var uniformFont:String = null;
		for (i in beginIndex...endIndex) {
			var charValue:String = value.charAt(i);
			if (charValue == "\r" || charValue == "\n") {
				continue;
			}

			var format:RichTextFormat = _textEngine.getTextFormatRange(i, i + 1);
			var fontName:String = __normalizeQueryableFontName(format != null ? format.font : null);
			if (fontName == null || fontName.length == 0) {
				continue;
			}

			if (uniformFont == null) {
				uniformFont = fontName;
				continue;
			}

			if (uniformFont != fontName) {
				return null;
			}
		}

		return uniformFont;
	}

	private function __normalizeQueryableFontName(fontName:String):String {
		if (fontName == null || fontName.length == 0) {
			return null;
		}

		if (Assets.exists(fontName, AssetType.FONT)) {
			var assetFont = Assets.getFont(fontName);
			if (assetFont != null && assetFont.name != null && assetFont.name.length > 0) {
				return assetFont.name;
			}
		}

		return fontName;
	}

	private function __getApiCharIndexAtPoint(x:Float, y:Float):Int {
		var overflowHit = __getAutoSizeOverflowHitAtPoint(x, y);
		if (overflowHit != null) {
			return overflowHit.charIndex;
		}

		var renderedCharIndex:Int = __getRenderedCharIndexAtPoint(x, y);
		var hiddenLeadingCharCount:Int = __getAutoSizeHiddenLeadingCharCount();
		if (renderedCharIndex != -1 && hiddenLeadingCharCount > 0) {
			var compressedIndex:Int = renderedCharIndex - hiddenLeadingCharCount;
			if (compressedIndex >= 0) {
				return compressedIndex;
			}
		}

		var logicalCharIndex:Int = _textLayout.getCharIndexAtPoint(x, y, length);
		if (logicalCharIndex != -1 && __isSuppressedStyledTrailingWrapWhitespaceHit(x, y, logicalCharIndex)) {
			return -1;
		}
		if (logicalCharIndex == -1) {
			var trailingWhitespaceHit = __getTrailingWrapWhitespaceGutterHit(x, y);
			return trailingWhitespaceHit != null ? trailingWhitespaceHit.charIndex : -1;
		}

		if (renderedCharIndex == logicalCharIndex) {
			return logicalCharIndex;
		}

		var nextCharIndex:Int = logicalCharIndex + 1;
		if (nextCharIndex >= length || !__logicalCharCanOwnVisibleInk(logicalCharIndex) || !__logicalCharCanOwnVisibleInk(nextCharIndex)) {
			return logicalCharIndex;
		}

		// AIR gives the next visible glyph ownership slightly before a logical seam
		// when that next glyph's horizontal ink has already begun on the same line.
		if (renderedCharIndex == nextCharIndex) {
			return nextCharIndex;
		}

		if (_textLayout.getLineIndexOfChar(nextCharIndex, length) == _textLayout.getLineIndexOfChar(logicalCharIndex, length)) {
			var nextInkRect:Null<Rectangle> = __getRenderedCharInkRect(nextCharIndex);
			if (nextInkRect != null && x >= nextInkRect.x - 0.25 && x < nextInkRect.x + nextInkRect.width) {
				return nextCharIndex;
			}
		}

		return logicalCharIndex;
	}

	private inline function __logicalCharCanOwnVisibleInk(charIndex:Int):Bool {
		if (charIndex < 0 || charIndex >= length) {
			return false;
		}

		var value:String = _textEngine.getText();
		if (value == null || charIndex >= value.length) {
			return false;
		}

		switch (value.charCodeAt(charIndex)) {
			case 9, 10, 13, 32:
				return false;
			default:
				return true;
		}
	}

	private inline function __getVisibleCharBoundaries(charIndex:Int):Rectangle {
		return __usesPasswordGeometry() ? __getPasswordCharBoundaries(charIndex) : _textLayout.getCharBoundaries(charIndex, length);
	}

	private inline function __getVisibleCharIndexAtPoint(x:Float, y:Float):Int {
		if (__usesPasswordGeometry()) {
			return __getPasswordCharIndexAtPoint(x, y);
		}

		var renderedCharIndex:Int = __getVisualRenderedCharIndexAtPoint(x, y);
		if (renderedCharIndex != -1) {
			return renderedCharIndex;
		}

		return _textLayout.getCharIndexAtPoint(x, y, length);
	}

	private inline function __getCaretViewportXOverride():Null<Float> {
		return __usesPasswordGeometry() ? __getCaretPosition(caretIndex, _textEngine.getWrapCaretAffinity()).x : null;
	}

	private function __replaceTextInternal(value:String, startIndex:Int, endIndex:Int, applyInputFilters:Bool):Void {
		__clearVerticalCaretTargetX();
		_textLayout.enableAutoScrollToCaret();
		__clearSelectionState();
		__resetSelectionClickStreak("replaceText");
		var replacementText:String = __normalizeIncomingText(value);
		var replaceStartIndex:Int = __clampRawIndex(startIndex);
		var replaceEndIndex:Int = __clampRawIndex(endIndex);
		if (replaceEndIndex < replaceStartIndex) {
			var swapIndex:Int = replaceStartIndex;
			replaceStartIndex = replaceEndIndex;
			replaceEndIndex = swapIndex;
		}

		if (applyInputFilters) {
			replacementText = __applyInputFilters(replacementText, replaceStartIndex, replaceEndIndex);
		}

		if (replaceStartIndex == replaceEndIndex && replacementText.length == 0) {
			return;
		}

		__clearHtmlSource();
		_rawText = _rawText.substring(0, replaceStartIndex) + replacementText + _rawText.substring(replaceEndIndex);
		_textEngine.replace(replacementText, replaceStartIndex, replaceEndIndex);
	}

	private inline function __isTextCompositionActive():Bool {
		return __hasImeComposition();
	}

	private function __handleTextEngineTextEdit(text:String, start:Int, length:Int):Bool {
		// Typing can begin before the mouse-up for the focus click arrives. Once
		// text changes, selection tracking against that click must not select it.
		if (_isMouseSelecting) _endMouseSelection();
		__debugTextEditEventCount++;
		__debugLastTextEditText = text == null ? "null" : text;
		__debugLastTextEditStart = start;
		__debugLastTextEditLength = length;
		var resolvedText = text == null ? "" : text;
		if (!__hasImeComposition() && resolvedText.length == 0 && length == 0) {
			return true;
		}
		__applyImeComposition(text, start, length);
		return true;
	}

	private function __handleTextEngineTextInput(text:String):Bool {
		if (_isMouseSelecting) _endMouseSelection();
		__debugTextInputEventCount++;
		__debugLastTextInputText = text == null ? "null" : text;
		if (__hasImeComposition()) {
			var compositionStartIndex:Int = _imeCompositionBaseStartIndex;
			var compositionEndIndex:Int = compositionStartIndex + _imeCompositionText.length;
			__clearImeCompositionState();
			__replaceTextInternal(text, compositionStartIndex, compositionEndIndex, true);
			return true;
		}

		__replaceTextInternal(text, selectionBeginIndex, selectionEndIndex, true);
		return true;
	}

	private function __handleTextEngineBackspace():Bool {
		if (selectionBeginIndex != selectionEndIndex) {
			__replaceTextInternal("", selectionBeginIndex, selectionEndIndex, true);
		} else if (caretIndex > 0) {
			__replaceTextInternal("", __getPreviousCaretIndex(caretIndex), caretIndex, true);
		}

		return true;
	}

	private function __handleTextEngineDeleteForward():Bool {
		if (selectionBeginIndex != selectionEndIndex) {
			__replaceTextInternal("", selectionBeginIndex, selectionEndIndex, true);
		} else if (caretIndex < length) {
			__replaceTextInternal("", caretIndex, __getNextCaretIndex(caretIndex), true);
		}

		return true;
	}

	private function __handleTextEngineReturnKey():Bool {
		if (!_textLayout.multiline) {
			return true;
		}

		__replaceTextInternal("\n", selectionBeginIndex, selectionEndIndex, true);
		return true;
	}

	private function __handleTextEngineCopy():Bool {
		if (_displayAsPassword) {
			return true;
		}

		var selectedText:String = __getSelectedRawText();
		if (selectedText.length > 0) {
			Clipboard.text = __toPublicText(selectedText);
		}

		return true;
	}

	private function __handleTextEngineCut():Bool {
		if (_displayAsPassword) {
			return true;
		}

		var startIndex:Int = __getSelectionStartIndex();
		var endIndex:Int = __getSelectionEndIndex();
		if (startIndex == endIndex) {
			return true;
		}

		Clipboard.text = __toPublicText(_rawText.substring(startIndex, endIndex));
		__replaceTextInternal("", startIndex, endIndex, true);
		return true;
	}

	private function __handleTextEnginePaste():Bool {
		var clipboardText:String = Clipboard.text;
		if (clipboardText == null) {
			return true;
		}

		__pasteText(clipboardText);
		return true;
	}

	/**
		Pastes `text` over the selection. A single-line field takes it as one line, each line break a space, as it
		takes no line break from the keyboard (`__handleTextEngineReturnKey`).
	**/
	private function __pasteText(text:String):Void {
		if (!_textLayout.multiline) {
			for (lineBreak in ["\r\n", "\r", "\n", "\u2028", "\u2029"]) {
				text = text.split(lineBreak).join(" ");
			}
		}

		__replaceTextInternal(text, __getSelectionStartIndex(), __getSelectionEndIndex(), true);
	}

	private inline function __supportsDesktopTextContextMenu():Bool {
		return __supportsDesktopTextContextMenuTarget() && __supportsUserTextInteraction();
	}

	private inline function __canCopySelection():Bool {
		return !_displayAsPassword && __getSelectionStartIndex() != __getSelectionEndIndex();
	}

	private inline function __canCutSelection():Bool {
		return _type == INPUT && !_displayAsPassword && __getSelectionStartIndex() != __getSelectionEndIndex();
	}

	private inline function __canPasteClipboard():Bool {
		if (_type != INPUT) {
			return false;
		}

		var clipboardText:String = Clipboard.text;
		return clipboardText != null && clipboardText.length > 0;
	}

	private inline function __canDeleteSelection():Bool {
		return _type == INPUT && __getSelectionStartIndex() != __getSelectionEndIndex();
	}

	private inline function __canSelectAllText():Bool {
		return length > 0 && __supportsUserTextInteraction();
	}

	private function __handleTextEngineSelectAll():Bool {
		if (!__canSelectAllText()) {
			return true;
		}

		__resetSelectionClickStreak("selectAll");
		setSelection(0, length);
		return true;
	}

	private function __buildDesktopContextMenuActions():Array<TextContextMenuAction> {
		var actions = new Array<TextContextMenuAction>();
		actions.push(new TextContextMenuAction("copy", "Copy", __canCopySelection()));
		if (_type == INPUT) {
			actions.push(new TextContextMenuAction("cut", "Cut", __canCutSelection()));
			actions.push(new TextContextMenuAction("paste", "Paste", __canPasteClipboard()));
			actions.push(new TextContextMenuAction("delete", "Delete", __canDeleteSelection()));
		}
		actions.push(new TextContextMenuAction("selectAll", "Select All", __canSelectAllText(), true));
		return actions;
	}

	private function __showDesktopTextContextMenu(stageX:Float, stageY:Float):Void {
		if (stage == null || !gx.ui.ContextMenu.enabledFor(this)) {
			return;
		}

		var actions:Array<TextContextMenuAction> = __buildDesktopContextMenuActions();
		var snapshot = _rawText;
		var point = _getLocalGlobalPosition(stageX, stageY, _scratchSecondaryLocalPoint);
		var originalItems = [for (action in actions) {
			var item = new gx.text.events.LinkContextMenuEvent.LinkContextMenuItem(action.id, action.label, () -> __handleDesktopTextContextMenuAction(action.id));
			item.enabled = action.enabled; item.separatorBefore = action.separatorBefore; item;
		}];
		var contextEvent = new gx.text.events.TextContextMenuEvent(_getNearestCharIndexAtLocalPoint(point.x, point.y), originalItems.copy());
		dispatchEvent(contextEvent);
		if (contextEvent.defaultPrevented) return;
		if (_linkContextMenu == null) _linkContextMenu = new LinkContextMenu();
		gx.ui.ContextMenu.showFor(this, stageX, stageY, contextEvent.items,
			() -> stage != null && __isEffectivelyVisibleForPointer() && _rawText == snapshot, _linkContextMenu);
	}

	private function __handleDesktopTextContextMenuAction(actionId:String):Void {
		switch (actionId) {
			case "copy":
				__handleTextEngineCopy();
			case "cut":
				__handleTextEngineCut();
			case "paste":
				if (_type == INPUT) {
					__claimTextInputOwnership();
				}
				__handleTextEnginePaste();
			case "delete":
				if (__canDeleteSelection()) {
					__handleTextEngineDeleteForward();
				}
			case "selectAll":
				__handleTextEngineSelectAll();
			default:
		}

		if (__shouldFlushVisualUpdateImmediately()) {
			__flushVisualUpdate();
		} else {
			__scheduleVisualUpdate();
		}
	}

	private inline function __invalidateLayout(startIndex:Int = 0, reuseOldStartIndex:Int = -1, reuseNewStartIndex:Int = -1, changeStartIndex:Int = -1):Void {
		if (!_layoutDirty || startIndex < _layoutDirtyStartIndex) {
			_layoutDirtyStartIndex = startIndex;
			_layoutReuseOldStartIndex = reuseOldStartIndex;
			_layoutReuseNewStartIndex = reuseNewStartIndex;
		} else if (startIndex == _layoutDirtyStartIndex && reuseOldStartIndex >= 0 && reuseNewStartIndex >= 0) {
			_layoutReuseOldStartIndex = reuseOldStartIndex;
			_layoutReuseNewStartIndex = reuseNewStartIndex;
		}

		if (changeStartIndex < 0) {
			changeStartIndex = startIndex;
		}

		if (!_layoutDirty || changeStartIndex < _layoutChangeStartIndex) {
			_layoutChangeStartIndex = changeStartIndex;
		}

		_layoutDirty = true;
		_textVisualDirty = true;
		__setRenderDirty();
	}

	@:allow(gx.text.TextField)
	private function __invalidateForTextRasterProfileChange():Void {
		_textEngine.setShapingSettings(__getEffectiveShapingSettings());
		__invalidateLayout(0);
		_textEngine.caretDirty = true;
		__scheduleVisualUpdate();
	}

	private inline function __ensureLayout():Void {
		if (_layoutDirty) {
			_textLayout.setLineWidth(__layoutWidth);
			_textLayout.setFieldHeight(__layoutHeight);
			_textLayout.layout(_layoutDirtyStartIndex, _layoutReuseOldStartIndex, _layoutReuseNewStartIndex, _layoutChangeStartIndex);
			__applyAutoSizeLayoutGeometry();
			_layoutDirty = false;
			_layoutDirtyStartIndex = 0;
			_layoutChangeStartIndex = 0;
			_layoutReuseOldStartIndex = -1;
			_layoutReuseNewStartIndex = -1;
		}
	}

	private inline function __syncLayoutViewport():Void {
		__ensureLayout();
		if (_textLayout.syncViewport(true, caretIndex, _textEngine.getWrapCaretAffinity(), __getCaretViewportXOverride())) {
			_textVisualDirty = true;
		}
	}

	private inline function __commitViewportScrollChange(previousScrollH:Int, previousScrollV:Int):Void {
		var viewportChanged:Bool = _textLayout.syncViewport(true, caretIndex, _textEngine.getWrapCaretAffinity(), __getCaretViewportXOverride());
		var nextScrollH:Int = _textLayout.getScrollH();
		var nextScrollV:Int = _textLayout.getScrollV();
		if (viewportChanged || nextScrollH != previousScrollH || nextScrollV != previousScrollV) {
			_textVisualDirty = true;
			_textEngine.caretDirty = true;
			if (__shouldFlushVisualUpdateImmediately()) {
				__flushVisualUpdate();
			} else {
				__scheduleVisualUpdate();
			}
			__setRenderDirty();
		}
	}

	private inline function __getEffectiveLayoutAntiAliasType():AntiAliasType {
		return _antiAliasType;
	}

	private inline function __getEffectiveShapingSettings():TextShapingSettings {
		var settings:TextShapingSettings = new TextShapingSettings(__getEffectiveLayoutAntiAliasType(), _sharpness, _thickness);
		if (_extensions != null && _extensions.semantic != null) {
			settings = _extensions.semantic.applyShapingSettings(settings);
		}
		return settings;
	}

	private inline function __usesCompiledFontMetrics():Bool {
		return _embedFonts
			&& _useCompiledFontMetrics
			&& _textEngine != null
			&& _textEngine.usesCompiledFontMetricsSource();
	}

	private function __scheduleVisualUpdate():Void {
		if (_renderQueued || stage == null) {
			return;
		}

		__debugVisualScheduleCount++;
		_renderQueued = true;
		removeEventListener(Event.ENTER_FRAME, this_onEnterFrame);
		addEventListener(Event.ENTER_FRAME, this_onEnterFrame);
	}

	private function __cancelVisualUpdate():Void {
		if (!_renderQueued) {
			removeEventListener(Event.ENTER_FRAME, this_onEnterFrame);
			return;
		}

		_renderQueued = false;
		removeEventListener(Event.ENTER_FRAME, this_onEnterFrame);
	}

	private inline function __shouldFlushVisualUpdateImmediately():Bool {
		return __isTextInteractionFocused() && !_deferImmediateVisualFlush;
	}

	// Glyphs follow where the field lands on the device (TilemapTextRenderer.setDevicePlacement).
	override private function __onRenderTransform(world:Null<gx.math.Matrix>):Void {
		if (_tilemapTextRenderer != null && _tilemapTextRenderer.setDevicePlacement(world)) {
			_textVisualDirty = true;
			__flushVisualUpdate();
		}
	}

	private inline function __flushVisualUpdate():Void {
		__debugVisualFlushCount++;
		__cancelVisualUpdate();
		// Caret navigation can scroll the viewport without changing the text.
		// Resolve that before choosing between a glyph redraw and a caret-only update.
		__syncLayoutViewport();

		var forceCaretUpdate:Bool = false;
		if (_layoutDirty || _textVisualDirty) {
			_update();
			forceCaretUpdate = true;
			if (__isEditableTextFocused()) {
				__syncTextInputRect();
			}
		} else if (_selectionChanged()) {
			_updateSelectionVisuals();
			forceCaretUpdate = true;
		}

		_updateCaretVisual(forceCaretUpdate);
		__setRenderDirty();
	}

	private inline function __useTextCursor():Bool {
		return __usesTextInteractionCursor();
	}

	private inline function __shouldUseGraphaxeMouseInteractionListeners():Bool {
		return __acceptsPointerInteraction() && (__supportsUserTextInteraction() || __allowsMouseWheelHandling() || __hasActiveHtmlLinks());
	}

	private function __attachWindowLifecycleListeners():Void {
		if (!__hasStageWindow()) {
			return;
		}

		stage.window.removeEventListener(Event.DEACTIVATE, window_onDeactivateEvent);
		stage.window.addEventListener(Event.DEACTIVATE, window_onDeactivateEvent);
	}

	private function __detachWindowLifecycleListeners():Void {
		if (!__hasStageWindow()) {
			return;
		}

		stage.window.removeEventListener(Event.DEACTIVATE, window_onDeactivateEvent);
	}

	private function __attachGraphaxeMouseInteractionListeners():Void {
		removeEventListener(KeyboardEvent.KEY_DOWN, this_onKeyDown);
		removeEventListener(MouseEvent.RIGHT_CLICK, onContextMenu);
		removeEventListener(MouseEvent.MOUSE_DOWN, this_onMouseDown);

		removeEventListener(MouseEvent.MOUSE_OVER, this_onMouseMove);
		removeEventListener(MouseEvent.MOUSE_MOVE, this_onMouseMove);
		removeEventListener(MouseEvent.MOUSE_OUT, this_onMouseOut);
		removeEventListener(MouseEvent.MOUSE_WHEEL, this_onMouseWheel);
		addEventListener(KeyboardEvent.KEY_DOWN, this_onKeyDown);
		addEventListener(MouseEvent.RIGHT_CLICK, onContextMenu);
		addEventListener(MouseEvent.MOUSE_DOWN, this_onMouseDown);

		addEventListener(MouseEvent.MOUSE_OVER, this_onMouseMove);
		addEventListener(MouseEvent.MOUSE_MOVE, this_onMouseMove);
		addEventListener(MouseEvent.MOUSE_OUT, this_onMouseOut);
		addEventListener(MouseEvent.MOUSE_WHEEL, this_onMouseWheel);
		if (stage != null) {
			stage.removeEventListener(MouseEvent.MOUSE_MOVE, stage_onMouseMove);
			stage.removeEventListener(MouseEvent.MOUSE_UP, stage_onMouseUp);
			stage.addEventListener(MouseEvent.MOUSE_MOVE, stage_onMouseMove);
			stage.addEventListener(MouseEvent.MOUSE_UP, stage_onMouseUp);
		}
	}

	private function __detachGraphaxeMouseInteractionListeners():Void {
		removeEventListener(KeyboardEvent.KEY_DOWN, this_onKeyDown);
		removeEventListener(MouseEvent.RIGHT_CLICK, onContextMenu);
		removeEventListener(MouseEvent.MOUSE_DOWN, this_onMouseDown);

		removeEventListener(MouseEvent.MOUSE_OVER, this_onMouseMove);
		removeEventListener(MouseEvent.MOUSE_MOVE, this_onMouseMove);
		removeEventListener(MouseEvent.MOUSE_OUT, this_onMouseOut);
		removeEventListener(MouseEvent.MOUSE_WHEEL, this_onMouseWheel);
		if (stage != null) {
			stage.removeEventListener(MouseEvent.MOUSE_MOVE, stage_onMouseMove);
			stage.removeEventListener(MouseEvent.MOUSE_UP, stage_onMouseUp);
		}
	}

	private function __syncMouseInteractionListeners():Void {
		__detachGraphaxeMouseInteractionListeners();
		if (__shouldUseGraphaxeMouseInteractionListeners()) {
			__attachGraphaxeMouseInteractionListeners();
		} else {
			_endMouseSelection();
			_isHoveringWindow = false;
			__releaseCursor();
		}
	}

	private inline function __setTextCursor():Void {
		cursor = CursorStyle.TEXT;
	}

	private inline function __setLinkCursor():Void {
		cursor = CursorStyle.POINTER;
	}

	private inline function __resetCursor():Void {
		cursor = CursorStyle.INHERIT;
	}

	private inline function __claimCursor():Void {
		if (__cursorOwner != this || _cursorIsHtmlLink) {
			__cursorOwner = this;
			_cursorIsHtmlLink = false;
			__setTextCursor();
		}
	}

	private inline function __claimLinkCursor():Void {
		if (__cursorOwner != this || !_cursorIsHtmlLink) {
			__cursorOwner = this;
			_cursorIsHtmlLink = true;
			__setLinkCursor();
		}
	}

	private inline function __releaseCursor():Void {
		if (__cursorOwner == this) {
			__cursorOwner = null;
			_cursorIsHtmlLink = false;
			__resetCursor();
		}
	}

	private function __syncHoverCursor():Void {
		if (!__acceptsPointerInteraction()) {
			_isHoveringHtmlLink = false;
			_isHoveringWindow = false;
			if (__cursorOwner == this) {
				__releaseCursor();
			}
			return;
		}

		if (!__isEffectivelyVisibleForPointer()) {
			_isHoveringHtmlLink = false;
			_isHoveringWindow = false;
			if (__cursorOwner == this) {
				__releaseCursor();
			}
			return;
		}

		if (!_isHoveringWindow) {
			__releaseCursor();
			return;
		}

		if (_isHoveringHtmlLink) {
			__claimLinkCursor();
			return;
		}

		if (__useTextCursor()) {
			__claimCursor();
			return;
		}

		__releaseCursor();
	}

	private function __setHoverState(isHovering:Bool):Void {
		if (isHovering == _isHoveringWindow) {
			__syncHoverCursor();
			return;
		}

		_isHoveringWindow = isHovering;
		__syncHoverCursor();
	}

	private function __updateHoverState(stageX:Float, stageY:Float):Void {
		if (!__isEffectivelyVisibleForPointer()) {
			_isHoveringHtmlLink = false;
			_isHoveringWindow = false;
			if (__cursorOwner == this) {
				__releaseCursor();
			}
			return;
		}

		var localPoint:Point = _getLocalGlobalPosition(stageX, stageY, _scratchLocalPoint);
		var isHovering:Bool = _isPointInFieldBounds(localPoint.x, localPoint.y);
		_isHoveringHtmlLink = isHovering && __getHtmlLinkFormatAtLocalPoint(localPoint.x, localPoint.y) != null;
		__setHoverState(isHovering);
	}

	private inline function __applyDisplayFieldGeometry(widthValue:Float, heightValue:Float):Void {
		__thisWidth = widthValue;
		__thisHeight = heightValue;
		_tilemapTextRenderer.width = widthValue;
		_tilemapTextRenderer.height = heightValue;
		__updateChrome();
	}

	private inline function __resolveAutoSizeFieldWidth():Float {
		if (_autoSize == TextFieldAutoSize.NONE || _textLayout.wordWrap) {
			return __layoutWidth;
		}

		return __quantizeToTwips(_textLayout.textWidth + __autoSizeWidthPadding);
	}

	private inline function __resolveAutoSizeFieldHeight():Float {
		if (_autoSize == TextFieldAutoSize.NONE) {
			return __layoutHeight;
		}

		return __quantizeToTwips(_textLayout.textHeight + __autoSizeHeightPadding);
	}

	private inline function __resolveAutoSizeContentOffsetX(fieldWidth:Float):Float {
		var deltaWidth:Float = fieldWidth - __layoutWidth;
		return switch (_autoSize) {
			case TextFieldAutoSize.CENTER: -deltaWidth * 0.5;
			case TextFieldAutoSize.RIGHT: -deltaWidth;
			default: 0.0;
		};
	}

	private inline function __getReportedLineMetricX(line:LineBox):Float {
		var reportedX:Float = _textLayout.getReportedLineX(line) + _autoSizeContentOffsetX;
		if (_autoSize == TextFieldAutoSize.CENTER || _autoSize == TextFieldAutoSize.RIGHT) {
			return Math.abs(reportedX);
		}

		return reportedX;
	}

	private inline function __applyAutoSizeOffsetToRect(rect:Rectangle):Rectangle {
		if (rect == null || Math.abs(_autoSizeContentOffsetX) <= 0.0001) {
			return rect;
		}

		return new Rectangle(rect.x + _autoSizeContentOffsetX, rect.y, rect.width, rect.height);
	}

	private function __applyAutoSizeLayoutGeometry():Void {
		if (_autoSize == TextFieldAutoSize.NONE) {
			_autoSizeContentOffsetX = 0.0;
			__applyDisplayFieldGeometry(__layoutWidth, __layoutHeight);
			_textLayout.setLineWidth(__thisWidth);
			_textLayout.setFieldHeight(__thisHeight);
			return;
		}

		var previousFieldWidth:Float = __thisWidth;
		var previousFieldHeight:Float = __thisHeight;
		var targetFieldWidth:Float = __resolveAutoSizeFieldWidth();
		var targetFieldHeight:Float = __resolveAutoSizeFieldHeight();
		_autoSizeContentOffsetX = __resolveAutoSizeContentOffsetX(targetFieldWidth);

		var nextX:Float = this.x;
		var deltaWidth:Float = targetFieldWidth - previousFieldWidth;
		switch (_autoSize) {
			case TextFieldAutoSize.CENTER:
				nextX -= deltaWidth * 0.5;
			case TextFieldAutoSize.RIGHT:
				nextX -= deltaWidth;
			default:
		}

		if (Math.abs(nextX - this.x) > 0.0001) {
			this.x = __quantizeToTwips(nextX);
		}

		__applyDisplayFieldGeometry(targetFieldWidth, targetFieldHeight);
		_textLayout.setLineWidth(__thisWidth);
		_textLayout.setFieldHeight(__thisHeight);
		var fieldGeometryChanged:Bool = Math.abs(targetFieldWidth - previousFieldWidth) > 0.0001
			|| Math.abs(targetFieldHeight - previousFieldHeight) > 0.0001;
		if (fieldGeometryChanged) {
			_textLayout.refreshLinePositions();
		}
	}

	override  private function set_width(value:Float):Float{
		__layoutWidth = value;
		_autoSizeContentOffsetX = 0.0;
		__applyDisplayFieldGeometry(value, __thisHeight);
		_textLayout.setLineWidth(value);
		__invalidateLayout();
		__scheduleVisualUpdate();

		return value;
	}

	override  private function set_height(value:Float):Float{
		__layoutHeight = value;
		__applyDisplayFieldGeometry(__thisWidth, value);
		_textLayout.setFieldHeight(value);
		__setRenderDirty();

		return value;
	}

	// An autosizing field's size comes from its layout: lay out pending text first, as textWidth and textHeight do,
	// so a field reports the size its new text gives it rather than the last one laid out
	override private function get_width():Float{
		if (_autoSize != TextFieldAutoSize.NONE) __ensureLayout();
		return __thisWidth;
	}

	override private function get_height():Float{
		if (_autoSize != TextFieldAutoSize.NONE) __ensureLayout();
		return __thisHeight;
	}
	private inline function __updateBackground():Void {
		if (_background) {
			_tilemapTextRenderer.updateBackground(_backgroundColor);
			__setRenderDirty();
		}
	}

	private inline function __updateBorder():Void {
		if (_border) {
			_tilemapTextRenderer.updateBorder(_borderColor);
			__setRenderDirty();
		}
	}

	private inline function __updateChrome():Void {
		__updateBackground();
		__updateBorder();
	}

	private function get_backgroundColor():Int{
		return _backgroundColor;
	}

	private function set_backgroundColor(value:Int):Int{
		_backgroundColor = value;
		__updateBackground();

		return value;
	}

	private function get_background():Bool{
		return _background;
	}

	private function set_background(value:Bool):Bool{
		if (_background == value) {
			if (value) {
				__updateBackground();
			}
			return _background;
		}

		if(value == true){
			_tilemapTextRenderer.showBackground(__thisWidth, __thisHeight, _backgroundColor);
		} else{
			_tilemapTextRenderer.hideBackground();
		}
		__setRenderDirty();

		return _background = value;
	}

	override private function get_autoSize():TextFieldAutoSize {
		return _autoSize;
	}

	override private function set_autoSize(value:TextFieldAutoSize):TextFieldAutoSize {
		var resolvedValue:TextFieldAutoSize = value == null ? TextFieldAutoSize.NONE : value;
		if (_autoSize == resolvedValue) {
			return _autoSize;
		}

		if (resolvedValue == TextFieldAutoSize.NONE) {
			__layoutWidth = __thisWidth;
			__layoutHeight = __thisHeight;
		}

		_autoSize = resolvedValue;
		_autoSizeContentOffsetX = 0.0;
		__invalidateLayout();
		__scheduleVisualUpdate();
		return _autoSize;
	}

	override private function get_border():Bool {
		return _border;
	}

	override private function set_border(value:Bool):Bool {
		if (_border == value) {
			if (value) {
				__updateBorder();
			}
			return _border;
		}

		if (value) {
			_tilemapTextRenderer.showBorder(__thisWidth, __thisHeight, _borderColor);
		} else {
			_tilemapTextRenderer.hideBorder();
		}
		__setRenderDirty();
		return _border = value;
	}

	private function get_borderColor():Int {
		return _borderColor;
	}

	private function set_borderColor(value:Int):Int {
		_borderColor = value;
		__updateBorder();
		return value;
	}

	private function get_bottomScrollV():Int {
		__syncLayoutViewport();
		return _textLayout.getBottomScrollV();
	}

	private function get_multiline():Bool{
		return _textLayout.multiline;
	}

	private function set_multiline(value:Bool):Bool{
		if (_textLayout.multiline != value) {
			_textLayout.multiline = value;
			__clearHtmlParseCache();
			if (_isHTML) {
				__applyHtmlTextSource(_htmlSource);
			} else {
				__invalidateLayout();
				__scheduleVisualUpdate();
			}
		}

		return value;
	}

	override private function get_wordWrap():Bool{
		return _textLayout.wordWrap;
	}

	override private function set_wordWrap(value:Bool):Bool{
		if (_textLayout.wordWrap != value) {
			_textLayout.wordWrap = value;
			__invalidateLayout();
			__scheduleVisualUpdate();
		}

		return value;
	}

	override private function get_caretIndex():Int {
		return _textEngine.getCaretIndex();
	}

	private function get_condenseWhite():Bool {
		return _condenseWhite;
	}

	private function set_condenseWhite(value:Bool):Bool {
		if (_condenseWhite != value) {
			_condenseWhite = value;
			__clearHtmlParseCache();
			__reapplyHtmlTextIfNeeded();
		}

		return _condenseWhite;
	}

	override private function get_text():String {
		return __toPublicText(_rawText);
	}

	override private function set_text(value:String):String {
		var resolvedValue:String = __normalizeIncomingText(value);
		if (!_isHTML && _rawText == resolvedValue) {
			return value;
		}

		__clearVerticalCaretTargetX();
		_textLayout.enableAutoScrollToCaret();
		__clearImeCompositionState();
		__invalidateLayout();
		__clearHtmlSource();
		_rawText = resolvedValue;
		_textEngine.setText(_rawText);
		return value;
	}

	private function get_defaultTextFormat():RichTextFormat {
		if (length > 0) {
			if (selectionBeginIndex == selectionEndIndex) {
				return _textEngine.getCaretFormat();
			}

			return _textEngine.getFormatAtCharIndex(caretIndex);
		}

		return _defaultTextformat == null ? RichTextFormat.defaultTextFormat.clone() : _defaultTextformat.clone();
	}

	private function set_defaultTextFormat(value:RichTextFormat):RichTextFormat {
		var baseFormat:RichTextFormat = _defaultTextformat == null ? RichTextFormat.defaultTextFormat.cloneResolved() : _defaultTextformat;
		var resolvedValue:RichTextFormat = value == null ? RichTextFormat.defaultTextFormat.cloneResolved() : RichTextFormat.merge(baseFormat, value);
		// The constructor's first assignment may equal the global default, but must
		// still materialize the field's own format before native stage setup uses it.
		if (_defaultTextformat != null && RichTextFormat.equals(baseFormat, resolvedValue) && baseFormat.__fontCacheKey == resolvedValue.__fontCacheKey)
			return get_defaultTextFormat();
		_defaultTextformat = resolvedValue;
		__clearHtmlParseCache();
		_textEngine.setDefaultFormat(resolvedValue);
		_textLayout.usesCompiledFontMetrics = __usesCompiledFontMetrics();
		if (length == 0) {
			__invalidateLayout();
			_textEngine.caretDirty = true;
			_tilemapTextRenderer.setTextColor(_defaultTextformat.__resolvedColor);
			__scheduleVisualUpdate();
			__setRenderDirty();
		}

		return get_defaultTextFormat();
	}

	override private function get_displayAsPassword():Bool {
		return _displayAsPassword;
	}

	override private function set_displayAsPassword(value:Bool):Bool {
		if (_displayAsPassword != value) {
			_displayAsPassword = value;
			_tilemapTextRenderer.setPasswordMask(_displayAsPassword, _passwordChar);
			__syncDrawnLineWidth();
			_textEngine.caretDirty = true;
			_textVisualDirty = true;
			__scheduleVisualUpdate();
			__setRenderDirty();
		}

		return _displayAsPassword;
	}

	private function get_embedFonts():Bool {
		return _embedFonts;
	}

	private function set_embedFonts(value:Bool):Bool {
		if (_embedFonts != value) {
			_embedFonts = value;
			_textEngine.setShapingSettings(__getEffectiveShapingSettings());
			_textLayout.antiAliasType = __getEffectiveLayoutAntiAliasType();
			_textLayout.usesCompiledFontMetrics = __usesCompiledFontMetrics();
			__invalidateLayout();
			__scheduleVisualUpdate();
		}

		return _embedFonts;
	}

	override private function get_embeddedFontRenderMode():EmbeddedFontRenderMode {
		return _embeddedFontRenderMode;
	}

	override private function set_embeddedFontRenderMode(value:EmbeddedFontRenderMode):EmbeddedFontRenderMode {
		var resolvedValue:EmbeddedFontRenderMode = value == null ? EmbeddedFontRenderMode.AUTO : value;
		if (_embeddedFontRenderMode != resolvedValue) {
			_embeddedFontRenderMode = resolvedValue;
			if (_tilemapTextRenderer != null) {
				_tilemapTextRenderer.setEmbeddedFontRenderMode(_embeddedFontRenderMode);
			}
			_textVisualDirty = true;
			__scheduleVisualUpdate();
			__setRenderDirty();
		}

		return _embeddedFontRenderMode;
	}

	private function get_useCompiledFontMetrics():Bool {
		return _useCompiledFontMetrics;
	}

	private function set_useCompiledFontMetrics(value:Bool):Bool {
		if (_useCompiledFontMetrics != value) {
			_useCompiledFontMetrics = value;
			_textLayout.usesCompiledFontMetrics = __usesCompiledFontMetrics();
			__invalidateLayout();
			__scheduleVisualUpdate();
		}

		return _useCompiledFontMetrics;
	}

	override private function get_pixelSnapping():Bool {
		return _pixelSnapping;
	}

	override private function set_pixelSnapping(value:Bool):Bool {
		if (_pixelSnapping == value) {
			return _pixelSnapping;
		}

		_pixelSnapping = value;
		if (_tilemapTextRenderer != null) {
			_tilemapTextRenderer.pixelSnapping = value;
		}
		__scheduleVisualUpdate();
		__setRenderDirty();
		return _pixelSnapping;
	}

	private function get_htmlText():String {
		return _isHTML ? _htmlSource : get_text();
	}

	private function set_htmlText(value:String):String {
		var resolvedValue:String = value == null ? "" : value;
		if (_isHTML && _htmlSource == resolvedValue) {
			return get_htmlText();
		}

		__applyHtmlTextSource(resolvedValue);
		return get_htmlText();
	}

	private function get_length():Int {
		return _rawText.length;
	}

	override private function get_maxChars():Int {
		return _maxChars;
	}

	override private function set_maxChars(value:Int):Int {
		return _maxChars = value;
	}

	private function get_maxScrollH():Int {
		__ensureLayout();
		return _textLayout.getMaxScrollH();
	}

	private function get_maxScrollV():Int {
		__ensureLayout();
		return _textLayout.getMaxScrollV();
	}

	private function get_mouseWheelEnabled():Bool {
		return _mouseWheelEnabled;
	}

	private function set_mouseWheelEnabled(value:Bool):Bool {
		if (_mouseWheelEnabled == value) {
			return _mouseWheelEnabled;
		}

		_mouseWheelEnabled = value;
		if (_isSetup) {
			__syncMouseInteractionListeners();
		}

		return _mouseWheelEnabled;
	}

	override private function get_numLines():Int {
		__ensureLayout();
		return _textLayout.getLineCount();
	}

	override private function get_restrict():String {
		return _restrictValue;
	}

	override private function set_restrict(value:String):String {
		if (_restrictValue == value) {
			return _restrictValue;
		}

		_restrictValue = value;
		if (_restrictValue == null) {
			_restrictRegexp = null;
		} else if (_restrictValue.length == 0) {
			_restrictRegexp = null;
		} else {
			_restrictRegexp = __createRestrictRegexp(_restrictValue);
		}

		return _restrictValue;
	}

	private function get_scrollH():Int {
		__syncLayoutViewport();
		return _textLayout.getScrollH();
	}

	private function set_scrollH(value:Int):Int {
		__ensureLayout();
		var previousScrollH:Int = _textLayout.getScrollH();
		var previousScrollV:Int = _textLayout.getScrollV();
		_textLayout.setScrollH(value);
		__commitViewportScrollChange(previousScrollH, previousScrollV);
		return _textLayout.getScrollH();
	}

	private function get_scrollV():Int {
		__syncLayoutViewport();
		return _textLayout.getScrollV();
	}

	private function set_scrollV(value:Int):Int {
		__ensureLayout();
		var previousScrollH:Int = _textLayout.getScrollH();
		var previousScrollV:Int = _textLayout.getScrollV();
		_textLayout.setScrollV(value);
		__commitViewportScrollChange(previousScrollH, previousScrollV);
		return _textLayout.getScrollV();
	}

	override private function get_selectable():Bool {
		return _selectable;
	}

	override private function set_selectable(value:Bool):Bool {
		if (_selectable == value) {
			return _selectable;
		}

		_selectable = value;
		if (!_selectable) {
			_endMouseSelection();
		}

		if (_isSetup) {
			__syncMouseInteractionListeners();
		}

		_textEngine.caretDirty = true;
		__scheduleVisualUpdate();
		__setRenderDirty();
		return _selectable;
	}

	override private function get_selectionBeginIndex():Int {
		return _textEngine.getSelectionBeginIndex();
	}

	override private function get_selectionEndIndex():Int {
		return _textEngine.getSelectionEndIndex();
	}

	private function get_sharpness():Float {
		return _sharpness;
	}

	private function set_sharpness(value:Float):Float {
		var resolvedValue:Float = value;
		if (resolvedValue < -400.0) {
			resolvedValue = -400.0;
		} else if (resolvedValue > 400.0) {
			resolvedValue = 400.0;
		}

		if (_sharpness != resolvedValue) {
			_sharpness = resolvedValue;
			_textEngine.setShapingSettings(__getEffectiveShapingSettings());
			_textVisualDirty = true;
			__scheduleVisualUpdate();
			__setRenderDirty();
		}

		return _sharpness;
	}

	private function get_thickness():Float {
		return _thickness;
	}

	private function set_thickness(value:Float):Float {
		var resolvedValue:Float = value;
		if (resolvedValue < -200.0) {
			resolvedValue = -200.0;
		} else if (resolvedValue > 200.0) {
			resolvedValue = 200.0;
		}

		if (_thickness != resolvedValue) {
			_thickness = resolvedValue;
			_textEngine.setShapingSettings(__getEffectiveShapingSettings());
			_textVisualDirty = true;
			__scheduleVisualUpdate();
			__setRenderDirty();
		}

		return _thickness;
	}

	private function get_styleSheet():StyleSheet {
		return _styleSheet;
	}

	private function set_styleSheet(value:StyleSheet):StyleSheet {
		if (_styleSheet == value) {
			return _styleSheet;
		}

		_styleSheet = value;
		__clearHtmlParseCache();
		_htmlStyleSheetInfluenced = _styleSheet != null;
		_textLayout.excludeTrailingEmptyHtmlParagraphFromTextHeight = _htmlStyleSheetInfluenced;
		if (_isHTML && _styleSheet != null && !_htmlParsedWithFullStyleSheet) {
			// AIR only applies late stylesheet updates narrowly to existing htmlText.
			// The observable retroactive path is link styling, not a full CSS reparse.
			__applyHtmlTextSource(_htmlSource, LinkOnly);
		}
		return _styleSheet;
	}

	private function get_textColor():Int {
		return get_defaultTextFormat().__resolvedColor;
	}

	private function set_textColor(value:Int):Int {
		if (_defaultTextformat != null) {
			_defaultTextformat.color = value;
		}

		__clearHtmlParseCache();
		_textEngine.setDefaultFormat(_defaultTextformat);
		if (length > 0) {
			__clearHtmlSource();
			var format:RichTextFormat = new RichTextFormat(null, null, null, null, null);
			format.color = value;
			_textEngine.setSpan(format, 0, length);
		}

		_tilemapTextRenderer.setTextColor(value);
		__setRenderDirty();
		return value;
	}

	override private function get_textHeight():Float {
		__ensureLayout();
		return _textLayout.getReportedTextHeightValue();
	}

	override private function get_textWidth():Float {
		__ensureLayout();
		// a password field measures the mask characters it draws, not the hidden text
		return _textLayout.getDrawnTextWidth();
	}

	override private function get_type():TextFieldType {
		return _type;
	}

	override private function set_type(value:TextFieldType):TextFieldType {
		var resolvedValue:TextFieldType = value == null ? DYNAMIC : value;
		if (_type == resolvedValue) {
			return _type;
		}

		_type = resolvedValue;
		if (stage != null) {
			if (resolvedValue == INPUT) {
				if (stage.focus == this) {
					__claimTextInputOwnership();
					if (__shouldUseSoftKeyboard()) {
						requestSoftKeyboard();
					}
				}
			} else {
				__deactivateHtml5DomTextBridge();
				__releaseTextInputOwnership();
				_caret.hide();
			}
		}

		if (_isSetup) {
			__syncMouseInteractionListeners();
		}

		return _type;
	}

	private function get_passwordChar():String {
		return _passwordChar;
	}

	private function set_passwordChar(value:String):String {
		var resolvedValue:String = __sanitizePasswordChar(value);
		if (_passwordChar != resolvedValue) {
			_passwordChar = resolvedValue;
			_passwordAdvanceCache = new StringMap();
			_tilemapTextRenderer.setPasswordMask(_displayAsPassword, _passwordChar);
			if (_displayAsPassword) {
				_textEngine.caretDirty = true;
				_textVisualDirty = true;
				__scheduleVisualUpdate();
				__setRenderDirty();
			}
		}

		return _passwordChar;
	}

	private function _update():Void {
		__syncLayoutViewport();
		if (__tryRenderWholeFieldBitmapLane()) {
			_textVisualDirty = false;
			__setRenderDirty();
			return;
		}
		if (_renderer != null) {
			_renderer.clear();
			_renderer.visible = false;
		}
		_tilemapTextRenderer.contentOffsetX = 0.0;
		_updateSelectionVisuals();
		var hasExtensionVisuals:Bool = __prepareExtensionVisuals();
		_tilemapTextRenderer.precacheTextLayout(_textLayout, _textLayout.lastLayoutStartLineIndex);
		if (hasExtensionVisuals) {
			_tilemapTextRenderer.precacheExtensionGlyphCommands(_decorationContext.glyphCommands, _decorationContext.outlineCommands);
		}
		_tilemapTextRenderer.drawTextLayout(_textLayout, _textLayout.lastLayoutStartLineIndex);
		if (hasExtensionVisuals) {
			_tilemapTextRenderer.drawExtensionVisuals(_decorationContext.commands, _decorationContext.glyphCommands, _decorationContext.outlineCommands);
		} else {
			_tilemapTextRenderer.clearExtensionTiles();
		}
		_textVisualDirty = false;
		__setRenderDirty();
	}

	private function __tryRenderWholeFieldBitmapLane():Bool {
		var bitmapTextFormat:TextFormat = __resolveWholeFieldBitmapTextFormat();
		if (bitmapTextFormat == null) {
			return false;
		}

		var bitmapFont:BitmapFont = TextField.getBitmapFont(bitmapTextFormat.font);
		if (bitmapFont == null || _renderer == null) {
			return false;
		}

		_renderer.visible = true;
		_renderer.clear();
		_tilemapTextRenderer.clearTextTiles();
		_tilemapTextRenderer.clearExtensionTiles();
		_tilemapTextRenderer.clearUnderlineTiles();
		_options.autoSize = _autoSize;
		_options.wordWrap = _textLayout.wordWrap;
		_options.padding = 0.0;
		var bounds = new Rectangle();
		bitmapFont.fillRenderer(_renderer, __thisWidth, __thisHeight, _textEngine.getText(), bitmapTextFormat, _options, bounds, _textureSmoothing);
		return true;
	}

	private function __resolveWholeFieldBitmapTextFormat():TextFormat {
		if (_type == INPUT || _selectable || _displayAsPassword || _isHTML) {
			return null;
		}

		if (_extensions != null && (_extensions.hasDecorations || _extensions.hasSemantic)) {
			return null;
		}

		var activeText:String = _textEngine != null ? _textEngine.getText() : null;
		if (activeText == null || activeText.length == 0) {
			return null;
		}

		var baselineFormat:RichTextFormat = null;
		if (_textEngine != null && _textEngine.spanTree != null && _textEngine.spanTree.length > 0) {
			for (i in 0..._textEngine.spanTree.length) {
				var span = _textEngine.spanTree.get(i);
				if (span == null) {
					continue;
				}

				if (baselineFormat == null) {
					baselineFormat = span.format;
				} else if (!RichTextFormat.equals(baselineFormat, span.format)) {
					return null;
				}

				for (segment in span.segments) {
					if (segment == null) {
						continue;
					}

					for (run in segment.runs) {
						if (run != null && run.hasAttachment) {
							return null;
						}
					}
				}
			}
		}

		if (baselineFormat == null) {
			baselineFormat = _defaultTextformat;
		}
		if (!__isWholeFieldBitmapFormatCompatible(baselineFormat)) {
			return null;
		}

		var simpleFormat:TextFormat = TextBackendTools.toSimpleTextFormat(baselineFormat);
		var resolvedFace = TextBackendTools.resolveTextFace(simpleFormat, EmbeddedFontRenderMode.AUTO);
		if (resolvedFace == null || !resolvedFace.usesBitmap) {
			return null;
		}

		return simpleFormat;
	}

	private function __isWholeFieldBitmapFormatCompatible(format:RichTextFormat):Bool {
		if (format == null) {
			return false;
		}

		if ((format.url != null && format.url.length > 0)
			|| (format.target != null && format.target.length > 0)
			|| (format.leftMargin != null && format.leftMargin != 0)
			|| (format.rightMargin != null && format.rightMargin != 0)
			|| (format.indent != null && format.indent != 0)
			|| (format.blockIndent != null && format.blockIndent != 0)
			|| format.bullet == true
			|| (format.tabStops != null && format.tabStops.length > 0)) {
			return false;
		}

		return @:privateAccess format.__extensionValues == null;
	}

	private function __prepareExtensionVisuals():Bool {
		var hasExtensionDecorations:Bool = __extensionsEnabled && _extensions != null && _extensions.hasDecorations;
		var hasInternalHtmlStrikethrough:Bool = _isHTML && _htmlHasStrikethrough && !__hasDecorationExtension(StrikethroughDecorationExtension.EXTENSION_ID);
		var hasInternalTextStroke:Bool = __hasInternalTextStroke();
		var hasImeCompositionDecorations:Bool = __hasImeComposition() && _imeCompositionText.length > 0;
		if (!hasExtensionDecorations && !hasInternalHtmlStrikethrough && !hasInternalTextStroke && !hasImeCompositionDecorations) {
			if (_decorationContext != null) {
				_decorationContext.clearCommands();
			}
			return false;
		}

		if (_decorationContext == null) {
			_decorationContext = new TextDecorationContext();
		}

		// Extension visuals are rebuilt from scratch on each visual pass, so they
		// must iterate all visible lines instead of only the relayout suffix.
		_decorationContext.begin(this, _textLayout, _tilemapTextRenderer, 0);
		if (hasInternalTextStroke) {
			TextStrokeDecorationExtension.appendCommands(_decorationContext);
		}
		if (hasExtensionDecorations) {
			for (extension in _extensions.decorations) {
				extension.draw(_decorationContext);
			}
		}
		if (hasInternalHtmlStrikethrough) {
			StrikethroughDecorationExtension.appendCommands(_decorationContext);
		}
		__appendImeCompositionDecorationRects(_decorationContext.commands);
		return _decorationContext.hasCommands();
	}

	/**
	 * `true` when the field's text carries a stroke (`TextStrokeFormatExtension`) that no attached decoration draws:
	 * the field then draws it with `TextStrokeDecorationExtension`'s defaults, as it draws HTML strikethrough.
	 */
	private function __hasInternalTextStroke():Bool {
		if (_textEngine == null || _textEngine.spanTree == null || __hasDecorationExtension(TextStrokeDecorationExtension.EXTENSION_ID)) {
			return false;
		}

		var spans = _textEngine.spanTree;
		for (i in 0...spans.length) {
			var span = spans.get(i);
			if (span != null && TextStrokeFormatExtension.hasTextStroke(span.format)) {
				return true;
			}
		}

		return false;
	}

	private function __hasDecorationExtension(id:String):Bool {
		if (_extensions == null || !_extensions.hasDecorations || id == null || id.length == 0) {
			return false;
		}

		for (extension in _extensions.decorations) {
			if (extension != null && extension.getId() == id) {
				return true;
			}
		}

		return false;
	}

	private inline function _selectionChanged():Bool {
		return selectionBeginIndex != _lastRenderedSelectionBeginIndex || selectionEndIndex != _lastRenderedSelectionEndIndex;
	}

	private function _updateSelectionVisuals():Void {
		__syncLayoutViewport();
		_tilemapTextRenderer.contentOffsetX = 0.0;
		var rectangles:Array<Rectangle> = __getSelectionRectangles(selectionBeginIndex, selectionEndIndex);
		if (rectangles.length > 0) {
			var visibleRectangles:Array<Rectangle> = [];
			for (i in 0...rectangles.length) {
				var rect:Rectangle = rectangles[i];
				if (__isVisualViewportRectVisible(rect.y, rect.height)) {
					visibleRectangles.push(rect);
				}
			}
			rectangles = visibleRectangles;
		}
		_tilemapTextRenderer.drawSelectionRects(rectangles, __selectionColor, __selectionAlpha);
		_lastRenderedSelectionBeginIndex = selectionBeginIndex;
		_lastRenderedSelectionEndIndex = selectionEndIndex;
		__setRenderDirty();
	}

	private function _updateCaretVisual(forceUpdate:Bool = false):Void {
		var isCaretAllowed:Bool = __isEditableTextFocused();
		var hasSelection:Bool = selectionBeginIndex != selectionEndIndex;
		var dragCaretIndex:Null<Int> = _selectionDragActive ? _selectionDragTargetIndex : null;
		if (!isCaretAllowed || (hasSelection && dragCaretIndex == null)) {
			if (_caret.getCaretView().parent != null) {
				_caret.hide();
			}
			_textEngine.caretDirty = false;
			return;
		}

		if (!forceUpdate && !_textEngine.caretDirty) {
			return;
		}

		__syncLayoutViewport();
		var resolvedCaretIndex:Int = dragCaretIndex != null ? dragCaretIndex : caretIndex;
		var caretPos = __getCaretPosition(resolvedCaretIndex, _textEngine.getWrapCaretAffinity());
		if (!__isVisualViewportRectVisible(caretPos.y, caretPos.height)) {
			_caret.hide();
			_textEngine.caretDirty = false;
			__setRenderDirty();
			return;
		}
		_caret.setSize(caretPos.height);
		var caretFormat:RichTextFormat = dragCaretIndex != null ? _textEngine.getCaretFormatAtIndex(resolvedCaretIndex) : _textEngine.getCaretFormat();
		_caret.setColor(caretFormat != null ? caretFormat.__resolvedColor : (_defaultTextformat != null ? _defaultTextformat.__resolvedColor : 0x111111));
		var caretX:Float = caretPos.x;
		if (_caret.getCaretView().parent == null) {
			_caret.show(_tilemapTextRenderer, caretX, caretPos.y);
		} else {
			_caret.move(caretX, caretPos.y);
		}
		_textEngine.caretDirty = false;
		__setRenderDirty();
	}

	private function __getRenderedCharInkRect(charIndex:Int):Null<Rectangle> {
		return __getRenderedCharInkRectWithOffset(charIndex, _autoSizeContentOffsetX);
	}

	private function __getVisualRenderedCharInkRect(charIndex:Int):Null<Rectangle> {
		return __getRenderedCharInkRectWithOffset(charIndex, 0.0);
	}

	private function __getRenderedCharInkRectWithOffset(charIndex:Int, contentOffsetX:Float):Null<Rectangle> {
		if (_displayAsPassword || charIndex < 0 || charIndex >= length) {
			return null;
		}

		__ensureLayout();
		for (line in _textLayout.lineBoxes) {
			var visibleLength:Int = line.visibleLength;
			var lineStartIndex:Int = line.startIndex;
			var lineVisibleEndIndex:Int = lineStartIndex + visibleLength;
			var lineEndIndex:Int = lineStartIndex + line.length;
			if (charIndex < lineStartIndex || charIndex >= lineEndIndex) {
				continue;
			}

			if (charIndex >= lineVisibleEndIndex && lineEndIndex > lineVisibleEndIndex) {
				return null;
			}

			var currentX:Float = line.x + contentOffsetX;
			var currentIndex:Int = lineStartIndex;
			for (run in line.runs) {
				var runEndIndex:Int = currentIndex + run.length;
				if (charIndex < runEndIndex) {
					return __resolveRenderedCharInkRect(line, run, currentX, charIndex - currentIndex);
				}

				currentX += run.width;
				currentIndex = runEndIndex;
			}
		}

		return null;
	}

	private function __resolveRenderedCharInkRect(line:LineBox, run:LayoutRun, runStartX:Float, localCharIndex:Int):Null<Rectangle> {
		if (run == null || run.format == null || localCharIndex < 0 || localCharIndex >= run.length) {
			return null;
		}

		if (run.hasAttachment && run.attachment != null) {
			return new Rectangle(runStartX + run.getLayoutXAtCharOffset(localCharIndex), line.baselineY - run.attachment.height, run.getLayoutCharWidthAt(localCharIndex),
				run.attachment.height);
		}

		var glyphStart:Int = run.getGlyphOffsetForCharOffset(localCharIndex);
		var glyphEnd:Int = run.getGlyphOffsetForCharOffset(localCharIndex + 1);
		if (glyphEnd <= glyphStart) {
			return null;
		}

		@:privateAccess var font:Font = run.format.__font;
		var size:Int = run.format.__resolvedSize;
		var left:Float = 0.0;
		var top:Float = 0.0;
		var right:Float = 0.0;
		var bottom:Float = 0.0;
		var hasInk:Bool = false;

		for (glyphIndex in glyphStart...glyphEnd) {
			var glyph:Glyph = run.getGlyphAt(glyphIndex);
			var logicalBaselineX:Float = runStartX + run.getLayoutGlyphPenXAt(glyphIndex) + run.getGlyphXOffsetAt(glyphIndex);
			#if (js && html5)
			var shapingSettings = run.source != null ? run.source.shapingSettings : null;
			var resolvedShapingSettings:TextShapingSettings = TextShapingSettings.resolve(shapingSettings);
			var pixelRatio:Float = __hasStageWindow() && stage.window != null && stage.window.runtime != null && stage.window.runtime.config != null
				&& stage.window.runtime.config.contentScaleFactor > 0.0
				? stage.window.runtime.config.contentScaleFactor
				: (__hasStageWindow() && stage.window != null ? stage.window.scale : js.Browser.window.devicePixelRatio);
			pixelRatio = Html5GlyphRasterizer.resolveRasterPixelRatio(pixelRatio);
			var phaseScaleX:Float = __hasStageWindow() && stage.window != null ? stage.window.scale * stage.window.stageViewScaleX : pixelRatio;
			if (!(phaseScaleX > 0.0) || Math.isNaN(phaseScaleX)) {
				phaseScaleX = pixelRatio;
			}
			var phaseCount:Int = !resolvedShapingSettings.allowsHtml5PhaseBuckets()
				? 1
				: Html5GlyphRasterizer.X_PHASE_BUCKET_COUNT;
			var deviceBaselineX:Float = logicalBaselineX * phaseScaleX;
			var phase:Float = deviceBaselineX - Math.floor(deviceBaselineX);
			var phaseBucket:Int = Std.int(Math.floor((phase * phaseCount) + 0.5));
			if (phaseBucket >= phaseCount) {
				phaseBucket = 0;
			}
			var glyphTileInfo:GlyphRenderInfo = font.getGlyphTileInfo(glyph, size, pixelRatio, phaseBucket, phaseCount, shapingSettings);
			#else
			var glyphTileInfo:GlyphRenderInfo = font.getGlyphTileInfo(glyph, size, 1.0, 0, 1, run.source != null ? run.source.shapingSettings : null);
			#end
			if (glyphTileInfo == null || glyphTileInfo.tileset == null) {
				continue;
			}

			var glyphRect = glyphTileInfo.tileset.getRect(glyphTileInfo.tileIndex);
			if (glyphRect == null) {
				continue;
			}

			var glyphX:Float = logicalBaselineX + glyphTileInfo.offsetX;
			var glyphY:Float = line.baselineY - run.getGlyphYOffsetAt(glyphIndex) - glyphTileInfo.offsetY;
			var inkOffsetX:Float = glyphTileInfo.inkOffsetX;
			var inkOffsetY:Float = glyphTileInfo.inkOffsetY;
			var inkWidth:Float = glyphTileInfo.inkWidth;
			var inkHeight:Float = glyphTileInfo.inkHeight;
			if (inkWidth <= 0.0 || inkHeight <= 0.0) {
				inkOffsetX = 0.0;
				inkOffsetY = 0.0;
				inkWidth = glyphRect.width;
				inkHeight = glyphRect.height;
			}

			var glyphInkX:Float = glyphX + (inkOffsetX * glyphTileInfo.renderScale);
			var glyphInkY:Float = glyphY + (inkOffsetY * glyphTileInfo.renderScale);
			var glyphRight:Float = glyphInkX + (inkWidth * glyphTileInfo.renderScale);
			var glyphBottom:Float = glyphInkY + (inkHeight * glyphTileInfo.renderScale);
			if (!hasInk) {
				left = glyphInkX;
				top = glyphInkY;
				right = glyphRight;
				bottom = glyphBottom;
				hasInk = true;
			} else {
				if (glyphInkX < left) {
					left = glyphInkX;
				}
				if (glyphInkY < top) {
					top = glyphInkY;
				}
				if (glyphRight > right) {
					right = glyphRight;
				}
				if (glyphBottom > bottom) {
					bottom = glyphBottom;
				}
			}
		}

		if (hasInk) {
			return new Rectangle(left, top, right - left, bottom - top);
		}

		var fallbackX:Float = runStartX + run.getLayoutXAtCharOffset(localCharIndex);
		var fallbackWidth:Float = run.getLayoutCharWidthAt(localCharIndex);
		if (fallbackWidth <= 0.0) {
			return null;
		}

		return new Rectangle(fallbackX, line.baselineY - line.ascent, fallbackWidth, line.height);
	}

	private function __getRenderedCharIndexAtPoint(x:Float, y:Float):Int {
		return __getRenderedCharIndexAtPointWithOffset(x, y, _autoSizeContentOffsetX);
	}

	private function __getVisualRenderedCharIndexAtPoint(x:Float, y:Float):Int {
		return __getRenderedCharIndexAtPointWithOffset(x, y, 0.0);
	}

	private function __getRenderedCharIndexAtPointWithOffset(x:Float, y:Float, contentOffsetX:Float):Int {
		if (length == 0 || _textLayout.lineBoxes.length == 0) {
			return -1;
		}

		__ensureLayout();
		for (line in _textLayout.lineBoxes) {
			if (!__isLineVisible(line) || line.visibleLength <= 0) {
				continue;
			}

			var hitCharIndex:Int = __getRenderedCharIndexOnLine(line, x, y, contentOffsetX);
			if (hitCharIndex != -1) {
				return hitCharIndex;
			}
		}

		return -1;
	}

	private function __getRenderedCharIndexOnLine(line:LineBox, x:Float, y:Float, contentOffsetX:Float):Int {
		var visibleEndIndex:Int = line.startIndex + line.visibleLength;
		var currentX:Float = line.x + contentOffsetX;
		var currentIndex:Int = line.startIndex;
		var hitCharIndex:Int = -1;

		for (run in line.runs) {
			if (currentIndex >= visibleEndIndex) {
				break;
			}

			var runVisibleLength:Int = run.length;
			var remainingVisibleLength:Int = visibleEndIndex - currentIndex;
			if (runVisibleLength > remainingVisibleLength) {
				runVisibleLength = remainingVisibleLength;
			}

			if (runVisibleLength > 0) {
				for (localCharIndex in 0...runVisibleLength) {
					var charRect:Null<Rectangle> = __resolveRenderedCharInkRect(line, run, currentX, localCharIndex);
					if (__renderedRectContainsPoint(charRect, x, y)) {
						hitCharIndex = currentIndex + localCharIndex;
					}
				}
			}

			currentX += run.width;
			currentIndex += run.length;
		}

		return hitCharIndex;
	}

	private static inline function __renderedRectContainsPoint(rect:Null<Rectangle>, x:Float, y:Float):Bool {
		return rect != null
			&& x >= rect.x - __hitTestEpsilon
			&& x < rect.x + rect.width + __hitTestEpsilon
			&& y >= rect.y - __hitTestEpsilon
			&& y < rect.y + rect.height + __hitTestEpsilon;
	}

	/** Creates a new text field with the current `RichTextFormat.defaultTextFormat`. */
	public function new():Void {
		super();
		tabEnabled = true;

		_backgroundColor = 0xFFFFFFFF;
		_tilemapTextRenderer = new TilemapTextRenderer(400, 200);
		_tilemapTextRenderer.pixelSnapping = _pixelSnapping;
		_textEngine = new TextEngine();
		_textEngine.onTextEditRequest = __handleTextEngineTextEdit;
		_textEngine.onTextInputRequest = __handleTextEngineTextInput;
		_textEngine.onBackspaceRequest = __handleTextEngineBackspace;
		_textEngine.onDeleteForwardRequest = __handleTextEngineDeleteForward;
		_textEngine.onReturnKeyRequest = __handleTextEngineReturnKey;
		_textEngine.onCopyRequest = __handleTextEngineCopy;
		_textEngine.onCutRequest = __handleTextEngineCut;
		_textEngine.onPasteRequest = __handleTextEnginePaste;
		_textEngine.isTextCompositionActive = __isTextCompositionActive;
		_textEngine.setShapingSettings(__getEffectiveShapingSettings());
		_textLayout = new TextLayout(_textEngine, width, height, 1.0, true, true, __getEffectiveLayoutAntiAliasType(), false);
		__syncDrawnLineWidth();
		_extensions = __extensionsEnabled ? _defaultExtensions : null;
		_decorationContext = null;
		_passwordChar = "*";
		_passwordAdvanceCache = new StringMap();
		_verticalCaretTargetX = null;
		#if (js && html5)
		_html5DomTextBridge = new Html5DomTextBridge(this);
		#end
		_tilemapTextRenderer.interactive = false;
		addChild(_tilemapTextRenderer);
		__observesRenderTransform = true;
		_tilemapTextRenderer.setPasswordMask(false, _passwordChar);
		_tilemapTextRenderer.setEmbeddedFontRenderMode(_embeddedFontRenderMode);
		_tilemapTextRenderer.setTextureSmoothing(__vectorTextureSmoothing());
		_tilemapTextRenderer.setGridFitType(_gridFitType);

		defaultTextFormat = RichTextFormat.defaultTextFormat.clone();
		_caret = new Caret(function():Void {
			__setRenderDirty();
		});
		// Document updates also matter before attachment and after removal from a stage.
		// Only input/window listeners belong to the stage-scoped setup lifecycle.
		_textEngine.onUpdate.add(this_onUpdate);

		this.type = DYNAMIC;
		this.text = "";

		addEventListener(Event.ADDED_TO_STAGE, this_onAddedToStage);
		addEventListener(Event.REMOVED_FROM_STAGE, this_onRemovedFromStage);
	}

	/** Requests the platform soft keyboard when the field is configured to use one. */
	#if !openfl_strict
	public override function requestSoftKeyboard():Bool {
	#else
	public function requestSoftKeyboard():Bool {
	#end
		if (!_isSetup || !visible || !__shouldUseSoftKeyboard()) {
			return false;
		}

		var activatingEvent = new Event(__softKeyboardActivatingEventType);
		dispatchEvent(activatingEvent);

		if (stage.focus != this) {
			stage.focus = this;
		}

		__claimTextInputOwnership();
		__syncTextInputRect();

		#if (js && html5)
		__activateHtml5DomTextBridge(false);
		__syncTextInputRect();
		#end

		__setSoftKeyboardActive(true);
		return true;
	}

	private inline function get_extensions():Null<TextFieldExtensions> {
		return _extensions;
	}

	private function set_extensions(value:Null<TextFieldExtensions>):Null<TextFieldExtensions> {
		if (!__extensionsEnabled) {
			if (value != null) {
				throw(__getExtensionsDisabledErrorMessage());
			}
			_extensions = null;
			return null;
		}

		if (_extensions == value) {
			return _extensions;
		}

		var previousSemanticSignature:String = _extensions != null ? _extensions.semanticSignature : "";
		var previousBundleSignature:String = _extensions != null ? _extensions.bundleSignature : "";
		var nextSemanticSignature:String = value != null ? value.semanticSignature : "";
		var nextBundleSignature:String = value != null ? value.bundleSignature : "";
		_extensions = value;
		if (previousBundleSignature == nextBundleSignature) {
			return _extensions;
		}

		if (previousSemanticSignature != nextSemanticSignature) {
			_textEngine.setShapingSettings(__getEffectiveShapingSettings());
			__invalidateLayout(0);
			_textEngine.caretDirty = true;
		} else {
			_textVisualDirty = true;
			__setRenderDirty();
		}

		__scheduleVisualUpdate();
		return _extensions;
	}

	private inline function _moveCursorLeft(extendSelection:Bool = false):Void {
		__clearVerticalCaretTargetX();
		if (!extendSelection && selectionBeginIndex != selectionEndIndex) {
			__moveCaretToIndex(__getSelectionStartIndex(), false);
			return;
		}

		var currentCaretIndex:Int = __getSelectionActiveIndex();
		if (currentCaretIndex > 0) {
			__moveCaretToIndex(__getPreviousCaretIndex(currentCaretIndex), extendSelection);
		}
	}

	private inline function _moveCursorRight(extendSelection:Bool = false):Void {
		__clearVerticalCaretTargetX();
		if (!extendSelection && selectionBeginIndex != selectionEndIndex) {
			__moveCaretToIndex(__getSelectionEndIndex(), false);
			return;
		}

		var currentCaretIndex:Int = __getSelectionActiveIndex();
		if (currentCaretIndex < length) {
			__moveCaretToIndex(__getNextCaretIndex(currentCaretIndex), extendSelection);
		}
	}

	private inline function _moveCursorUp(extendSelection:Bool = false):Void{
		__syncLayoutViewport();
		var currentCaretIndex:Int = __getSelectionActiveIndex();
		var currentLineIndex:Int = _textLayout.getCaretLineIndex(currentCaretIndex, _textEngine.getWrapCaretAffinity());
		if (currentLineIndex <= 0) {
			return;
		}

		var targetX:Float = _verticalCaretTargetX != null ? _verticalCaretTargetX : __getCaretPosition(currentCaretIndex, _textEngine.getWrapCaretAffinity()).x;
		var targetIndex:Int = __getNearestCharIndexOnLine(currentLineIndex - 1, targetX);
		if (targetIndex == -1) {
			return;
		}

		_verticalCaretTargetX = targetX;
		__moveCaretToIndex(targetIndex, extendSelection);
	}

	private inline function _moveCursorDown(extendSelection:Bool = false):Void {
		__syncLayoutViewport();
		var currentCaretIndex:Int = __getSelectionActiveIndex();
		var currentLineIndex:Int = _textLayout.getCaretLineIndex(currentCaretIndex, _textEngine.getWrapCaretAffinity());
		var lineCount:Int = _textLayout.getLineCount();
		if (currentLineIndex < 0 || currentLineIndex >= lineCount - 1) {
			return;
		}

		var targetX:Float = _verticalCaretTargetX != null ? _verticalCaretTargetX : __getCaretPosition(currentCaretIndex, _textEngine.getWrapCaretAffinity()).x;
		var targetIndex:Int = __getNearestCharIndexOnLine(currentLineIndex + 1, targetX);
		if (targetIndex == -1) {
			return;
		}

		_verticalCaretTargetX = targetX;
		__moveCaretToIndex(targetIndex, extendSelection);
	}

	private inline function this_onUpdate():Void {
		if (_textEngine.__consumeSpanColorsChange()) {
			if ((_extensions != null && (_extensions.hasSemantic || _extensions.hasDecorations)) || (_renderer != null && _renderer.visible)
				|| __hasInternalTextStroke())
				__invalidateLayout();
			else if (!_layoutDirty && !_textVisualDirty) {
				_tilemapTextRenderer.repaintTextLayout(_textLayout);
				__setRenderDirty();
			}
		}
		var uniformColor = _textEngine.__consumeUniformColorChange();
		if (uniformColor != null) {
			if ((_extensions != null && (_extensions.hasSemantic || _extensions.hasDecorations)) || __hasInternalTextStroke()) {
				// Extensions may derive metrics or decoration content from format color; a recolor in place would also
				// recolor a stroke's glyph copies.
				__invalidateLayout();
			} else {
				_tilemapTextRenderer.recolorText(uniformColor);
				if (_renderer != null) _renderer.setTextColor(uniformColor);
				__setRenderDirty();
			}
		}
		var contentDirtyInfo = _textEngine.consumeContentDirtyInfo();
		if (contentDirtyInfo != null) {
			__invalidateLayout(contentDirtyInfo.startIndex, contentDirtyInfo.reuseOldStartIndex, contentDirtyInfo.reuseNewStartIndex, contentDirtyInfo.changeStartIndex);
		}
		if (__shouldFlushVisualUpdateImmediately()) {
			__flushVisualUpdate();
			return;
		}

		__scheduleVisualUpdate();
	}

	private function this_onMouseMove(event:Event):Void {
		if (!__isEffectivelyVisibleForPointer()) {
			_isHoveringHtmlLink = false;
			_isHoveringWindow = false;
			if (__cursorOwner == this) {
				__releaseCursor();
			}
			return;
		}

		var mouseEvent:MouseEvent = cast event;
		var localPoint:Point = _getLocalGlobalPosition(mouseEvent.globalX, mouseEvent.globalY, _scratchLocalPoint);
		var isHovering:Bool = _isPointInFieldBounds(localPoint.x, localPoint.y);
		_isHoveringHtmlLink = isHovering && __getHtmlLinkFormatAtLocalPoint(localPoint.x, localPoint.y) != null;
		__setHoverState(isHovering);
	}

	private function this_onMouseOut(event:Event):Void {
		_isHoveringHtmlLink = false;
		__setHoverState(false);
	}

	private function this_onMouseDown(event:Event):Void {
		if (!__acceptsPointerInteraction() || !__isEffectivelyVisibleForPointer() || stage == null) {
			return;
		}

		var mouseEvent:MouseEvent = cast event;
		var globalX:Float = mouseEvent.globalX;
		var globalY:Float = mouseEvent.globalY;
		var button:Int = mouseEvent.button;
		var isLeftButton:Bool = button == 0;
		var isRightButton:Bool = button == 2;

		if (!isRightButton && __isHtml5DomTextBridgeActive()) {
			__deactivateHtml5DomTextBridge();
		}

		if (__hasTextContextMenu()) {
			return;
		}

		__updateHoverState(globalX, globalY);
		if (isRightButton) {
			return;
		}

		if (isLeftButton && !_isHoveringWindow) {
			_endMouseSelection();
			__resetSelectionClickStreak("leftMouseDownOutside");
			__collapseSelectionToCaret();
			return;
		}

		if (!isLeftButton) {
			return;
		}

		__clearVerticalCaretTargetX();
		_textLayout.disableAutoScrollToCaret();
		var localPoint:Point = _getLocalGlobalPosition(globalX, globalY, _scratchLocalPoint);
		var selectionIndex:Int = _getNearestCharIndexAtLocalPoint(localPoint.x, localPoint.y);
		var pointerTapCount:Int = mouseEvent.pointer != null ? mouseEvent.pointer.__getTapCount() : __getMouseTapCountAtStagePosition(globalX, globalY, button);
		var nativeClickCount:Int = __getNativeMouseClickCount();
		var rawClickCount:Int = __resolveRawSelectionClickCount(pointerTapCount, nativeClickCount);
		var clickCount:Int = __resolveSelectionClickCount(rawClickCount, selectionIndex, localPoint);
		var shouldBeginSelectionDragCandidate:Bool = clickCount == 1 && __canDragSelectedText() && __isSelectionIndexWithinCurrentSelection(selectionIndex);

		if (__supportsUserTextInteraction()) {
			stage.focus = this;
		}

		if (_type == INPUT) {
			__claimTextInputOwnership();
			__syncTextInputRect();
			if (!shouldBeginSelectionDragCandidate && __shouldUseSoftKeyboard()) {
				requestSoftKeyboard();
			}
		}
		if (shouldBeginSelectionDragCandidate) {
			__debugLastSelectionMode = "drag";
			__debugLastInteractionPhase = "down";
			__debugLastPointerTapCount = pointerTapCount;
			__debugLastNativeClickCount = nativeClickCount;
			__debugLastResolvedSelectionClickCount = clickCount;
			__debugLastSelectionIndex = selectionIndex;
			__debugLastSelectionWordStart = -1;
			__debugLastSelectionWordEnd = -1;
			__debugLastSelectionLineIndex = -1;
			__debugLastMouseButton = button;
			__debugLastMouseDownX = globalX;
			__debugLastMouseDownY = globalY;
			__debugLastMouseDownLocalX = localPoint.x;
			__debugLastMouseDownLocalY = localPoint.y;
			__debugLastMouseMoved = false;
			_mouseSelectionDidMove = false;
			_mouseSelectionStartStageX = globalX;
			_mouseSelectionStartStageY = globalY;
			_endMouseSelection();
			__beginSelectionDragCandidate(selectionIndex);
			return;
		}

		_mouseSelectionAnchorIndex = selectionIndex;
		_mouseSelectionDidMove = false;
		_mouseSelectionStartStageX = globalX;
		_mouseSelectionStartStageY = globalY;
		_isMouseSelecting = __allowsMouseSelection();
		var wordRange = __getIdentifierRangeAtIndex(selectionIndex, false);
		var lineIndex:Int = __resolveSelectionClickLineIndex(selectionIndex, localPoint);
		__debugLastInteractionPhase = "down";
		__debugLastPointerTapCount = pointerTapCount;
		__debugLastNativeClickCount = nativeClickCount;
		__debugLastResolvedSelectionClickCount = clickCount;
		__debugLastSelectionIndex = selectionIndex;
		__debugLastSelectionWordStart = wordRange.start;
		__debugLastSelectionWordEnd = wordRange.end;
		__debugLastSelectionLineIndex = lineIndex;
		__debugLastMouseButton = button;
		__debugLastMouseDownX = globalX;
		__debugLastMouseDownY = globalY;
		__debugLastMouseDownLocalX = localPoint.x;
		__debugLastMouseDownLocalY = localPoint.y;
		__debugLastMouseMoved = false;
		if (__allowsMouseSelection() && clickCount >= 3) {
			__debugLastSelectionMode = "line";
			__beginIdentifierSelection(selectionIndex, true);
		} else if (__allowsMouseSelection() && clickCount == 2) {
			__debugLastSelectionMode = "word";
			__beginIdentifierSelection(selectionIndex, false);
		} else {
			__debugLastSelectionMode = "caret";
			_mouseWordSelection = false;
			_mouseLineSelection = false;
			_specialSelectionInitialIndex = selectionIndex;
			__setCollapsedSelection(selectionIndex);
		}
	}

	override private function hasDefaultContextMenu():Bool return true;
	override private function onContextMenu(event:MouseEvent):Void {
		this_onRightClick(event);
		event.stopPropagation();
	}

	private function this_onRightClick(event:Event):Void {
		if (!gx.ui.ContextMenu.enabledFor(this)) return;
		if (!__acceptsPointerInteraction() || !__isEffectivelyVisibleForPointer() || stage == null) {
			return;
		}

		if (__hasTextContextMenu()) {
			return;
		}

		var mouseEvent:MouseEvent = cast event;
		var globalX:Float = mouseEvent.globalX;
		var globalY:Float = mouseEvent.globalY;
		__updateHoverState(globalX, globalY);
		var linkPoint = _getLocalGlobalPosition(globalX, globalY, _scratchSecondaryLocalPoint);
		var link = __getHtmlLinkFormatAtLocalPoint(linkPoint.x, linkPoint.y);
		if (_isHoveringWindow && link != null) {
			var snapshot = _rawText;
			var captured = link.clone();
			if (_linkContextMenu == null) _linkContextMenu = new LinkContextMenu();
			_linkContextMenu.showLink(this, globalX, globalY, captured, getLinkTextAtPoint(linkPoint.x, linkPoint.y), () -> __activateHtmlLinkFormat(captured),
				() -> stage != null && __isEffectivelyVisibleForPointer() && _rawText == snapshot);
			return;
		}


		#if (js && html5)
		if (gx.ui.ContextMenu.ownerFor(this) == null) {
		if (_isHoveringWindow && __supportsUserTextInteraction()) {
			stage.focus = this;
			if (_type == INPUT && __textInputOwner == this) {
				__releaseTextInputOwnership();
			}
			__activateHtml5DomTextBridge(true);
			__syncTextInputRect();
		}
		return;
		}
		#end

		if ((!__supportsDesktopTextContextMenu() && !(gx.ui.ContextMenu.ownerFor(this) != null && __supportsUserTextInteraction())) || !_isHoveringWindow) {
			return;
		}

		if (__supportsUserTextInteraction()) {
			stage.focus = this;
		}

		if (_type == INPUT) {
			__claimTextInputOwnership();
			__syncTextInputRect();
		}

		if (__allowsMouseSelection() && selectionBeginIndex == selectionEndIndex) {
			var rightClickLocalPoint:Point = _getLocalGlobalPosition(globalX, globalY, _scratchSecondaryLocalPoint);
			var rightClickIndex:Int = _getNearestCharIndexAtLocalPoint(rightClickLocalPoint.x, rightClickLocalPoint.y);
			__setCollapsedSelection(rightClickIndex);
		}

		__showDesktopTextContextMenu(globalX, globalY);
	}

	private function this_onKeyDown(event:Event):Void {
		if (_type == INPUT || !_selectable || stage == null || stage.focus != this) {
			return;
		}

		var keyboardEvent:KeyboardEvent = cast event;
		if (!__isShortcutModifierPressedForKeyboardEvent(keyboardEvent)) {
			return;
		}

		switch (keyboardEvent.keyCode) {
			case KeyCode.C:
				if (__canCopySelection()) {
					__handleTextEngineCopy();
					event.stopImmediatePropagation();
				}
			case KeyCode.A:
				if (__canSelectAllText()) {
					__handleTextEngineSelectAll();
					event.stopImmediatePropagation();
				}
			default:
		}
	}

	private function this_onMouseWheel(event:Event):Void {
		if (!__acceptsPointerInteraction() || !__isEffectivelyVisibleForPointer() || stage == null || !_mouseWheelEnabled || !_textLayout.multiline) {
			return;
		}

		var mouseEvent:MouseEvent = cast event;
		var localPoint:Point = _getLocalGlobalPosition(mouseEvent.globalX, mouseEvent.globalY, _scratchLocalPoint);
		var isHovering:Bool = _isPointInFieldBounds(localPoint.x, localPoint.y);
		__setHoverState(isHovering);
		if (!isHovering) {
			return;
		}

		var delta:Int = Std.int(mouseEvent.deltaY);
		if (delta == 0) {
			return;
		}

		scrollV = Std.int(Math.min(scrollV - delta, maxScrollV));
	}

	private function stage_onMouseMove(event:Event):Void {
		if (!_isMouseSelecting && !__hasSelectionDrag()) {
			return;
		}

		var mouseEvent:MouseEvent = cast event;
		if (!__acceptsPointerInteraction() || !__isEffectivelyVisibleForPointer() || (!_isMouseSelecting && !__hasSelectionDrag())) {
			return;
		}

		if (!_mouseSelectionDidMove) {
			_mouseSelectionDidMove = Math.abs(mouseEvent.globalX - _mouseSelectionStartStageX) > 0.5 || Math.abs(mouseEvent.globalY - _mouseSelectionStartStageY) > 0.5;
		}

		if (__hasSelectionDrag()) {
			if (_selectionDragCandidate && _mouseSelectionDidMove) {
				_selectionDragCandidate = false;
				_selectionDragActive = true;
			}

			if (_selectionDragActive && __updateSelectionDragFromLocalPoint(_getLocalGlobalPosition(mouseEvent.globalX, mouseEvent.globalY, _scratchLocalPoint))) {
				__scheduleVisualUpdate();
			}
			return;
		}

		if (_updateMouseSelectionFromGlobalPoint(mouseEvent.globalX, mouseEvent.globalY)) {
			__scheduleVisualUpdate();
		}
	}

	private function stage_onMouseUp(event:Event):Void {
		if (!_isMouseSelecting && !__hasSelectionDrag()) {
			return;
		}

		var mouseEvent:MouseEvent = cast event;
		var button:Int = mouseEvent.button;
		var isLeftButton:Bool = button == 0;

		if (!__acceptsPointerInteraction() || !__isEffectivelyVisibleForPointer()) {
			_endMouseSelection();
			__clearSelectionDragState();
			return;
		}

		if (__hasSelectionDrag()) {
			if (_selectionDragActive) {
				__updateSelectionDragFromLocalPoint(_getLocalGlobalPosition(mouseEvent.globalX, mouseEvent.globalY, _scratchLocalPoint));
				if (_selectionDragTargetIndex != null) {
					__moveSelectedTextToIndex(_selectionDragTargetIndex);
				}
			} else if (isLeftButton) {
				__setCollapsedSelection(_selectionDragInitialIndex);
				if (_type == INPUT && __shouldUseSoftKeyboard()) {
					requestSoftKeyboard();
				}
			}

			__clearSelectionDragState();
			_textEngine.caretDirty = true;
			if (__shouldFlushVisualUpdateImmediately()) {
				__flushVisualUpdate();
			} else {
				__scheduleVisualUpdate();
			}
			return;
		}

		if (_isMouseSelecting && _mouseSelectionDidMove) {
			_updateMouseSelectionFromGlobalPoint(mouseEvent.globalX, mouseEvent.globalY);
		}
		__debugLastInteractionPhase = "up";
		__debugLastMouseMoved = _mouseSelectionDidMove;
		if (isLeftButton && !_mouseSelectionDidMove && !_mouseWordSelection && !_mouseLineSelection) {
			var localPoint:Point = _getLocalGlobalPosition(mouseEvent.globalX, mouseEvent.globalY, _scratchLocalPoint);
			var linkFormat:Null<RichTextFormat> = __getHtmlLinkFormatAtLocalPoint(localPoint.x, localPoint.y);
			if (linkFormat != null) {
				__activateHtmlLinkFormat(linkFormat);
			}
		}

		_endMouseSelection();
	}

	private function window_onDeactivateEvent(event:Event):Void {
		window_onDeactivate();
	}

	private inline function this_onArrowKeyWithModifier(keyCode:Int, modifier:KeyModifier):Void{
		var extendSelection:Bool = modifier.shiftKey;
		switch(keyCode){
			case KeyCode.LEFT:
				_moveCursorLeft(extendSelection);
			case KeyCode.RIGHT:
				_moveCursorRight(extendSelection);
			case KeyCode.UP:
				_moveCursorUp(extendSelection);
			case KeyCode.DOWN:
				_moveCursorDown(extendSelection);
		}
	}

	private function _setup():Void {
		if (_isSetup) {
			return;
		}
		if (_defaultTextformat == null) defaultTextFormat = RichTextFormat.defaultTextFormat;

		_isSetup = true;
		_textEngine.onArrowKeyWithModifier.remove(this_onArrowKeyWithModifier);
		_textEngine.onArrowKeyWithModifier.add(this_onArrowKeyWithModifier);
		removeEventListener(FocusEvent.FOCUS_IN, this_onFocusIn);
		addEventListener(FocusEvent.FOCUS_IN, this_onFocusIn);
		removeEventListener(FocusEvent.FOCUS_OUT, this_onFocusOut);
		addEventListener(FocusEvent.FOCUS_OUT, this_onFocusOut);
		__attachWindowLifecycleListeners();
		__syncMouseInteractionListeners();
		_caret.setSize(_defaultTextformat.__lineHeight);
		_caret.hide();
		__invalidateLayout();
		this_onUpdate();
	}

	private function _teardown():Void {
		if (_linkContextMenu != null) _linkContextMenu.hide();
		if (!_isSetup) {
			return;
		}

		_isSetup = false;
		__hideTextContextMenu(this);
		__deactivateHtml5DomTextBridge();
		__cancelVisualUpdate();
		removeEventListener(FocusEvent.FOCUS_IN, this_onFocusIn);
		removeEventListener(FocusEvent.FOCUS_OUT, this_onFocusOut);
		__detachWindowLifecycleListeners();
		_endMouseSelection();
		__clearSelectionDragState();
		__detachGraphaxeMouseInteractionListeners();
		_textEngine.onArrowKeyWithModifier.remove(this_onArrowKeyWithModifier);
		__releaseTextInputOwnership();
		__clearVerticalCaretTargetX();
		_isHoveringWindow = false;
		__releaseCursor();
		_caret.hide();
	}

	private inline function _isPointInFieldBounds(x:Float, y:Float):Bool {
		return x >= 0 && x <= width && y >= 0 && y <= height;
	}

	private inline function _getNearestCharIndexAtLocalPoint(x:Float, y:Float):Int {
		__syncLayoutViewport();
		var hitCharIndex:Int = __getVisibleCharIndexAtPoint(x, y);
		if (hitCharIndex != -1) {
			var hitBounds:Rectangle = __getVisibleCharBoundaries(hitCharIndex);
			if (hitBounds != null && hitBounds.width > 0.0) {
				var midpointX:Float = hitBounds.x + (hitBounds.width * 0.5);
				return x > midpointX ? hitCharIndex + 1 : hitCharIndex;
			}

			return hitCharIndex;
		}

		return __usesPasswordGeometry() ? __getPasswordNearestCharIndexAtPoint(x, y) : _textLayout.getNearestCharIndexAtPoint(x, y, length);
	}

	private inline function _getLocalGlobalPosition(globalX:Float, globalY:Float, ?out:Point):Point {
		return globalToLocal(globalX, globalY, out);
	}

	private inline function __shouldContinueMouseSelectionAutoScroll(localX:Float, localY:Float):Bool {
		var canScrollLeft:Bool = localX < 1.0 && _textLayout.getScrollH() > 0;
		var canScrollRight:Bool = localX > width - 1.0 && _textLayout.getScrollH() < _textLayout.getMaxScrollH();
		var canScrollUp:Bool = localY < 2.0 && _textLayout.getScrollV() > 1;
		var canScrollDown:Bool = localY > height - 2.0 && _textLayout.getScrollV() < _textLayout.getMaxScrollV();
		return canScrollLeft || canScrollRight || canScrollUp || canScrollDown;
	}

	private function __updateMouseSelectionScroll(localX:Float, localY:Float):Void {
		__ensureLayout();
		var previousScrollH:Int = _textLayout.getScrollH();
		var previousScrollV:Int = _textLayout.getScrollV();
		var nextScrollH:Int = previousScrollH;
		var nextScrollV:Int = previousScrollV;

		if (localX > width - 1.0) {
			nextScrollH += Std.int(Math.max(Math.min((localX - width) * 0.1, 10.0), 1.0));
		} else if (localX < 1.0) {
			nextScrollH -= Std.int(Math.max(Math.min(localX * -0.1, 10.0), 1.0));
		}

		if (localY > height - 2.0) {
			nextScrollV += Std.int(Math.max(Math.min((localY - height) * 0.03, 5.0), 1.0));
		} else if (localY < 2.0) {
			nextScrollV -= Std.int(Math.max(Math.min(localY * -0.03, 5.0), 1.0));
		}

		_textLayout.setScrollH(nextScrollH);
		_textLayout.setScrollV(nextScrollV);
		__commitViewportScrollChange(previousScrollH, previousScrollV);
	}

	private function _updateMouseSelectionFromLocalPoint(localPoint:Point):Bool {
		if (_mouseWordSelection || _mouseLineSelection) {
			return __updateIdentifierSelectionFromLocalPoint(localPoint);
		}

		var previousScrollH:Int = _textLayout.getScrollH();
		var previousScrollV:Int = _textLayout.getScrollV();
		var previousSelectionBeginIndex:Int = selectionBeginIndex;
		var previousSelectionEndIndex:Int = selectionEndIndex;
		_deferImmediateVisualFlush = true;
		__updateMouseSelectionScroll(localPoint.x, localPoint.y);
		var selectionIndex:Int = _getNearestCharIndexAtLocalPoint(localPoint.x, localPoint.y);
		__setSelectionWithActiveEdge(_mouseSelectionAnchorIndex, selectionIndex);
		_deferImmediateVisualFlush = false;
		var viewportChanged:Bool = previousScrollH != _textLayout.getScrollH() || previousScrollV != _textLayout.getScrollV();
		var selectionChanged:Bool = previousSelectionBeginIndex != selectionBeginIndex || previousSelectionEndIndex != selectionEndIndex;
		if (viewportChanged || selectionChanged || _layoutDirty || _textVisualDirty || _selectionChanged() || _textEngine.caretDirty) {
			__flushVisualUpdate();
		}
		return __shouldContinueMouseSelectionAutoScroll(localPoint.x, localPoint.y);
	}

	private function _updateMouseSelectionFromGlobalPoint(globalX:Float, globalY:Float):Bool {
		return _updateMouseSelectionFromLocalPoint(_getLocalGlobalPosition(globalX, globalY, _scratchLocalPoint));
	}

	private function _endMouseSelection():Void {
		_isMouseSelecting = false;
		_mouseSelectionDidMove = false;
		_mouseWordSelection = false;
		_mouseLineSelection = false;
	}

	private inline function __collapseSelectionToCaret():Void {
		if (selectionBeginIndex == selectionEndIndex) {
			return;
		}

		__setCollapsedSelection(__getSelectionActiveIndex());
	}

	private function this_onAddedToStage(event:Event):Void {
		try {
			_setup();
		} catch (error:Dynamic) {
			__handleRuntimeFailure("ADDED_TO_STAGE", error);
		}
	}

	private function this_onRemovedFromStage(event:Event):Void {
		_teardown();
	}

	private function this_onEnterFrame(event:Event):Void {
		try {
			__debugVisualEnterFrameCount++;
			__flushVisualUpdate();
			if (_isMouseSelecting && stage != null && _updateMouseSelectionFromGlobalPoint(stage.mouseX, stage.mouseY)) {
				__scheduleVisualUpdate();
			}
		} catch (error:Dynamic) {
			__handleRuntimeFailure("ENTER_FRAME", error);
		}
	}

	private function this_onFocusIn(event:Event):Void {
		if (stage == null || stage.focus != this || !__supportsUserTextInteraction()) {
			return;
		}

		if (_type == INPUT) {
			__claimTextInputOwnership();
			if (__shouldUseSoftKeyboard()) {
				requestSoftKeyboard();
			}
		}

		_textEngine.caretDirty = true;
		_textVisualDirty = true;
		__scheduleVisualUpdate();
	}

	private function this_onFocusOut(event:Event):Void {
		_endMouseSelection();
		__clearSelectionDragState();
		__resetSelectionClickStreak("focusOut");
		if (__isHtml5DomTextBridgeActive()) {
			__deactivateHtml5DomTextBridge();
		}
		if (gx.ui.ContextMenu.isShowing) {
			_textEngine.caretDirty = true;
			_textVisualDirty = true;
			_caret.hide();
			__scheduleVisualUpdate();
			return;
		}
		__collapseSelectionToCaret();
		__hideTextContextMenu(this);
		var focusEvent:FocusEvent = Std.downcast(event, FocusEvent);
		var nextInputField:Null<RichTextField> = __asInputTextField(focusEvent != null ? focusEvent.relatedObject : null);
		if (_type == INPUT && __textInputOwner == this && nextInputField == null) {
			__releaseTextInputOwnership();
		}
		__releaseCursor();
		_textEngine.caretDirty = true;
		_textVisualDirty = true;
		_caret.hide();
		__scheduleVisualUpdate();
	}

	private function window_onDeactivate():Void {
		__debugWindowDeactivateCount++;
		_endMouseSelection();
		__clearSelectionDragState();
		__hideTextContextMenu(this);
		__deactivateHtml5DomTextBridge();
		_isHoveringHtmlLink = false;
		_isHoveringWindow = false;
		__releaseCursor();
	}

	private function insert(text:String, index:Int):Void {
		__replaceTextInternal(text, index, index, false);
	}

	private function append(text:String):Void {
		__replaceTextInternal(text, length, length, false);
	}

	private function replace(text:String, startIndex:Int, endIndex:Int):Void {
		__clearImeCompositionState();
		__replaceTextInternal(text, startIndex, endIndex, false);
	}

	/** Appends plain text to the end of the field. */
	override public function appendText(newText:String):Void {
		__clearImeCompositionState();
		__replaceTextInternal(newText, length, length, false);
	}

	/** Returns the local bounds of the character at `charIndex`, or `null` when unavailable. */
	public function getCharBoundaries(charIndex:Int):Rectangle {
		__syncLayoutViewport();
		return __usesPasswordGeometry() ? __getPasswordCharBoundaries(charIndex) : __getApiCharBoundaries(charIndex);
	}

	/** Returns the character index at a local point, or `-1` when no character is hit. */
	public function getCharIndexAtPoint(x:Float, y:Float):Int {
		if (!_isPointInFieldBounds(x, y)) {
			return -1;
		}

		__syncLayoutViewport();
		if (__usesPasswordGeometry()) {
			return __getPasswordCharIndexAtPoint(x, y);
		}

		var charIndex:Int = __getApiCharIndexAtPoint(x, y);
		if (charIndex != -1 && __isSuppressedStyledTrailingWrapWhitespaceHit(x, y, charIndex)) {
			return -1;
		}
		return charIndex;
	}

	/** Returns the nearest insertion position, including points outside the glyph bounds.
	 * Document controls use the same hit testing as native text selection. */
	public function getCaretIndexAtPoint(x:Float, y:Float):Int {
		__syncLayoutViewport();
		return _getNearestCharIndexAtLocalPoint(x, y);
	}

	/** The contiguous hyperlink label at a point, including adjacent formatting runs. */
	public function getLinkTextAtPoint(x:Float, y:Float):String {
		var index = getCharIndexAtPoint(x, y);
		if (index < 0) return "";
		var url = getTextFormat(index, index + 1).url;
		if (url == null || url == "") return "";
		var begin = index, end = index + 1;
		while (begin > 0 && getTextFormat(begin - 1, begin).url == url) begin--;
		while (end < length && getTextFormat(end, end + 1).url == url) end++;
		return text.substring(begin, end);
	}

	/** Returns the first character index of the paragraph containing `charIndex`. */
	public function getFirstCharInParagraph(charIndex:Int):Int {
		var value:String = _textEngine.getText();
		if (charIndex < 0 || charIndex > value.length) {
			return -1;
		}

		var searchStart:Int = charIndex - 1;
		var lineBreakIndex:Int = searchStart >= 0 ? value.lastIndexOf("\n", searchStart) : -1;
		return lineBreakIndex == -1 ? 0 : lineBreakIndex + 1;
	}

	/** Returns the visible line index at a local point, or `-1` when no line is hit. */
	public function getLineIndexAtPoint(x:Float, y:Float):Int {
		if (!_isPointInFieldBounds(x, y)) {
			return -1;
		}

		__syncLayoutViewport();
		var overflowHit = __getAutoSizeOverflowHitAtPoint(x, y);
		if (overflowHit != null) {
			return overflowHit.lineIndex;
		}
		var lineIndex:Int = _textLayout.getLineIndexAtPoint(x, y);
		if (lineIndex != -1) {
			if (!__usesPasswordGeometry() && __isSuppressedStyledTrailingWrapWhitespaceLineHit(x, y, lineIndex)) {
				return -1;
			}
			return lineIndex;
		}

		var trailingWhitespaceHit = __getTrailingWrapWhitespaceGutterHit(x, y);
		if (trailingWhitespaceHit != null && !__usesPasswordGeometry()
			&& __isSuppressedStyledTrailingWrapWhitespaceHit(x, y, trailingWhitespaceHit.charIndex)) {
			return -1;
		}
		return trailingWhitespaceHit != null ? trailingWhitespaceHit.lineIndex : -1;
	}

	/** Returns the line index containing the specified character. */
	public function getLineIndexOfChar(charIndex:Int):Int {
		__ensureLayout();
		return _textLayout.getLineIndexOfChar(charIndex, length);
	}

	/** Returns the logical character length of a line. */
	public function getLineLength(lineIndex:Int):Int {
		__ensureLayout();
		if (lineIndex < 0) {
			throw new RangeError();
		}

		var line = _textLayout.getLine(lineIndex);
		if (line == null) {
			throw new RangeError();
		}

		return line.length;
	}

	/** Returns `TextLineMetrics` for the requested line. */
	/**
		Where this field's text actually sits.

		`RichTextField` lays out through its own `_textLayout` and never
		filled the `_textBounds` the base class reports, so this answered
		`0,0 0x0` for every rich field -- and for every plain field that
		quietly became one by being selectable or editable. It is measured
		here from the same lines `getLineMetrics` reads, so the two agree:
		the ink box, with no gutter added.
	**/
	override public function getTextBounds(?out:Rectangle):Rectangle {
		if (out == null) out = new Rectangle();
		__ensureLayout();

		var count:Int = _textLayout.getLineCount();
		var minX:Float = Math.POSITIVE_INFINITY;
		var minY:Float = Math.POSITIVE_INFINITY;
		var maxX:Float = Math.NEGATIVE_INFINITY;
		var maxY:Float = Math.NEGATIVE_INFINITY;

		for (index in 0...count) {
			var line = _textLayout.getLine(index);
			if (line == null) {
				continue;
			}

			var lineX:Float = __getReportedLineMetricX(line);
			var lineTop:Float = line.baselineY - line.ascent;
			var lineBottom:Float = lineTop + (line.ascent + line.descent > 0.0 ? line.ascent + line.descent : line.height);
			if (lineX < minX) minX = lineX;
			if (lineTop < minY) minY = lineTop;
			if (lineX + line.fullWidth > maxX) maxX = lineX + line.fullWidth;
			if (lineBottom > maxY) maxY = lineBottom;
		}

		if (!Math.isFinite(minX) || !Math.isFinite(minY) || !Math.isFinite(maxX) || !Math.isFinite(maxY)) {
			out.setTo(0.0, 0.0, 0.0, 0.0);
			return out;
		}

		out.setTo(minX, minY, maxX - minX, maxY - minY);
		return out;
	}

	override public function getLineMetrics(lineIndex:Int):TextLineMetrics {
		__ensureLayout();
		if (lineIndex < 0) {
			throw new RangeError();
		}

		var line = _textLayout.getLine(lineIndex);
		if (line == null) {
			throw new RangeError();
		}

		return new TextLineMetrics(
			__getReportedLineMetricX(line),
			line.width,
			line.height,
			line.ascent,
			line.descent,
			line.leading
		);
	}

	/** Returns the starting character index for a line. */
	public function getLineOffset(lineIndex:Int):Int {
		__ensureLayout();
		if (lineIndex < 0) {
			throw new RangeError();
		}

		var line = _textLayout.getLine(lineIndex);
		if (line == null) {
			throw new RangeError();
		}

		return line.startIndex;
	}

	/** Returns the public-facing text for a line. */
	public function getLineText(lineIndex:Int):String {
		__ensureLayout();
		if (lineIndex < 0) {
			throw new RangeError();
		}

		var line = _textLayout.getLine(lineIndex);
		if (line == null) {
			throw new RangeError();
		}

		var rawLineText:String = _rawText.substring(line.startIndex, line.startIndex + line.visibleLength);
		if (!line.hasExplicitBreak) {
			return rawLineText;
		}

		if (line.visibleLength == 0) {
			return "\n";
		}

		return rawLineText + "\r";
	}

	/** Returns the logical length of the paragraph containing `charIndex`. */
	public function getParagraphLength(charIndex:Int):Int {
		var value:String = _textEngine.getText();
		if (charIndex < 0 || charIndex > value.length) {
			return -1;
		}

		var searchStart:Int = charIndex - 1;
		var startIndex:Int = searchStart >= 0 ? value.lastIndexOf("\n", searchStart) : -1;
		if (startIndex == -1) {
			startIndex = 0;
		} else {
			startIndex += 1;
		}

		if (charIndex >= value.length) {
			return value.length - startIndex + 1;
		}

		var endIndex:Int = value.indexOf("\n", charIndex);
		if (endIndex == -1) {
			endIndex = value.length;
		} else {
			endIndex += 1;
		}

		return endIndex - startIndex;
	}

	/** Returns the shared `RichTextFormat` across the requested range. */
	public function getTextFormat(beginIndex:Int = -1, endIndex:Int = -1):RichTextFormat {
		if (beginIndex >= length || beginIndex < -1 || endIndex > length || endIndex < -1) {
			throw new RangeError("The supplied index is out of bounds");
		}

		var resolvedBeginIndex:Int = beginIndex;
		var resolvedEndIndex:Int = endIndex;
		if (resolvedBeginIndex == -1) {
			resolvedBeginIndex = 0;
			if (resolvedEndIndex == -1) {
				resolvedEndIndex = length;
			}
		} else if (resolvedEndIndex == -1) {
			resolvedEndIndex = resolvedBeginIndex + 1;
		}

		if (resolvedBeginIndex >= resolvedEndIndex) {
			return new RichTextFormat(null, null, null, null, null);
		}

		var result:RichTextFormat = _textEngine.getTextFormatRange(resolvedBeginIndex, resolvedEndIndex);
		if (result != null && result.font == null && resolvedBeginIndex == 0 && resolvedEndIndex == length && length > 0) {
			var uniformFont:String = __getUniformRangeFont(resolvedBeginIndex, resolvedEndIndex);
			if (uniformFont != null) {
				result.font = uniformFont;
			}
		}
		return result;
	}

	/** Replaces the current selection with the supplied plain gx.text. */
	override public function replaceSelectedText(value:String):Void {
		__clearImeCompositionState();
		__replaceTextInternal(value, selectionBeginIndex, selectionEndIndex, false);
	}

	/** Replaces the range `[beginIndex, endIndex)` with plain gx.text. */
	override public function replaceText(beginIndex:Int, endIndex:Int, newText:String):Void {
		__clearImeCompositionState();
		__replaceTextInternal(newText, beginIndex, endIndex, false);
	}

	/** Sets the active selection range. */
	override public function setSelection(beginIndex:Int, endIndex:Int):Void {
		__clearVerticalCaretTargetX();
		_textLayout.enableAutoScrollToCaret();
		__setSelectionWithActiveEdge(beginIndex, endIndex);
	}

	/** Applies a `RichTextFormat` to the specified range. */
	public function setTextFormat(format:RichTextFormat, beginIndex:Int = -1, endIndex:Int = -1):Void {
		var maxIndex:Int = length;
		var resolvedBeginIndex:Int = beginIndex;
		var resolvedEndIndex:Int = endIndex;
		if (resolvedBeginIndex == -1) {
			if (resolvedEndIndex == -1) {
				resolvedEndIndex = maxIndex;
			}
			resolvedBeginIndex = 0;
		} else if (resolvedEndIndex == -1) {
			resolvedEndIndex = resolvedBeginIndex + 1;
		}

		if (resolvedBeginIndex == resolvedEndIndex) {
			return;
		}

		if (resolvedBeginIndex < 0 || resolvedEndIndex <= 0 || resolvedEndIndex < resolvedBeginIndex || resolvedBeginIndex >= maxIndex || resolvedEndIndex > maxIndex) {
			throw new RangeError();
		}

		if (format == null) {
			return;
		}

		__clearVerticalCaretTargetX();
		__clearHtmlSource();
		_textEngine.setSpan(format, resolvedBeginIndex, resolvedEndIndex);
		_textLayout.usesCompiledFontMetrics = __usesCompiledFontMetrics();
	}

	public override function getLocalBounds(?out:Rectangle):Rectangle {
		if (out == null) {
			out = new Rectangle();
		}
		return out.setTo(0.0, 0.0, __thisWidth, __thisHeight);
	}

	public override function getLocalBoundsWidth():Float {
		return __thisWidth;
	}

	public override function getLocalBoundsHeight():Float {
		return __thisHeight;
	}

	public override function hitTest(stageX:Float, stageY:Float):gx.display.DisplayObject {
		var local = globalToLocal(stageX, stageY);
		if (!__passesHitTestMaskAndClip(local.x, local.y)) {
			return null;
		}
		return (local.x >= 0.0 && local.y >= 0.0 && local.x <= __thisWidth && local.y <= __thisHeight) ? this : null;
	}

	@:noCompletion
	public override function __hitTestLocal(localX:Float, localY:Float):gx.display.DisplayObject {
		if (!__passesHitTestMaskAndClip(localX, localY)) {
			return null;
		}

		return (localX >= 0.0 && localY >= 0.0 && localX <= __thisWidth && localY <= __thisHeight) ? this : null;
	}

	public override function dispose():Void {
		_teardown();
		if (_textEngine != null) _textEngine.onUpdate.remove(this_onUpdate);
		removeEventListener(Event.ADDED_TO_STAGE, this_onAddedToStage);
		removeEventListener(Event.REMOVED_FROM_STAGE, this_onRemovedFromStage);
		removeEventListener(Event.ENTER_FRAME, this_onEnterFrame);
		removeEventListener(FocusEvent.FOCUS_IN, this_onFocusIn);
		removeEventListener(FocusEvent.FOCUS_OUT, this_onFocusOut);

		__releaseCursor();
		if (__textInputOwner == this) {
			__textInputOwner = null;
		}
		__hideTextContextMenu(this);

		if (_caret != null) {
			_caret.dispose();
			_caret = null;
		}

		if (_textEngine != null) {
			_textEngine.onTextEditRequest = null;
			_textEngine.onTextInputRequest = null;
			_textEngine.onBackspaceRequest = null;
			_textEngine.onDeleteForwardRequest = null;
			_textEngine.onReturnKeyRequest = null;
			_textEngine.onCopyRequest = null;
			_textEngine.onCutRequest = null;
			_textEngine.onPasteRequest = null;
			_textEngine.isTextCompositionActive = null;
		}

		_passwordAdvanceCache = null;
		__clearHtmlParseCache();

		if (_tilemapTextRenderer != null) {
			_tilemapTextRenderer.removeFromParent(false);
			_tilemapTextRenderer.disposeOwnedResources();
			_tilemapTextRenderer = null;
		}

		super.dispose();
	}
}

private final class HtmlTextParseCacheBucket {
	public var stateKey:String;
	public var entries:StringMap<HtmlTextParseCacheEntry>;
	public var entryCount:Int;

	public function new(stateKey:String) {
		this.stateKey = stateKey;
		this.entries = new StringMap();
		this.entryCount = 0;
	}
}

private final class HtmlTextParseCacheEntry {
	public var lastUsedTick:Int;
	public var result:HtmlTextParseResult;

	public function new(lastUsedTick:Int, result:HtmlTextParseResult) {
		this.lastUsedTick = lastUsedTick;
		this.result = result;
	}
}
