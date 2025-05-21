package gx.text._internal.html5;

import gx.text.RichTextField;

#if (js && html5)
import js.Browser;
import js.html.Event;
import js.html.TextAreaElement;
import gx.math.Rectangle;
import gx.text.RichTextFormat;
#end

#if (js && html5)
@:access(gx.text.RichTextField)
@:access(gx.text.RichTextFormat)
final class Html5DomTextBridge {
	private var _field:RichTextField;
	private var _element:TextAreaElement;
	private var _active:Bool = false;
	private var _interactive:Bool = false;
	private var _isComposing:Bool = false;
	private var _synchronizingFromField:Bool = false;
	private var _synchronizingFromDom:Bool = false;
	private var _suppressBlur:Bool = false;
	private var _windowX:Float = 0.0;
	private var _windowY:Float = 0.0;
	private var _windowWidth:Float = 0.0;
	private var _windowHeight:Float = 0.0;

	public function new(field:RichTextField) {
		_field = field;
	}

	public inline function isActive():Bool {
		return _active && _element != null && _element.parentNode != null;
	}

	public function activate(interactive:Bool = true):Void {
		var window = _field.stage != null ? _field.stage.window : null;
		var windowElement = window != null ? window.element : null;
		if (_field.stage == null || windowElement == null) {
			return;
		}

		_ensureElement();
		if (_element.parentNode == null) {
			windowElement.appendChild(_element);
		}

		_active = true;
		_interactive = interactive;
		syncFromField();
		focus();
	}

	public function deactivate():Void {
		if (_element == null) {
			_active = false;
			_interactive = false;
			_isComposing = false;
			return;
		}

		_active = false;
		_interactive = false;
		_isComposing = false;
		_suppressBlur = true;
		_element.blur();
		_suppressBlur = false;
		if (_element.parentNode != null) {
			_element.parentNode.removeChild(_element);
		}
	}

	public function focus():Void {
		if (!isActive()) {
			return;
		}

		_element.focus();
		_syncSelectionFromField();
	}

	public function syncFromField():Void {
		if (!isActive()) {
			return;
		}

		_applyStyleFromField();
		if (_isComposing) {
			return;
		}
		_syncValueFromField();
		_syncSelectionFromField();
	}

	public inline function containsWindowPoint(windowX:Float, windowY:Float):Bool {
		return isActive()
			&& windowX >= _windowX
			&& windowX < _windowX + _windowWidth
			&& windowY >= _windowY
			&& windowY < _windowY + _windowHeight;
	}

	private function _ensureElement():Void {
		if (_element != null) {
			return;
		}

		_element = cast Browser.document.createElement("textarea");
		_element.wrap = "soft";
		_element.spellcheck = false;
		_element.autocomplete = "off";
		untyped _element.autocapitalize = "off";
		untyped _element.autocorrect = "off";
		_element.style.position = "absolute";
		_element.style.background = "transparent";
		_element.style.border = "none";
		_element.style.outline = "none";
		_element.style.resize = "none";
		_element.style.overflow = "hidden";
		_element.style.padding = "0";
		_element.style.margin = "0";
		// Keep the browser editor fully invisible so native selection/context-menu
		// behavior does not paint a second text layer over the custom renderer.
		_element.style.opacity = "0";
		_element.style.color = "transparent";
		_element.style.caretColor = "transparent";
		_element.style.zIndex = "2147483646";
		untyped _element.style.pointerEvents = "auto";
		untyped _element.style.webkitTextFillColor = "transparent";
		untyped _element.style.webkitUserSelect = "text";
		untyped _element.style.userSelect = "text";

		_element.addEventListener("input", _onInput, true);
		_element.addEventListener("select", _onSelectionChange, true);
		_element.addEventListener("keyup", _onSelectionChange, true);
		_element.addEventListener("mouseup", _onSelectionChange, true);
		_element.addEventListener("blur", _onBlur, true);
		_element.addEventListener("compositionstart", _onCompositionStart, true);
		_element.addEventListener("compositionupdate", _onCompositionUpdate, true);
		_element.addEventListener("compositionend", _onCompositionEnd, true);
	}

	private function _applyStyleFromField():Void {
		var stage = _field.stage;
		if (stage == null) {
			return;
		}

		var bounds:Rectangle = _field.getBounds(stage);
		if (bounds == null) {
			return;
		}

		var scale:Float = stage.window != null ? stage.window.scale : 1.0;
		_windowX = bounds.x / scale;
		_windowY = bounds.y / scale;
		_windowWidth = Math.max(1.0, bounds.width / scale);
		_windowHeight = Math.max(1.0, bounds.height / scale);

		var style = _element.style;
		style.left = _windowX + "px";
		style.top = _windowY + "px";
		style.width = _windowWidth + "px";
		style.height = _windowHeight + "px";
		style.font = Html5TextTools.getCssFont(_field.defaultTextFormat);
		style.lineHeight = _resolveLineHeight(_field.defaultTextFormat) + "px";
		style.textAlign = _resolveTextAlign(_field.defaultTextFormat);
		style.whiteSpace = _field.multiline ? "pre-wrap" : "pre";
		untyped style.pointerEvents = _interactive ? "auto" : "none";

		if (_field.multiline) {
			_element.wrap = _field.wordWrap ? "soft" : "off";
		} else {
			_element.wrap = "off";
		}
	}

