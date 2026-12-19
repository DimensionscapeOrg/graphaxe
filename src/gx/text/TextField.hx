package gx.text;

import gx.display.DisplayObject;
import gx.display.DisplayObjectContainer;
import gx.display.IFocusable;
import gx.display.MeshBatch;
import gx.errors.ArgumentError;
import gx.errors.LookupError;
import gx.events.Event;
import gx.events.FocusEvent;
import gx.math.Point;
import gx.math.Rectangle;
import gx.rendering.AntialiasMode;
import gx.runtime.GraphaxeRuntime;
import gx.text._internal.GraphaxeTextMeshRenderer;
import gx.text._internal.TextBackendTools;
import gx.text._internal.TextBackendTools.ResolvedTextFace;
import gx.text._internal.renderer.TilemapTextRenderer;
import gx.text.engine.TextShapingSettings;
import gx.text.engine.TextEngine;
import gx.text.layout.TextLayout;
import gx.rendering.Material;
import gx.textures.TextureSmoothing;
import gx.utils.Align;
import gx.errors.RangeError;

/**
 * Plain-text display and input field built on Graphaxe's shared text backend.
 *
 * `TextField` is the lightweight single-format text surface. It stays on the cheap rendering path
 * for normal labels and promotes internally only when editable selection/input features are needed.
 *
 * @event Event.CHANGE Dispatched when the user has edited the text; what the program does to it is no such change.
 */
class TextField extends DisplayObjectContainer implements IFocusable
{
	private static var sBitmapFonts:Map<String, BitmapFont> = new Map();
	private static var sLiveTextFields:Array<TextField> = [];

	@:allow(gx.text.RichTextField)
	private var _antiAliasType:AntiAliasType = AntiAliasType.NORMAL;
	private var _batchable:Bool = true;
	private var _bitmapGeometry:gx.text._internal.BitmapTextGeometry;
	/** The lines of what is drawn with a bitmap font, none for a field without text; `null` until they are asked for. */
	private var _bitmapLines:Array<TextLineMetrics>;
	@:allow(gx.text.RichTextField)
	private var _format:TextFormat;
	@:allow(gx.text.RichTextField)
	private var _hitArea:Rectangle;
	private var _hitTestPoint:Point;
	@:allow(gx.tests.ApiSmoke)
	@:allow(gx.text.RichTextField)
	private var _meshBatch(get, never):MeshBatch;
	@:allow(gx.text.RichTextField)
	private var _options:TextOptions;
	private var _pixelSnapping:Bool = false;
	@:allow(gx.text.RichTextField)
	private var _renderer:GraphaxeTextMeshRenderer;
	private var _sharedTextEngine:TextEngine;
	private var _sharedTextLayout:TextLayout;
	private var _sharedTextRenderer:TilemapTextRenderer;
	@:allow(gx.text.RichTextField)
	private var _embeddedFontRenderMode:EmbeddedFontRenderMode = EmbeddedFontRenderMode.AUTO;
	private var _resolvedTextFace:ResolvedTextFace;
	private var _usingSharedTextRenderer:Bool = false;
	private var _showBorder:Bool = false;
	private var _tabEnabled:Bool = false;
	private var _text:String;
	@:allow(gx.text.RichTextField)
	private var _textBounds:Rectangle;
	@:allow(gx.text.RichTextField)
	private var _textureSmoothing:TextureSmoothing = TextureSmoothing.NONE;
	private var _gridFitType:GridFitType = GridFitType.defaultGridFitType;
	/** Whether `textureSmoothing` was set (see __vectorTextureSmoothing). */
	private var _textureSmoothingExplicit:Bool = false;
	/** Auto-size the height only, wrapping inside the width that was set (a wrapping Label's field). */
	@:allow(gx.ui.Label)
	private var __fixedWidthAutoSize:Bool = false;
	/** TextLayout's horizontal gutter. */
	private static inline var FIXED_WIDTH_GUTTER:Float = 2.0;
	private var _needsSoftKeyboard:Bool = false;
	private var _plainDisplayAsPassword:Bool = false;
	private var _plainMaxChars:Int = 0;
	private var _plainRestrict:String = null;
	private var _plainSelectable:Bool = false;
	private var _plainType:TextFieldType = TextFieldType.STATIC;
	private var _richProxy:RichTextField;
	private var _composedFormatLayoutRevision:Int = -1;
	private var _incrementalSharedText:Bool = false;
	private var _renderFormat(get, never):TextFormat;
	private inline function get__renderFormat():TextFormat { return _format.__getCommittedFormat(); }
	private var _softKeyboardInputAreaOfInterest:Rectangle = null;

	/** Requested anti-alias mode for glyph rasterization and shaping decisions. */
	public var antiAliasType(get, set):AntiAliasType;
	/** Whether the field should shrink text to fit when possible. */
	public var autoScale(get, set):Bool;
	/** Horizontal auto-size mode. */
	public var autoSize(get, set):TextFieldAutoSize;
	/** Whether the internal renderer may batch with neighboring text. */
	public var batchable(get, set):Bool;
	/** Whether a border should be drawn around the field. */
	public var border(get, set):Bool;
	/** Current caret index for editable/selectable text. */
	public var caretIndex(get, never):Int;
	/** Whether text should render as password bullets. */
	public var displayAsPassword(get, set):Bool;
	/** Preferred embedded-font rendering mode. */
	public var embeddedFontRenderMode(get, set):EmbeddedFontRenderMode;
	/** Shared plain-text format. */
	public var format(get, set):TextFormat;
	/** Whether this field currently owns stage focus. */
	public var isFocused(get, never):Bool;
	/** Whether the field auto-sizes horizontally. */
	public var isHorizontalAutoSize(get, never):Bool;
	/** Whether the field auto-sizes vertically. */
	public var isVerticalAutoSize(get, never):Bool;
	/** Maximum editable character count, or `0` for no limit. */
	public var maxChars(get, set):Int;
	/** Internal text padding in pixels. */
	public var padding(get, set):Float;
	/** Whether output should snap to whole pixels when possible. */
	public var pixelSnapping(get, set):Bool;
	/** Optional material override applied to the rendered text. */
	public var material(get, set):Material;
	/** Whether the field should request a soft keyboard when focused. */
	public var needsSoftKeyboard(get, set):Bool;
	/** Optional input restriction expression. */
	public var restrict(get, set):String;
	/** Whether the text can be selected. */
	public var selectable(get, set):Bool;
	/** Inclusive selection anchor index. */
	public var selectionBeginIndex(get, never):Int;
	/** Exclusive selection end index. */
	public var selectionEndIndex(get, never):Int;
	/** Preferred soft-keyboard input area when supported by the host. */
	public var softKeyboardInputAreaOfInterest(get, set):Rectangle;
	/** Whether the field participates in focus traversal. */
	public var tabEnabled(get, set):Bool;
	/** Plain text contents. */
	public var text(get, set):String;
	/** Measured local text bounds. */
	public var textBounds(get, never):Rectangle;

	/**
		Width of the text itself, ignoring the field it sits in.

		The Flash property, and the same number AIR reports: the widest
		line's advance width, with no padding and no alignment in it. For
		a lone "S" in Carlito at 15pt that is 6.85 on both.

		This exists because `textBounds` was being read for the job and is
		the wrong tool: it is a rectangle *positioned* in the field, so
		alignment and padding are folded into it, and only its size means
		anything on its own.
	**/
	public var textWidth(get, never):Float;

	/**
		Height of the text itself: every line's `ascent + descent + leading`.

		Leading is `TextFormat.leading`, not the face's own line gap --
		which is what Flash does, and what `RichTextFormat` already does
		on native. One line of Carlito at 15pt is 15.0, matching AIR.
	**/
	public var textHeight(get, never):Float;

	/** How many lines the text laid out into. At least 1. */
	public var numLines(get, never):Int;
	/** Texture smoothing used by the rendered output. */
	public var textureSmoothing(get, set):TextureSmoothing;
	/** How glyphs are fitted to the pixel grid (see GridFitType). `GridFitType.defaultGridFitType` to begin with: PIXEL, as in Flash. */
	public var gridFitType(get, set):GridFitType;
	/** Editing mode for the field. */
	public var type(get, set):TextFieldType;
	/** Whether line wrapping is enabled. */
	public var wordWrap(get, set):Bool;

	/**
	 * Creates a plain-text field.
	 *
	 * @param width Initial field width.
	 * @param height Initial field height.
	 * @param text Initial plain text contents.
	 * @param format Optional shared text format.
	 */
	public function new(width:Float = 400.0, height:Float = 200.0, text:String = "", ?format:TextFormat)
	{
		super();
		sLiveTextFields.push(this);
		__watchWebFontsOnce();
		__observesRenderTransform = true;

		_text = text != null ? text : "";
		_hitArea = new Rectangle(0.0, 0.0, width, height);
		_hitTestPoint = new Point();
		_format = format != null ? format.clone() : new TextFormat();
		_options = new TextOptions();
		_textBounds = new Rectangle();

		_format.addEventListener(Event.CHANGE, onFormatChanged);
		_options.addEventListener(Event.CHANGE, onOptionsChanged);

		_renderer = new GraphaxeTextMeshRenderer();
		_renderer.interactive = false;
		_renderer.batchable = _batchable;
		_renderer.contentSmoothing = _textureSmoothing;
		addChild(_renderer);

		recompose();
	}

	/**
	 * Returns a registered bitmap font by name.
	 *
	 * @param name Registered bitmap font name.
	 * @return Bitmap font, or `null` when none is registered.
	 */
	public static function getBitmapFont(name:String):BitmapFont
	{
		if (name == BitmapFont.MINI)
		{
			var miniFont = sBitmapFonts.get(BitmapFont.MINI);
			if (miniFont == null)
			{
				miniFont = new BitmapFont();
				sBitmapFonts.set(BitmapFont.MINI, miniFont);
			}
			return miniFont;
		}

		return sBitmapFonts.get(name);
	}

	/**
	 * Registers a bitmap font for later use by text fields.
	 *
	 * @param bitmapFont Bitmap font to register.
	 * @param name Optional explicit registration name.
	 * @return Final registration name.
	 * @throws ArgumentError If the bitmap font or name is invalid.
	 */
	public static function registerBitmapFont(bitmapFont:BitmapFont, ?name:String):String
	{
		if (bitmapFont == null) throw new ArgumentError("Bitmap font cannot be null.");
		var resolvedName = name != null ? name : bitmapFont.name;
		if (resolvedName == null || resolvedName == "")
		{
			throw new ArgumentError("Bitmap font name cannot be empty.");
		}
		sBitmapFonts.set(resolvedName, bitmapFont);
		return resolvedName;
	}

	/**
	 * Unregisters a bitmap font by name.
	 *
	 * @param name Registration name.
	 * @return Removed bitmap font, or `null` when no font was registered.
	 */
	public static function unregisterBitmapFont(name:String):BitmapFont
	{
		var font = sBitmapFonts.get(name);
		if (font != null) sBitmapFonts.remove(name);
		return font;
	}

	#if (js && html5)
	private static var sWatchingWebFonts:Bool = false;
	#end

	/**
		Redraw every live field once the browser's faces are usable.

		On html5 text is measured and rasterized through canvas2d against
		a CSS font string, and a `@font-face` is not usable the instant the
		page runs -- it loads. Anything shaped before then is rasterized in
		whatever the browser substituted, and that lands in the glyph atlas
		keyed by the face that was *asked* for, so nothing ever invalidates
		it. The text keeps the wrong shapes for the life of the page while
		`document.fonts.check` cheerfully reports the real face as loaded.

		Whether it bites is a race with the network and the disk cache,
		which is why it reads as the font working sometimes.

		The recovery already existed for antialias changes: drop the
		atlases, refresh the live fields. This just gives it the other
		trigger it always needed.
	**/
	private static function __watchWebFontsOnce():Void
	{
		#if (js && html5)
		if (sWatchingWebFonts) return;
		sWatchingWebFonts = true;

		var fonts:Dynamic = untyped js.Browser.document.fonts;
		if (fonts == null) return;

		// `ready` alone is not enough, and believing it was is what made
		// this look fixed when it was not. It settles the loads pending
		// *at the moment it is asked*, and the first field is usually
		// built before the asset layer has injected a single FontFace --
		// so it resolves against an empty set, fires, clears nothing, and
		// the faces arrive afterwards to no announcement.
		//
		// `loadingdone` fires per batch, however late, which is the event
		// that actually means "there are new glyphs to be had".
		if (fonts.addEventListener != null)
		{
			fonts.addEventListener("loadingdone", function(_:Dynamic):Void
			{
				notifyWebFontsLoaded();
			});
		}

		if (fonts.ready != null)
		{
			fonts.ready.then(function(_:Dynamic):Void
			{
				notifyWebFontsLoaded();
			});
		}
		#end
	}