	private function _syncValueFromField():Void {
		_synchronizingFromField = true;
		var nextValue:String = _field._rawText == null ? "" : _field._rawText;
		if (_element.value != nextValue) {
			_element.value = nextValue;
		}
		_element.readOnly = _field.type != INPUT;
		_synchronizingFromField = false;
	}

	private function _syncSelectionFromField():Void {
		if (_synchronizingFromDom || _isComposing) {
			return;
		}

		_synchronizingFromField = true;
		var startIndex:Int = _field.selectionBeginIndex < _field.selectionEndIndex ? _field.selectionBeginIndex : _field.selectionEndIndex;
		var endIndex:Int = _field.selectionBeginIndex > _field.selectionEndIndex ? _field.selectionBeginIndex : _field.selectionEndIndex;
		var clampedStart:Int = _clampIndex(startIndex);
		var clampedEnd:Int = _clampIndex(endIndex);
		if (_element.selectionStart != clampedStart || _element.selectionEnd != clampedEnd) {
			_element.setSelectionRange(clampedStart, clampedEnd);
		}
		_synchronizingFromField = false;
	}

	private function _applyDomStateToField(updateText:Bool):Void {
		if (!isActive() || _synchronizingFromField) {
			return;
		}

		_synchronizingFromDom = true;
		_field.__clearVerticalCaretTargetX();
		_field._textLayout.enableAutoScrollToCaret();

		if (updateText) {
			_applyTextDeltaFromDom();
			if (_element.value != _field._rawText) {
				_element.value = _field._rawText;
			}
		}

		var startIndex:Int = _clampIndex(_element.selectionStart);
		var endIndex:Int = _clampIndex(_element.selectionEnd);
		_field.__setSelectionWithActiveEdge(startIndex, endIndex);
		_syncSelectionFromField();
		if (_field.__shouldFlushVisualUpdateImmediately()) {
			_field.__flushVisualUpdate();
		} else {
			_field.__scheduleVisualUpdate();
		}
		_synchronizingFromDom = false;
	}

	private function _applyTextDeltaFromDom():Void {
		var previousValue:String = _field._rawText == null ? "" : _field._rawText;
		var nextValue:String = _element.value == null ? "" : _element.value;
		if (previousValue == nextValue) {
			return;
		}

		var maxPrefix:Int = previousValue.length < nextValue.length ? previousValue.length : nextValue.length;
		var prefixLength:Int = 0;
		while (prefixLength < maxPrefix && previousValue.charCodeAt(prefixLength) == nextValue.charCodeAt(prefixLength)) {
			prefixLength++;
		}

		var previousSuffixLimit:Int = previousValue.length - prefixLength;
		var nextSuffixLimit:Int = nextValue.length - prefixLength;
		var suffixLength:Int = 0;
		while (suffixLength < previousSuffixLimit
			&& suffixLength < nextSuffixLimit
			&& previousValue.charCodeAt(previousValue.length - 1 - suffixLength) == nextValue.charCodeAt(nextValue.length - 1 - suffixLength)) {
			suffixLength++;
		}

		var replaceStartIndex:Int = prefixLength;
		var replaceEndIndex:Int = previousValue.length - suffixLength;
		var replacementEndIndex:Int = nextValue.length - suffixLength;
		var replacementText:String = nextValue.substring(replaceStartIndex, replacementEndIndex);
		_field.__replaceTextInternal(replacementText, replaceStartIndex, replaceEndIndex, true);
	}

	private inline function _clampIndex(value:Int):Int {
		if (value < 0) {
			return 0;
		}

		var maxValue:Int = _field.length;
		return value > maxValue ? maxValue : value;
	}

	private function _onInput(event:Event):Void {
		_applyDomStateToField(true);
	}

	private function _onCompositionStart(event:Event):Void {
		_isComposing = true;
	}

	private function _onCompositionUpdate(event:Event):Void {
		_applyDomStateToField(true);
	}

	private function _onCompositionEnd(event:Event):Void {
		_isComposing = false;
		_applyDomStateToField(true);
	}

	private function _onSelectionChange(event:Event):Void {
		_applyDomStateToField(false);
	}

	private function _onBlur(event:Event):Void {
		if (_suppressBlur) {
			return;
		}

		_applyDomStateToField(false);
	}

	private static function _resolveTextAlign(format:RichTextFormat):String {
		if (format == null || format.align == null) {
			return "left";
		}

		return switch (format.align) {
			case LEFT: "left";
			case CENTER: "center";
			case RIGHT: "right";
			case JUSTIFY: "justify";
			default: "left";
		};
	}

	private static function _resolveLineHeight(format:RichTextFormat):Float {
		if (format != null && format.__lineHeight > 0.0) {
			return format.__lineHeight;
		}

		return format != null && format.size != null ? Std.parseFloat(Std.string(format.size)) * 1.2 : 14.0;
	}
}
#else
final class Html5DomTextBridge {
	public function new(field:RichTextField) {}
}
#end