	/**
		Drops cached glyphs and re-shapes every live field.

		Public because a project that loads a face itself -- at runtime,
		from bytes, or after the first frame -- has to be able to say so.
	**/
	public static function notifyWebFontsLoaded():Void
	{
		Font.resetAllGlyphAtlases();
		var liveFields:Array<TextField> = sLiveTextFields.copy();
		for (field in liveFields)
		{
			if (field != null)
			{
				field.__refreshForTextRasterProfileChange();
			}
		}
	}

	public static function notifySceneAntialiasModeChanged(previousMode:AntialiasMode, nextMode:AntialiasMode):Void
	{
		if (TextGlyphRasterizer.getSceneAntialiasRasterProfileKey(previousMode) == TextGlyphRasterizer.getSceneAntialiasRasterProfileKey(nextMode))
		{
			return;
		}

		Font.resetAllGlyphAtlases();
		var liveFields:Array<TextField> = sLiveTextFields.copy();
		for (field in liveFields)
		{
			if (field != null)
			{
				field.__refreshForTextRasterProfileChange();
			}
		}
	}

	public override function dispose():Void
	{
		if (_bitmapGeometry != null) _bitmapGeometry.dispose();
		_bitmapGeometry = null;
		sLiveTextFields.remove(this);
		if (_format != null) _format.removeEventListener(Event.CHANGE, onFormatChanged);
		if (_options != null) _options.removeEventListener(Event.CHANGE, onOptionsChanged);
		_disposeRichProxy();
		if (_sharedTextRenderer != null)
		{
			_sharedTextRenderer.removeFromParent(false);
			_sharedTextRenderer.disposeOwnedResources();
			_sharedTextRenderer = null;
		}
		_sharedTextEngine = null;
		_sharedTextLayout = null;
		if (_renderer != null) _renderer.removeFromParent(true);
		_renderer = null;
		super.dispose();
	}

	public override function getLocalBounds(?out:Rectangle):Rectangle
	{
		if (out == null) out = new Rectangle();
		return out.copyFrom(_hitArea);
	}

	public override function getLocalBoundsWidth():Float
	{
		return _hitArea.width;
	}

	public override function getLocalBoundsHeight():Float
	{
		return _hitArea.height;
	}

	public override function hitTest(stageX:Float, stageY:Float):DisplayObject
	{
		if (!visible || !interactive) return null;
		if (_richProxy != null && _richProxy.parent == this)
		{
			var proxyHit = _richProxy.hitTest(stageX, stageY);
			if (proxyHit != null) return proxyHit;
		}
		var local = globalToLocal(stageX, stageY, _hitTestPoint);
		if (!__passesHitTestMaskAndClip(local.x, local.y)) return null;
		return _hitArea.contains(local.x, local.y) ? this : null;
	}

	@:noCompletion
	public override function __hitTestLocal(localX:Float, localY:Float):DisplayObject
	{
		if (!__passesHitTestMaskAndClip(localX, localY)) return null;
		if (_richProxy != null && _richProxy.parent == this)
		{
			var proxyHit = _richProxy.__hitTestLocal(localX - _richProxy.x, localY - _richProxy.y);
			if (proxyHit != null) return proxyHit;
		}
		return _hitArea.contains(localX, localY) ? this : null;
	}

	public function getTextBounds(?out:Rectangle):Rectangle
	{
		if (out == null) out = new Rectangle();
		// Follow the proxy, the way the `textBounds` property does. The two
		// disagreeing meant the same question answered differently
		// depending on which spelling you used.
		if (_richProxy != null) return _richProxy.getTextBounds(out);
		return out.copyFrom(_textBounds);
	}

	/**
		Metrics for one laid-out line, as Flash reports them.

		`x` is where the line box starts inside the field, so it carries
		the padding and the alignment; the rest describe the line itself.
		Out of range throws `RangeError`, which is what Flash does and
		what `RichTextField` already did.

		@param lineIndex Zero-based line.
		@return The line's metrics.
	**/
	public function getLineMetrics(lineIndex:Int):TextLineMetrics
	{
		// A field that is selectable, input, password, length-capped or
		// restricted lays out through a RichTextField proxy instead of the
		// shared layout, and `_sharedTextLayout` stays null for it. Every
		// measurement here has to follow the text to wherever it actually
		// got laid out, the way `textBounds` already does.
		if (_richProxy != null) return _richProxy.getLineMetrics(lineIndex);
		if (lineIndex < 0) throw new RangeError();
		if (!_usingSharedTextRenderer)
		{
			var measured = _getBitmapLines()[lineIndex];
			if (measured == null) throw new RangeError();
			return new TextLineMetrics(_renderer.x + measured.x, measured.width, measured.height, measured.ascent, measured.descent, measured.leading);
		}

		var line = _sharedTextLayout.getLine(lineIndex);
		if (line == null) throw new RangeError();

		return new TextLineMetrics(_sharedTextLayout.getReportedLineX(line), line.width, line.height, line.ascent, line.descent, line.leading);
	}

	private function get_textWidth():Float
	{
		if (_richProxy != null) return _richProxy.textWidth;
		if (_usingSharedTextRenderer) return _sharedTextLayout.textWidth;
		var widest = 0.0;
		for (line in _getBitmapLines()) if (line.width > widest) widest = line.width;
		return widest;
	}

	private function get_textHeight():Float
	{
		if (_richProxy != null) return _richProxy.textHeight;
		if (_usingSharedTextRenderer) return _sharedTextLayout.getReportedTextHeightValue();
		// As with other fonts, without the leading below the last line
		var height = 0.0, leading = 0.0;
		for (line in _getBitmapLines())
		{
			height += line.height;
			leading = line.leading;
		}
		return height - leading;
	}

	private function get_numLines():Int
	{
		if (_richProxy != null) return _richProxy.numLines;
		if (_usingSharedTextRenderer) return _sharedTextLayout.getLineCount();
		var count = _getBitmapLines().length;
		return count > 0 ? count : 1;
	}

	private function _getBitmapLines():Array<TextLineMetrics>
	{
		if (_bitmapLines == null)
		{
			// All of them, as other fonts' are, though the field may be too low to show each; it is what text is scaled to fit in
			_bitmapLines = _hasNothingToDraw() ? [] : _resolvedTextFace.bitmapFont.measureLines(isHorizontalAutoSize ? 100000.0 : _hitArea.width,
				isVerticalAutoSize || !_options.autoScale ? 100000.0 : _hitArea.height, _text, _renderFormat, _options);
		}
		return _bitmapLines;
	}

	private inline function _hasNothingToDraw():Bool
	{
		return _text == null || _text == "" || _resolvedTextFace == null;
	}

	@:noCompletion
	@:dox(hide)
	public function setRequiresRecomposition():Void
	{
		recompose();
	}

	public function canReceiveFocus():Bool
	{
		return _tabEnabled;
	}

	private function recompose(incrementalText:Bool = false):Void
	{
		if (_richProxy != null) _text = _richProxy.text;
		if (__shouldUseRichProxy())
		{
			_ensureRichProxy();
			_syncRichProxy();
			// What had the focus as a field to look at has it as one to type in
			if (stage != null && stage.focus == this) stage.focus = this;
			_composedFormatLayoutRevision = _format.__layoutRevision;
			return;
		}

		_incrementalSharedText = incrementalText && _richProxy == null && _usingSharedTextRenderer
			&& _sharedTextEngine != null && _composedFormatLayoutRevision == _format.__layoutRevision;
		_disposeRichProxy();
		_resolvedTextFace = TextBackendTools.resolveTextFace(_renderFormat, _embeddedFontRenderMode);
		_useBitmapRenderer();
		if (!incrementalText || _resolvedTextFace == null || !_resolvedTextFace.usesBitmap) {
			_renderer.clear();
			if (_bitmapGeometry != null) _bitmapGeometry.invalidate();
		}
		if (!_incrementalSharedText) _clearSharedTextRenderer();
		_textBounds.setTo(0.0, 0.0, 0.0, 0.0);
		_bitmapLines = null;

		if (_hasNothingToDraw())
		{
			_renderer.clear();
			if (_bitmapGeometry != null) _bitmapGeometry.invalidate();
			_clearSharedTextRenderer();
			_incrementalSharedText = false;
			if (isHorizontalAutoSize) _hitArea.width = 0.0;
			if (isVerticalAutoSize) _hitArea.height = 0.0;
			updateBorder();
			_composedFormatLayoutRevision = _format.__layoutRevision;
			return;
		}

		if (_resolvedTextFace.usesBitmap) {
			_clearSharedTextRenderer();
			_incrementalSharedText = false;
			_composeBitmapText(_resolvedTextFace.bitmapFont);
		} else {
			_composeSharedText();
		}

		updateBorder();
		_composedFormatLayoutRevision = _format.__layoutRevision;
	}

	private function __refreshForTextRasterProfileChange():Void
	{
		if (Std.isOfType(this, RichTextField))
		{
			@:privateAccess cast(this, RichTextField).__invalidateForTextRasterProfileChange();
			return;
		}

		if (_richProxy != null)
		{
			@:privateAccess _richProxy.__invalidateForTextRasterProfileChange();
			return;
		}

		recompose();
	}

	private inline function __shouldUseRichProxy():Bool
	{
		return !Std.isOfType(this, RichTextField)
			&& (_plainType == TextFieldType.INPUT
				|| _plainSelectable
				|| _plainDisplayAsPassword
				|| _plainMaxChars > 0
				|| _plainRestrict != null);
	}

	private function _ensureRichProxy():Void
	{
		if (_richProxy != null) return;
		_richProxy = new RichTextField();
		_richProxy.interactive = interactive;
		// The Tab key stops at this field, which hands the focus on
		_richProxy.tabEnabled = false;
		_richProxy.addEventListener(Event.CHANGE, onProxyChanged);
		_richProxy.addEventListener(FocusEvent.FOCUS_IN, onProxyFocusChanged);
		_richProxy.addEventListener(FocusEvent.FOCUS_OUT, onProxyFocusChanged);
		addChild(_richProxy);
	}

	private function onProxyChanged(event:Event):Void
	{
		_text = _richProxy.text;
		dispatchEventWith(Event.CHANGE);
	}

	private function onProxyFocusChanged(event:FocusEvent):Void
	{
		dispatchEvent(new FocusEvent(event.type, event.relatedObject));
	}

	private override function __getFocusTarget():DisplayObject
	{
		return _richProxy != null ? _richProxy : this;
	}

	private function _disposeRichProxy():Void
	{
		if (_richProxy == null) return;
		_text = _richProxy.text;
		_richProxy.removeFromParent(true);
		_richProxy = null;
		_useBitmapRenderer();
	}

	private function _syncRichProxy():Void
	{
		if (_richProxy == null) return;
		if (_renderer != null) _renderer.visible = false;
		if (_sharedTextRenderer != null) _sharedTextRenderer.visible = false;
		_richProxy.visible = true;
		_richProxy.interactive = interactive;
		_richProxy.width = _hitArea.width;
		_richProxy.height = _hitArea.height;
		_richProxy.defaultTextFormat = TextBackendTools.toRichTextFormat(_renderFormat);
		_richProxy.text = _text;
		_richProxy.autoSize = _options.autoSize;
		_richProxy.wordWrap = _options.wordWrap;
		_richProxy.border = _showBorder;
		_richProxy.antiAliasType = _antiAliasType;
		if (_textureSmoothingExplicit) _richProxy.textureSmoothing = _textureSmoothing;
		_richProxy.gridFitType = _gridFitType;
		_richProxy.embeddedFontRenderMode = _embeddedFontRenderMode;
		_richProxy.needsSoftKeyboard = _needsSoftKeyboard;
		_richProxy.softKeyboardInputAreaOfInterest = _softKeyboardInputAreaOfInterest;
		_richProxy.type = _plainType;
		_richProxy.selectable = _plainSelectable;
		_richProxy.displayAsPassword = _plainDisplayAsPassword;
		_richProxy.maxChars = _plainMaxChars;
		_richProxy.restrict = _plainRestrict;
		_textBounds.copyFrom(_richProxy.textBounds);
	}

	private function _composeBitmapText(bitmapFont:BitmapFont):Void {
		var composeWidth = isHorizontalAutoSize ? 100000.0 : _hitArea.width;
		var composeHeight = isVerticalAutoSize ? 100000.0 : _hitArea.height;

		if (_bitmapGeometry == null) _bitmapGeometry = new gx.text._internal.BitmapTextGeometry();
		// The font's own smoothing, unless the field was given one.
		var smoothing:TextureSmoothing = _textureSmoothingExplicit ? _textureSmoothing : bitmapFont.smoothing;
		_renderer.contentSmoothing = smoothing;
		bitmapFont.fillRenderer(_renderer, composeWidth, composeHeight, _text, _renderFormat, _options, _textBounds, smoothing, _bitmapGeometry);

		if (isHorizontalAutoSize)
		{
			_renderer.x = -_textBounds.x;
			_hitArea.width = _textBounds.width;
			_textBounds.x = 0.0;
		}
		else
		{
			_renderer.x = 0.0;
		}

		if (isVerticalAutoSize)
		{
			_renderer.y = -_textBounds.y;
			_hitArea.height = _textBounds.height;
			_textBounds.y = 0.0;
		}
		else
		{
			_renderer.y = 0.0;
		}

		// No re-adding the renderer offset here. When auto-sizing, the
		// renderer was just moved so the text starts at zero and the zero
		// above is already the answer; when not, the offset is zero and
		// adding it did nothing. It was only ever wrong or a no-op.
	}

	private function _composeSharedText():Void {
		_ensureSharedTextRenderer();
		_useSharedTextRenderer();
		_sharedTextRenderer.setEmbeddedFontRenderMode(_embeddedFontRenderMode);
		_sharedTextRenderer.setTextureSmoothing(__vectorTextureSmoothing());
		_sharedTextRenderer.setGridFitType(_gridFitType);
		_sharedTextRenderer.pixelSnapping = _pixelSnapping;
		_sharedTextEngine.setShapingSettings(__getSharedTextShapingSettings());
		var richFormat:RichTextFormat = TextBackendTools.toRichTextFormat(_renderFormat);
		if (_incrementalSharedText) {
			var previousFormat = _sharedTextEngine.getDefaultFormat();
			if (!RichTextFormat.equals(previousFormat, richFormat) || previousFormat.__fontCacheKey != richFormat.__fontCacheKey)
				_incrementalSharedText = false;
		}
		var composeWidth:Float = __sharedComposeWidth();
		var composeHeight:Float = __sharedComposeHeight();

		_sharedTextEngine.setDefaultFormat(richFormat);
		if (_incrementalSharedText) _sharedTextEngine.__setPlainTextIncremental(_text);
		else _sharedTextEngine.setText(_text);
		_sharedTextLayout.antiAliasType = _antiAliasType;
		_sharedTextLayout.wordWrap = _options.wordWrap;
		_sharedTextLayout.multiline = true;
		_sharedTextLayout.setLineWidth(composeWidth);
		_sharedTextLayout.setFieldHeight(composeHeight);
		// Refresh paragraphs before consuming the dirty range; their incremental cache uses it too.
		_sharedTextEngine.getParagraphs();
		var dirty = _sharedTextEngine.consumeContentDirtyInfo();
		if (_incrementalSharedText && dirty != null)
			_sharedTextLayout.layout(dirty.startIndex, dirty.reuseOldStartIndex, dirty.reuseNewStartIndex, dirty.changeStartIndex);
		else _sharedTextLayout.layout();
		var startLine = _incrementalSharedText ? _sharedTextLayout.lastLayoutStartLineIndex : 0;
		_incrementalSharedText = false;
		_sharedTextRenderer.setTextColor(richFormat.__resolvedColor);
		_sharedTextRenderer.contentOffsetX = 0.0;
		__drawSharedText(startLine);

		// The content box: the text plus Flash's gutter on both edges, which
		// is what an auto-sized field measures to and what alignment
		// positions. Deliberately not the text's own box.
		var rawBounds:Rectangle = _measureSharedTextBounds();
		if (isHorizontalAutoSize)
		{
			_sharedTextRenderer.x = _snapSharedRendererCoordinate(-rawBounds.x);
			_hitArea.width = rawBounds.width;
		}
		else
		{
			_sharedTextRenderer.x = _snapSharedRendererCoordinate(__fixedWidthAutoSize ? -FIXED_WIDTH_GUTTER : 0.0);
		}

		if (isVerticalAutoSize)
		{
			_sharedTextRenderer.y = _snapSharedRendererCoordinate(-rawBounds.y);
			_hitArea.height = rawBounds.height;
		}
		else
		{
			var contentHeight:Float = rawBounds.height;
			var targetY:Float = switch (TextBackendTools.resolveVerticalAlign(_renderFormat))
			{
				case Align.BOTTOM: _hitArea.height - contentHeight;
				case Align.CENTER: (_hitArea.height - contentHeight) * 0.5;
				default: 0.0;
			};
			_sharedTextRenderer.y = _snapSharedRendererCoordinate(targetY - rawBounds.y);
		}

		// And this is the text's own box: the ink, moved to wherever the
		// renderer was put. Reporting the content box here instead was the
		// bug -- it stood a gutter too tall at each edge, and its y had the
		// renderer offset counted once when it was computed and again when
		// it was added, so centred text was reported at twice its depth.
		var inkBounds:Rectangle = _measureSharedTextInkBounds();
		_textBounds.setTo(inkBounds.x + _sharedTextRenderer.x, inkBounds.y + _sharedTextRenderer.y, inkBounds.width, inkBounds.height);

		_sharedTextRenderer.width = _hitArea.width;
		_sharedTextRenderer.height = _hitArea.height;
	}

	private function __sharedComposeWidth():Float {
		// A wrapping Label's field spans its whole width without Flash's gutter, so its text sits
		// where an auto-width label's does (that one drops the gutter by measuring to the text).
		return isHorizontalAutoSize ? 100000.0 : __fixedWidthAutoSize ? _hitArea.width + FIXED_WIDTH_GUTTER * 2.0 : _hitArea.width;
	}

	private function __sharedComposeHeight():Float {
		return isVerticalAutoSize ? 100000.0 : _hitArea.height;
	}

	/** Draws what is laid out, from a line of it on. */
	private function __drawSharedText(startLine:Int = 0):Void {
		// Auto-sized fields often start at width 0, and are laid out in a box far larger than they come out: what
		// the renderer takes to be out of sight is judged by that.
		_sharedTextRenderer.width = __sharedComposeWidth();
		_sharedTextRenderer.height = __sharedComposeHeight();
		_sharedTextRenderer.precacheTextLayout(_sharedTextLayout, startLine);
		_sharedTextRenderer.drawTextLayout(_sharedTextLayout, startLine);
		_sharedTextRenderer.width = _hitArea.width;
		_sharedTextRenderer.height = _hitArea.height;
	}

	/** The text's own box, with nothing added: where the ink actually is. */
	private function _measureSharedTextInkBounds():Rectangle {
		if (_sharedTextLayout == null || _sharedTextLayout.lineBoxes == null || _sharedTextLayout.lineBoxes.length == 0) {
			return new Rectangle();
		}

		var minX:Float = Math.POSITIVE_INFINITY;
		var minY:Float = Math.POSITIVE_INFINITY;
		var maxX:Float = Math.NEGATIVE_INFINITY;
		var maxY:Float = Math.NEGATIVE_INFINITY;
		for (line in _sharedTextLayout.lineBoxes) {
			if (line == null) {
				continue;
			}

			var lineTop:Float = line.baselineY - line.ascent;
			var lineBottom:Float = lineTop + (line.ascent + line.descent > 0.0 ? line.ascent + line.descent : line.height);
			var lineRight:Float = line.x + line.fullWidth;
			if (line.x < minX) minX = line.x;
			if (lineTop < minY) minY = lineTop;
			if (lineRight > maxX) maxX = lineRight;
			if (lineBottom > maxY) maxY = lineBottom;
		}

		if (!Math.isFinite(minX) || !Math.isFinite(minY) || !Math.isFinite(maxX) || !Math.isFinite(maxY)) {
			return new Rectangle();
		}

		return new Rectangle(minX, minY, maxX - minX, maxY - minY);
	}

	/**
		The content box: the ink plus Flash's gutter above and below.

		A field laid out at the top already carries the gutter in `minY`,
		and this mirrors it underneath, so an auto-sized field ends up
		`textHeight + 4` tall the way Flash's does and a top-aligned line
		keeps its gutter. Use this to size and place; use
		`_measureSharedTextInkBounds` to answer where the text is.
	**/
	private function _measureSharedTextBounds():Rectangle {
		var ink:Rectangle = _measureSharedTextInkBounds();
		if (ink.width == 0.0 && ink.height == 0.0) return ink;

		var verticalPadding:Float = ink.y > 0.0 ? ink.y : 0.0;
		return new Rectangle(ink.x, ink.y - verticalPadding, ink.width, ink.height + (verticalPadding * 2.0));
	}

	private inline function _snapSharedRendererCoordinate(value:Float):Float {
		if (!_pixelSnapping) {
			return value;
		}

		var runtime:GraphaxeRuntime = GraphaxeRuntime.current;
		var snapScale:Float = runtime != null && runtime.config != null ? runtime.config.contentScaleFactor : 1.0;
		if (snapScale <= 0.0) {
			return value;
		}

		return Math.round(value * snapScale) / snapScale;
	}

	private function _ensureSharedTextRenderer():Void {
		if (_sharedTextRenderer != null) {
			return;
		}

		_sharedTextEngine = new TextEngine();
		_sharedTextEngine.setShapingSettings(__getSharedTextShapingSettings());
		_sharedTextLayout = new TextLayout(_sharedTextEngine, _hitArea.width, _hitArea.height, 1.0, true, true, _antiAliasType);
		_sharedTextRenderer = new TilemapTextRenderer(_hitArea.width, _hitArea.height);
		_sharedTextRenderer.interactive = false;
		_sharedTextRenderer.pixelSnapping = _pixelSnapping;
		_sharedTextRenderer.visible = false;
		addChild(_sharedTextRenderer);
	}

	private function _clearSharedTextRenderer():Void {
		if (_sharedTextRenderer == null) {
			return;
		}

		_sharedTextRenderer.clearTextTiles();
		_sharedTextRenderer.clearSelectionTiles();
		_sharedTextRenderer.clearUnderlineTiles();
		_sharedTextRenderer.clearExtensionTiles();
		_sharedTextRenderer.hideBorder();
		_sharedTextRenderer.hideBackground();
	}

	private inline function _useBitmapRenderer():Void {
		_usingSharedTextRenderer = false;
		if (_renderer != null) {
			_renderer.visible = true;
		}
		if (_sharedTextRenderer != null) {
			_sharedTextRenderer.visible = false;
		}
	}

	// Glyphs follow where the field lands on the screen (TilemapTextRenderer.setDevicePlacement).
	override private function __onRenderTransform(world:Null<gx.math.Matrix>):Void
	{
		if (_richProxy == null && _usingSharedTextRenderer && _sharedTextRenderer != null && _sharedTextRenderer.setDevicePlacement(world)) __drawSharedText();
	}

	private inline function _useSharedTextRenderer():Void {
		_usingSharedTextRenderer = true;
		if (_renderer != null) {
			_renderer.visible = false;
		}
		if (_sharedTextRenderer != null) {
			_sharedTextRenderer.visible = true;
			_sharedTextRenderer.width = _hitArea.width;
			_sharedTextRenderer.height = _hitArea.height;
		}
	}

	private function updateBorder():Void
	{
		var format = _renderFormat;
		var color = format.color != null ? format.color : 0x0;
		if (_sharedTextRenderer != null)
		{
			if (_showBorder)
			{
				_sharedTextRenderer.showBorder(_hitArea.width, _hitArea.height, color);
			}
			else
			{
				_sharedTextRenderer.hideBorder();
			}
		}

		if (_renderer != null) _renderer.clearOverlayRects();
		if (!_showBorder || _renderer == null || _usingSharedTextRenderer) return;

		var rightX = _hitArea.width > 0.0 ? _hitArea.width - 1.0 : 0.0;
		var bottomY = _hitArea.height > 0.0 ? _hitArea.height - 1.0 : 0.0;

		_renderer.addOverlayRect(0.0, 0.0, _hitArea.width, 1.0, color);
		_renderer.addOverlayRect(0.0, bottomY, _hitArea.width, 1.0, color);
		_renderer.addOverlayRect(0.0, 0.0, 1.0, _hitArea.height, color);
		_renderer.addOverlayRect(rightX, 0.0, 1.0, _hitArea.height, color);
	}

	private function onFormatChanged(event:Event):Void
	{
		if (_richProxy == null && !__shouldUseRichProxy() && !Std.isOfType(this, RichTextField)
			&& _composedFormatLayoutRevision == _format.__layoutRevision) {
			var color = _format.color != null ? _format.color : 0x0;
			if (_usingSharedTextRenderer && _sharedTextRenderer != null) {
				_sharedTextEngine.__setUniformColor(color);
				_sharedTextRenderer.recolorText(color);
				if (_showBorder) _sharedTextRenderer.updateBorder(color);
			} else if (_renderer != null) {
				_renderer.setTextColor(color);
			}
		} else recompose();
	}

	private function onOptionsChanged(event:Event):Void
	{
		recompose();
	}

	private function get_text():String
	{
		return _richProxy != null ? _richProxy.text : _text;
	}

	private function set_text(value:String):String
	{
		if (value == null) value = "";
		if (get_text() == value) return value;
		_text = value;
		if (_richProxy != null) _richProxy.text = value;
		recompose(true);
		return value;
	}

	private function get_format():TextFormat
	{
		return _format;
	}

	private function set_format(value:TextFormat):TextFormat
	{
		_format.copyFrom(value != null ? value : new TextFormat());
		return value;
	}

	private function get__meshBatch():MeshBatch
	{
		return _renderer != null ? _renderer.primaryContentBatch : null;
	}

	private function get_border():Bool
	{
		return _showBorder;
	}

	private function get_embeddedFontRenderMode():EmbeddedFontRenderMode
	{
		return _embeddedFontRenderMode;
	}

	private function set_embeddedFontRenderMode(value:EmbeddedFontRenderMode):EmbeddedFontRenderMode
	{
		var resolvedValue:EmbeddedFontRenderMode = value == null ? EmbeddedFontRenderMode.AUTO : value;
		if (_embeddedFontRenderMode == resolvedValue) return _embeddedFontRenderMode;
		_embeddedFontRenderMode = resolvedValue;
		recompose();
		return _embeddedFontRenderMode;
	}

	private function set_border(value:Bool):Bool
	{
		if (_showBorder == value) return value;
		_showBorder = value;
		if (_richProxy != null) _richProxy.border = value;
		else updateBorder();
		__setRenderDirty();
		return value;
	}

	private function get_autoScale():Bool
	{
		return _options.autoScale;
	}

	private function set_autoScale(value:Bool):Bool
	{
		return _options.autoScale = value;
	}

	private function get_autoSize():TextFieldAutoSize
	{
		return _options.autoSize;
	}

	private function set_autoSize(value:TextFieldAutoSize):TextFieldAutoSize
	{
		return _options.autoSize = value;
	}

	private function get_wordWrap():Bool
	{
		return _options.wordWrap;
	}

	private function set_wordWrap(value:Bool):Bool
	{
		return _options.wordWrap = value;
	}

	private function get_padding():Float
	{
		return _options.padding;
	}

	private function set_padding(value:Float):Float
	{
		return _options.padding = value;
	}

	private function get_batchable():Bool
	{
		return _batchable;
	}

	private function get_antiAliasType():AntiAliasType
	{
		return _antiAliasType;
	}

	private function set_antiAliasType(value:AntiAliasType):AntiAliasType
	{
		var resolvedValue:AntiAliasType = __resolveRequestedAntiAliasType(value);
		if (_antiAliasType == resolvedValue) return _antiAliasType;
		_antiAliasType = resolvedValue;
		__onAntiAliasTypeChanged();
		return _antiAliasType;
	}

	private function set_batchable(value:Bool):Bool
	{
		if (_batchable == value) return value;
		_batchable = value;
		if (_renderer != null) _renderer.batchable = value;
		return value;
	}

	private function get_pixelSnapping():Bool
	{
		return _pixelSnapping;
	}

	private function set_pixelSnapping(value:Bool):Bool
	{
		if (_pixelSnapping == value) return value;
		_pixelSnapping = value;
		if (_sharedTextRenderer != null) _sharedTextRenderer.pixelSnapping = value;
		recompose();
		return value;
	}

	private function get_material():Material
	{
		return _renderer != null ? _renderer.contentMaterial : null;
	}

	private function set_material(value:Material):Material
	{
		if (_renderer != null) return _renderer.contentMaterial = value;
		return value;
	}

	/**
		Sampling for vector glyph pages (rasterized outlines, not bitmap fonts): NONE unless set. The
		renderer rasterizes glyphs at the size they're drawn and places them on whole pixels of the screen,
		so each appears exactly as rasterized; when it can't (a field that's turned, projected or growing)
		it samples smoothly instead.
	**/
	@:noCompletion private inline function __vectorTextureSmoothing():TextureSmoothing
	{
		return _textureSmoothingExplicit ? _textureSmoothing : TextureSmoothing.NONE;
	}

	function get_textureSmoothing():TextureSmoothing
	{
		return _textureSmoothing;
	}

	function set_textureSmoothing(value:TextureSmoothing):TextureSmoothing
	{
		var resolvedValue:TextureSmoothing = TextureSmoothing.resolve(value);
		var wasExplicit:Bool = _textureSmoothingExplicit;
		_textureSmoothingExplicit = true;
		if (_textureSmoothing == resolvedValue && wasExplicit) return _textureSmoothing;
		_textureSmoothing = resolvedValue;
		__onTextureSmoothingChanged();
		return _textureSmoothing;
	}

	function get_gridFitType():GridFitType
	{
		return _gridFitType;
	}

	function set_gridFitType(value:GridFitType):GridFitType
	{
		if (!GridFitType.isValid(value)) throw new ArgumentError('gridFitType must be "none", "pixel" or "subpixel".');
		if (_gridFitType == value) return _gridFitType;
		_gridFitType = value;
		__onGridFitTypeChanged();
		return _gridFitType;
	}

	override private function get_width():Float
	{
		return _hitArea.width;
	}

	override private function set_width(value:Float):Float
	{
		if (_hitArea.width == value) return value;
		_hitArea.width = value;
		if (_sharedTextLayout != null) _sharedTextLayout.setLineWidth(value);
		if (_sharedTextRenderer != null) _sharedTextRenderer.width = value;
		recompose();
		return value;
	}

	override private function get_height():Float
	{
		return _hitArea.height;
	}

	override private function set_height(value:Float):Float
	{
		if (_hitArea.height == value) return value;
		_hitArea.height = value;
		if (_sharedTextLayout != null) _sharedTextLayout.setFieldHeight(value);
		if (_sharedTextRenderer != null) _sharedTextRenderer.height = value;
		recompose();
		return value;
	}

	private function get_textBounds():Rectangle
	{
		if (_richProxy != null) return _richProxy.textBounds;
		return getTextBounds();
	}

	private function get_needsSoftKeyboard():Bool
	{
		return _needsSoftKeyboard;
	}

	private function set_needsSoftKeyboard(value:Bool):Bool
	{
		_needsSoftKeyboard = value;
		if (_richProxy != null) _richProxy.needsSoftKeyboard = value;
		return value;
	}

	private function get_softKeyboardInputAreaOfInterest():Rectangle
	{
		return _softKeyboardInputAreaOfInterest;
	}

	private function set_softKeyboardInputAreaOfInterest(value:Rectangle):Rectangle
	{
		_softKeyboardInputAreaOfInterest = value != null ? value.clone() : null;
		if (_richProxy != null) _richProxy.softKeyboardInputAreaOfInterest = _softKeyboardInputAreaOfInterest;
		return value;
	}

	private function get_tabEnabled():Bool
	{
		return _tabEnabled;
	}

	private function set_tabEnabled(value:Bool):Bool
	{
		_tabEnabled = value;
		return value;
	}

	private function get_isFocused():Bool
	{
		return stage != null && stage.focus == __getFocusTarget();
	}

	private function get_type():TextFieldType
	{
		return _richProxy != null ? _richProxy.type : _plainType;
	}

	private function set_type(value:TextFieldType):TextFieldType
	{
		var resolvedValue:TextFieldType = value == null ? TextFieldType.STATIC : value;
		if (_plainType == resolvedValue) return _plainType;
		_plainType = resolvedValue;
		recompose();
		return _plainType;
	}

	private function get_selectable():Bool
	{
		return _richProxy != null ? _richProxy.selectable : _plainSelectable;
	}

	private function set_selectable(value:Bool):Bool
	{
		if (_plainSelectable == value) return value;
		_plainSelectable = value;
		recompose();
		return value;
	}

	private function get_displayAsPassword():Bool
	{
		return _richProxy != null ? _richProxy.displayAsPassword : _plainDisplayAsPassword;
	}

	private function set_displayAsPassword(value:Bool):Bool
	{
		if (_plainDisplayAsPassword == value) return value;
		_plainDisplayAsPassword = value;
		recompose();
		return value;
	}

	private function get_maxChars():Int
	{
		return _richProxy != null ? _richProxy.maxChars : _plainMaxChars;
	}

	private function set_maxChars(value:Int):Int
	{
		if (_plainMaxChars == value) return value;
		_plainMaxChars = value;
		recompose();
		return value;
	}

	private function get_restrict():String
	{
		return _richProxy != null ? _richProxy.restrict : _plainRestrict;
	}

	private function set_restrict(value:String):String
	{
		if (_plainRestrict == value) return value;
		_plainRestrict = value;
		recompose();
		return value;
	}

	private function get_caretIndex():Int
	{
		return _richProxy != null ? _richProxy.caretIndex : 0;
	}

	private function get_selectionBeginIndex():Int
	{
		return _richProxy != null ? _richProxy.selectionBeginIndex : 0;
	}

	private function get_selectionEndIndex():Int
	{
		return _richProxy != null ? _richProxy.selectionEndIndex : 0;
	}

	private function get_isHorizontalAutoSize():Bool
	{
		return _options.autoSize != TextFieldAutoSize.NONE && !__fixedWidthAutoSize;
	}

	private function get_isVerticalAutoSize():Bool
	{
		return _options.autoSize != TextFieldAutoSize.NONE;
	}

	/** Requests the host soft keyboard when supported by the active platform. */
	public function requestSoftKeyboard():Bool
	{
		if (_richProxy == null && _plainType == TextFieldType.INPUT) recompose();
		if (_richProxy != null) return _richProxy.requestSoftKeyboard();
		return false;
	}

	/**
	 * Appends plain text to the end of the field.
	 *
	 * @param newText Text to append.
	 */
	public function appendText(newText:String):Void
	{
		if (_richProxy != null)
		{
			_richProxy.appendText(newText);
			_text = _richProxy.text;
			return;
		}

		text = get_text() + (newText == null ? "" : newText);
	}

	/**
	 * Replaces the current selection or inserts at the caret when the selection is collapsed.
	 *
	 * @param value Replacement text.
	 */
	public function replaceSelectedText(value:String):Void
	{
		if (_richProxy != null)
		{
			_richProxy.replaceSelectedText(value);
			_text = _richProxy.text;
			return;
		}

		appendText(value);
	}

	/**
	 * Replaces a text range.
	 *
	 * @param beginIndex Inclusive begin index.
	 * @param endIndex Exclusive end index.
	 * @param newText Replacement text.
	 */
	public function replaceText(beginIndex:Int, endIndex:Int, newText:String):Void
	{
		if (_richProxy != null)
		{
			_richProxy.replaceText(beginIndex, endIndex, newText);
			_text = _richProxy.text;
			return;
		}

		var resolvedStart:Int = beginIndex < 0 ? 0 : beginIndex;
		var resolvedEnd:Int = endIndex < 0 ? 0 : endIndex;
		if (resolvedEnd < resolvedStart)
		{
			var swap = resolvedStart;
			resolvedStart = resolvedEnd;
			resolvedEnd = swap;
		}
		if (resolvedStart > _text.length) resolvedStart = _text.length;
		if (resolvedEnd > _text.length) resolvedEnd = _text.length;
		text = _text.substring(0, resolvedStart) + (newText == null ? "" : newText) + _text.substring(resolvedEnd);
	}

	/**
	 * Sets the active selection range.
	 *
	 * @param beginIndex Inclusive begin index.
	 * @param endIndex Exclusive end index.
	 */
	public function setSelection(beginIndex:Int, endIndex:Int):Void
	{
		_plainSelectable = true;
		if (_richProxy == null) recompose();
		_ensureRichProxy();
		_syncRichProxy();
		_richProxy.setSelection(beginIndex, endIndex);
		_text = _richProxy.text;
	}

	@:allow(gx.text.RichTextField)
	private inline function __setRenderDirty():Void
	{
		invalidateRenderState();
	}

	private inline function __resolveRequestedAntiAliasType(value:AntiAliasType):AntiAliasType
	{
		return value == null ? AntiAliasType.NORMAL : value;
	}

	private inline function __getSharedTextShapingSettings():TextShapingSettings
	{
		return new TextShapingSettings(_antiAliasType);
	}

	function __onAntiAliasTypeChanged():Void
	{
		recompose();
	}

	function __onTextureSmoothingChanged():Void
	{
		if (_renderer != null)
		{
			_renderer.contentSmoothing = _textureSmoothing;
		}
		if (_sharedTextRenderer != null)
		{
			_sharedTextRenderer.setTextureSmoothing(__vectorTextureSmoothing());
			if (_sharedTextRenderer.textureSmoothingRequiresRedraw) recompose();
		}
		if (_richProxy != null && _textureSmoothingExplicit) _richProxy.textureSmoothing = _textureSmoothing;
		__setRenderDirty();
	}

	function __onGridFitTypeChanged():Void
	{
		if (_sharedTextRenderer != null && _sharedTextRenderer.setGridFitType(_gridFitType) && _usingSharedTextRenderer && _richProxy == null) __drawSharedText();
		if (_richProxy != null) _richProxy.gridFitType = _gridFitType;
		__setRenderDirty();
	}
}
