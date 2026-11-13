package gx.text.engine;

import lime.ui.KeyModifier;
import lime.ui.KeyCode;
import lime.app.Event;
import gx.display.Stage;
import lime._internal.backend.native.NativeCFFI;
import gx.text.engine.TextParagraph;
import gx.text.extensions.builtin.StrikethroughFormatExtension;

@:access(lime._internal.backend.native.NativeCFFI)
@:access(gx.text.Font)
@:access(gx.text.RichTextFormat)
@:access(gx.text._internal.renderer.TilemapTextRenderer)
private class ContentDirtyInfo {
	public var startIndex:Int;
	public var changeStartIndex:Int;
	public var reuseOldStartIndex:Int;
	public var reuseNewStartIndex:Int;

	public function new(startIndex:Int, changeStartIndex:Int, reuseOldStartIndex:Int, reuseNewStartIndex:Int) {
		this.startIndex = startIndex;
		this.changeStartIndex = changeStartIndex;
		this.reuseOldStartIndex = reuseOldStartIndex;
		this.reuseNewStartIndex = reuseNewStartIndex;
	}
}

final class TextEngine {
	public static inline var WRAP_CARET_AUTO:Int = 0;
	public static inline var WRAP_CARET_PREVIOUS_LINE:Int = -1;
	public static inline var WRAP_CARET_CURRENT_LINE:Int = 1;
	private static inline var FT_LOAD_DEFAULT:Int = 0;
	private static inline var FT_LOAD_NO_SCALE:Int = 1;
	private static inline var FT_LOAD_NO_HINTING:Int = 2;
	private static inline var FT_LOAD_RENDER:Int = 4;
	private static inline var FT_LOAD_NO_BITMAP:Int = 8;
	private static inline var FT_LOAD_VERTICAL_LAYOUT:Int = 16;
	private static inline var FT_LOAD_FORCE_AUTOHINT:Int = 32;
	private static inline var FT_LOAD_CROP_BITMAP:Int = 64;
	private static inline var FT_LOAD_PEDANTIC:Int = 128;
	private static inline var FT_LOAD_IGNORE_GLOBAL_ADVANCE_WIDTH:Int = 256;
	private static inline var FT_LOAD_NO_RECURSE:Int = 512;
	private static inline var FT_LOAD_IGNORE_TRANSFORM:Int = 1024;
	private static inline var FT_LOAD_MONOCHROME:Int = 2048;
	private static inline var FT_LOAD_LINEAR_DESIGN:Int = 4096;
	private static inline var FT_LOAD_NO_AUTOHINT:Int = 8192;
	private static inline var FT_LOAD_COLOR:Int = 16384;
	private static inline var FT_LOAD_COMPUTE_METRICS:Int = 32768;
	private static inline var FT_LOAD_BITMAP_METRICS_ONLY:Int = 65536;
	// Large single-run paragraphs benefit from temporary tokenization before a
	// middle replace, but keeping the threshold above short UI strings avoids
	// adding extra churn to the common small-text edit path.
	private static inline var LOCALIZED_REPLACE_RETOKENIZE_MIN_RUN_LENGTH:Int = 256;
	// define FT_LOAD_TARGET_( x )   ( (FT_Int32)( (x) & 15 ) << 16 )
	private static inline var FT_LOAD_TARGET_NORMAL:Int = (0 & 15) << 16; // FT_LOAD_TARGET_( FT_RENDER_MODE_NORMAL )
	private static inline var FT_LOAD_TARGET_LIGHT:Int = ((((0 & 15) << 16) & 15) << 16); //  FT_LOAD_TARGET_( FT_RENDER_MODE_LIGHT  )
	private static inline var FT_LOAD_TARGET_LCD:Int = 0x02000000;

	public var spanTree:TextSpanTree;

	private var _caretIndex:Int;
	private var _text:String;
	private var _defaultFormat:RichTextFormat;
	private var _selectionBeginIndex:Int;
	private var _selectionEndIndex:Int;
	private var _contentDirty:Bool;
	private var _contentDirtyStartIndex:Int;
	private var _contentChangeStartIndex:Int;
	private var _contentReuseOldStartIndex:Int;
	private var _contentReuseNewStartIndex:Int;
	private var _paragraphs:Array<TextParagraph>;
	private var _paragraphsDirty:Bool;
	private var _wrapCaretAffinity:Int;
	private var _shapingSettings:TextShapingSettings;
	private var _uniformColorDirty:Null<Int> = null;
	private var _spanColorsDirty:Bool = false;
	@:allow(gx.text.RichTextField)
	private function __consumeSpanColorsChange():Bool {
		var dirty = _spanColorsDirty; _spanColorsDirty = false; return dirty;
	}
	@:allow(gx.text.RichTextField)
	private function __consumeUniformColorChange():Null<Int> {
		var color = _uniformColorDirty;
		_uniformColorDirty = null;
		return color;
	}

	public var caretDirty:Bool;
	public var onUpdate:Event<Void->Void>;
	public var onArrowKey:Event<Int->Void>;
	public var onArrowKeyWithModifier:Event<Int->KeyModifier->Void>;
	public var onTextEditRequest:String->Int->Int->Bool;
	public var onTextInputRequest:String->Bool;
	public var onBackspaceRequest:Void->Bool;
	public var onDeleteForwardRequest:Void->Bool;
	public var onReturnKeyRequest:Void->Bool;
	public var onCopyRequest:Void->Bool;
	public var onCutRequest:Void->Bool;
	public var onPasteRequest:Void->Bool;
	public var isTextCompositionActive:Void->Bool;

	public function new() {
		spanTree = new TextSpanTree();
		_text = "";
		_defaultFormat = RichTextFormat.defaultTextFormat.cloneResolved();
		_caretIndex = 0;
		_selectionBeginIndex = 0;
		_selectionEndIndex = 0;
		_contentDirty = false;
		_contentDirtyStartIndex = -1;
		_contentChangeStartIndex = -1;
		_contentReuseOldStartIndex = -1;
		_contentReuseNewStartIndex = -1;
		_paragraphs = [];
		_paragraphsDirty = true;
		_wrapCaretAffinity = WRAP_CARET_CURRENT_LINE;
		_shapingSettings = TextShapingSettings.DEFAULT;
		caretDirty = true;
		onUpdate = new Event<Void->Void>();
		onArrowKey = new Event<Int->Void>();
		onArrowKeyWithModifier = new Event<Int->KeyModifier->Void>();
		_ensureDocumentRoot(_defaultFormat);
	}

	public inline function getText():String {
		return _text;
	}

	public inline function getShapingSettings():TextShapingSettings {
		return _shapingSettings;
	}

	public function getParagraphs():Array<TextParagraph> {
		if (_paragraphsDirty) {
			if (!_tryRefreshSingleDirtyParagraph()) {
				_rebuildParagraphs();
			}
		}

		return _paragraphs;
	}

	public inline function setText(text:String):Void {
		_rebuildDocument(text);
		_setSelectionInternal(0, 0);
		_wrapCaretAffinity = WRAP_CARET_CURRENT_LINE;
		_dispatchUpdate();
	}

	/** Static, uniform TextField assignment: reshape complete changed paragraphs, not isolated characters. */
	@:allow(gx.text.TextField)
	private function __setPlainTextIncremental(text:String):Void {
		if (text == null) text = '';
		if (_text == text) return;
		if (_contentDirty || spanTree.length != 1 || spanTree.last.segments.length != 1) { setText(text); return; }
		var old = _text, prefix = 0;
		var commonLength = old.length < text.length ? old.length : text.length;
		while (prefix < commonLength && old.charCodeAt(prefix) == text.charCodeAt(prefix)) prefix++;
		var start = prefix > 0 ? old.lastIndexOf('\n', prefix - 1) + 1 : 0;
		var oldEnd = old.length, newEnd = text.length;
		while (oldEnd > prefix && newEnd > prefix && old.charCodeAt(oldEnd - 1) == text.charCodeAt(newEnd - 1)) { oldEnd--; newEnd--; }
		// Preserve only a complete paragraph suffix. The changed block includes its terminating newline.
		var completeSuffix = (oldEnd == 0 || old.charCodeAt(oldEnd - 1) == 10)
			&& (newEnd == 0 || text.charCodeAt(newEnd - 1) == 10);
		if (!completeSuffix) {
			var nextBreak = old.indexOf('\n', oldEnd);
			if (nextBreak >= 0) { newEnd += nextBreak + 1 - oldEnd; oldEnd = nextBreak + 1; }
			else { oldEnd = old.length; newEnd = text.length; }
		}
		var segment = spanTree.last.lastSegment, runs:Array<GlyphRun> = [], position = 0;
		var replacement = _createRuns(text.substring(start, newEnd), _getActiveFormat());
		var inserted = false;
		for (run in segment.runs) {
			var end = position + run.length;
			if (!inserted && position >= start) { for (value in replacement) runs.push(value); inserted = true; }
			if (end <= start || position >= oldEnd) runs.push(run);
			position = end;
		}
		if (!inserted) for (value in replacement) runs.push(value);
		_replaceDocumentRootRuns(_getActiveFormat(), runs, text.length);
		_setText(text);
		// Do not stabilize inside a block that may contain multiple changed paragraphs.
		_markContentDirty(start, newEnd > start ? newEnd - 1 : start);
		_contentReuseOldStartIndex = oldEnd;
		_contentReuseNewStartIndex = newEnd;
		_setSelectionInternal(0, 0);
		_wrapCaretAffinity = WRAP_CARET_CURRENT_LINE;
		_dispatchUpdate();
	}

	public function setShapingSettings(settings:TextShapingSettings):Void {
		var resolvedSettings:TextShapingSettings = TextShapingSettings.resolve(settings);
		if (TextShapingSettings.equals(_shapingSettings, resolvedSettings)) {
			return;
		}

		_shapingSettings = resolvedSettings;
		var selectionBeginIndex:Int = _selectionBeginIndex;
		var selectionEndIndex:Int = _selectionEndIndex;
		var slices:Array<TextFormattedSlice> = _collectFormattedSlices();
		_rebuildDocumentFromFormattedSlices(slices);
		_paragraphsDirty = true;
		_markContentDirty(0, 0);
		_setSelectionInternal(selectionBeginIndex, selectionEndIndex);
		_dispatchUpdate();
	}

	public function setFormattedText(text:String, slices:Array<TextFormattedSlice>):Void {
		_setText(text == null ? "" : text);
		_rebuildDocumentFromFormattedSlices(slices);
		_setSelectionInternal(0, 0);
		_wrapCaretAffinity = WRAP_CARET_CURRENT_LINE;
		_markContentDirty(0, 0);
		_dispatchUpdate();
	}

	private inline function _setText(text:String):Void {
		_text = text;
	}

	public inline function getCaretIndex():Int {
		return _caretIndex;
	}

	public inline function getSelectionBeginIndex():Int {
		return _selectionBeginIndex;
	}

	public inline function getSelectionEndIndex():Int {
		return _selectionEndIndex;
	}

	public inline function getWrapCaretAffinity():Int {
		return _wrapCaretAffinity;
	}

	public inline function hasSelection():Bool {
		return _selectionBeginIndex != _selectionEndIndex;
	}

	public inline function consumeContentDirty():Bool {
		var wasDirty:Bool = _contentDirty;
		_contentDirty = false;
		_contentDirtyStartIndex = -1;
		_contentChangeStartIndex = -1;
		_contentReuseOldStartIndex = -1;
		_contentReuseNewStartIndex = -1;
		return wasDirty;
	}

	public inline function consumeContentDirtyInfo():ContentDirtyInfo {
		if (!_contentDirty) {
			return null;
		}

		var dirtyStartIndex:Int = _contentDirtyStartIndex;
		var changeStartIndex:Int = _contentChangeStartIndex;
		var reuseOldStartIndex:Int = _contentReuseOldStartIndex;
		var reuseNewStartIndex:Int = _contentReuseNewStartIndex;
		_contentDirty = false;
		_contentDirtyStartIndex = -1;
		_contentChangeStartIndex = -1;
		_contentReuseOldStartIndex = -1;
		_contentReuseNewStartIndex = -1;
		return new ContentDirtyInfo(
			dirtyStartIndex < 0 ? 0 : dirtyStartIndex,
			changeStartIndex < 0 ? (dirtyStartIndex < 0 ? 0 : dirtyStartIndex) : changeStartIndex,
			reuseOldStartIndex,
			reuseNewStartIndex
		);
	}

	public inline function setCaretIndex(value:Int):Void {
		_wrapCaretAffinity = WRAP_CARET_CURRENT_LINE;
		_setCaretIndex(value);
		_dispatchUpdate();
	}

	public inline function setSelection(beginIndex:Int, endIndex:Int, dispatch:Bool = true):Void {
		var clampedBeginIndex:Int = _clampIndex(beginIndex);
		var clampedEndIndex:Int = _clampIndex(endIndex);
		if (clampedBeginIndex > clampedEndIndex) {
			var swapIndex:Int = clampedBeginIndex;
			clampedBeginIndex = clampedEndIndex;
			clampedEndIndex = swapIndex;
		}

		var nextWrapCaretAffinity:Int = clampedBeginIndex == clampedEndIndex ? WRAP_CARET_CURRENT_LINE : WRAP_CARET_AUTO;
		if (_selectionBeginIndex == clampedBeginIndex && _selectionEndIndex == clampedEndIndex && _wrapCaretAffinity == nextWrapCaretAffinity) {
			return;
		}

		_wrapCaretAffinity = nextWrapCaretAffinity;
		_setSelectionInternal(clampedBeginIndex, clampedEndIndex);
		if (dispatch) {
			_dispatchUpdate();
		}
	}

	private inline function _setCaretIndex(value:Int, collapseSelection:Bool = true):Void {
		_caretIndex = _clampIndex(value);
		if (collapseSelection) {
			_selectionBeginIndex = _caretIndex;
			_selectionEndIndex = _caretIndex;
		}
		caretDirty = true;
	}

	public function enableInput(stage:Stage):Void {
		if (stage != null && stage.window != null) {
			stage.window.addTextInputListeners(stage_onTextEdit, stage_onTextInput, stage_onKeyDown);
		}
	}

	public function disableInput(stage:Stage):Void {
		if (stage != null && stage.window != null) {
			stage.window.removeTextInputListeners(stage_onTextEdit, stage_onTextInput, stage_onKeyDown);
		}
	}

	private inline function _markContentDirty(startIndex:Int = 0, changeStartIndex:Int = -1):Void {
		_contentDirty = true;
		_paragraphsDirty = true;
		startIndex = _clampIndex(startIndex);
		if (_contentDirtyStartIndex == -1 || startIndex < _contentDirtyStartIndex) {
			_contentDirtyStartIndex = startIndex;
		}

		if (changeStartIndex < 0) {
			changeStartIndex = startIndex;
		} else {
			changeStartIndex = _clampIndex(changeStartIndex);
		}

		if (_contentChangeStartIndex == -1 || changeStartIndex < _contentChangeStartIndex) {
			_contentChangeStartIndex = changeStartIndex;
		}

		_contentReuseOldStartIndex = -1;
		_contentReuseNewStartIndex = -1;
	}

	private inline function _markContentDirtyRange(startIndex:Int, changeStartIndex:Int, oldText:String, oldAnchorIndex:Int, newText:String, newAnchorIndex:Int):Void {
		_markContentDirty(startIndex, changeStartIndex);
		if (oldText == null || newText == null) {
			return;
		}

		if (_rangeTouchesExplicitBreak(oldText, changeStartIndex, oldAnchorIndex) || _rangeTouchesExplicitBreak(newText, changeStartIndex, newAnchorIndex)) {
			_contentReuseOldStartIndex = -1;
			_contentReuseNewStartIndex = -1;
			return;
		}

		_contentReuseOldStartIndex = _findParagraphReuseStart(oldText, oldAnchorIndex);
		_contentReuseNewStartIndex = _findParagraphReuseStart(newText, newAnchorIndex);
	}

	private inline function _rangeTouchesExplicitBreak(value:String, startIndex:Int, endIndex:Int):Bool {
		if (value == null || value.length == 0) {
			return false;
		}

		var rangeStart:Int = startIndex;
		var rangeEnd:Int = endIndex;
		if (rangeStart < 0) {
			rangeStart = 0;
		} else if (rangeStart > value.length) {
			rangeStart = value.length;
		}

		if (rangeEnd < 0) {
			rangeEnd = 0;
		} else if (rangeEnd > value.length) {
			rangeEnd = value.length;
		}

		if (rangeEnd < rangeStart) {
			var swapIndex:Int = rangeStart;
			rangeStart = rangeEnd;
			rangeEnd = swapIndex;
		}

		var newlineIndex:Int = value.indexOf("\n", rangeStart);
		if (newlineIndex != -1 && newlineIndex < rangeEnd) {
			return true;
		}

		if (rangeStart > 0 && value.charCodeAt(rangeStart - 1) == 10) {
			return true;
		}

		if (rangeStart < value.length && value.charCodeAt(rangeStart) == 10) {
			return true;
		}

		if (rangeEnd > 0 && value.charCodeAt(rangeEnd - 1) == 10) {
			return true;
		}

		if (rangeEnd < value.length && value.charCodeAt(rangeEnd) == 10) {
			return true;
		}

		return false;
	}

	private inline function _findParagraphReuseStart(value:String, anchorIndex:Int):Int {
		if (value == null || value.length == 0) {
			return 0;
		}

		var clampedAnchorIndex:Int = anchorIndex;
		if (clampedAnchorIndex < 0) {
			clampedAnchorIndex = 0;
		} else if (clampedAnchorIndex > value.length) {
			clampedAnchorIndex = value.length;
		}

		var nextNewlineIndex:Int = value.indexOf("\n", clampedAnchorIndex);
		return nextNewlineIndex == -1 ? value.length : nextNewlineIndex + 1;
	}

	private inline function _dispatchUpdate() {
		onUpdate.dispatch();
	}

	private inline function _clampIndex(value:Int):Int {
		var maxIndex:Int = (_text == null) ? 0 : _text.length;
		if (value < 0) {
			return 0;
		}

		if (value > maxIndex) {
			return maxIndex;
		}

		return value;
	}

	private inline function _getSelectionStart():Int {
		return _selectionBeginIndex < _selectionEndIndex ? _selectionBeginIndex : _selectionEndIndex;
	}

	private inline function _getSelectionEnd():Int {
		return _selectionBeginIndex > _selectionEndIndex ? _selectionBeginIndex : _selectionEndIndex;
	}

	private function _getRunStartIndexAt(index:Int):Int {
		if (spanTree.length == 0 || _text.length == 0) {
			return _clampIndex(index);
		}

		var lookupIndex:Int = _clampIndex(index);
		if (lookupIndex >= _text.length && _text.length > 0) {
			lookupIndex = _text.length - 1;
		}

		var targetSpan:TextSpan = spanTree.getSpanByCharIndex(lookupIndex);
		if (targetSpan == null || targetSpan.segments.length == 0) {
			return _clampIndex(index);
		}

		var targetSegment:TextSegment = targetSpan.getSegmentByIndex(lookupIndex);
		if (targetSegment == null && lookupIndex > 0) {
			lookupIndex--;
			targetSegment = targetSpan.getSegmentByIndex(lookupIndex);
		}

		if (targetSegment == null || targetSegment.runs.length == 0) {
			return _clampIndex(index);
		}

		var targetRun:GlyphRun = targetSegment.getGlyphRunByIndex(lookupIndex);
		if (targetRun == null) {
			targetRun = targetSegment.lastRun;
			if (targetRun == null) {
				return _clampIndex(index);
			}
		}

		return targetSegment.index + targetRun.getIndex();
	}

	private inline function _setSelectionInternal(beginIndex:Int, endIndex:Int):Void {
		_selectionBeginIndex = _clampIndex(beginIndex);
		_selectionEndIndex = _clampIndex(endIndex);
		_caretIndex = _selectionEndIndex;
		caretDirty = true;
	}

	public inline function getDefaultFormat():RichTextFormat {
		return _defaultFormat == null ? RichTextFormat.defaultTextFormat.cloneResolved() : _defaultFormat.clone();
	}

	public function getFormatAtCharIndex(index:Int):RichTextFormat {
		var format:RichTextFormat = _getFormatAtCharIndex(index);
		return format == null ? _getActiveFormat().clone() : format.clone();
	}

	public function getCaretFormat():RichTextFormat {
		var format:RichTextFormat = _getCaretFormatAtIndex(_caretIndex);
		return format == null ? _getActiveFormat().clone() : format.clone();
	}

	public function getCaretFormatAtIndex(index:Int):RichTextFormat {
		var format:RichTextFormat = _getCaretFormatAtIndex(index);
		return format == null ? _getActiveFormat().clone() : format.clone();
	}

	public function usesCompiledFontMetricsSource():Bool {
		if (_text.length == 0 || spanTree.length == 0) {
			return _defaultFormat != null && @:privateAccess _defaultFormat.__usesCompiledFontMetricsSource;
		}

		for (i in 0...spanTree.length) {
			var span:TextSpan = spanTree.get(i);
			if (span == null || span.format == null || !@:privateAccess span.format.__usesCompiledFontMetricsSource) {
				return false;
			}
		}

		return true;
	}

	public function setDefaultFormat(format:RichTextFormat):Void {
		var resolved = format == null ? RichTextFormat.defaultTextFormat.cloneResolved() : format.cloneResolved();
		if (RichTextFormat.equals(_defaultFormat, resolved) && _defaultFormat.__fontCacheKey == resolved.__fontCacheKey) return;
		_defaultFormat = resolved;
		if (_text.length > 0) {
			return;
		}

		var rootSegment:TextSegment = _ensureDocumentRoot(_defaultFormat);
		if (spanTree.length > 0 && spanTree.last != null) {
			spanTree.last.format = _defaultFormat.cloneResolved();
		}
		_syncDocumentRootMetadata(rootSegment);
	}

	/** Single-format static text owns these formats; color does not invalidate shaping or metrics. */
	@:allow(gx.text.TextField)
	private function __setUniformColor(color:Int):Void {
		if (_defaultFormat != null) _defaultFormat.color = color;
		_setDocumentColor(color);
	}

	private function _setDocumentColor(color:Int):Void {
		for (index in 0...spanTree.length) {
			var span = spanTree.get(index);
			if (span.format != null) span.format.color = color;
			for (segment in span.segments) for (run in segment.runs)
				if (run.format != null) run.format.color = color;
		}
		if (_paragraphs != null) for (paragraph in _paragraphs) {
			if (paragraph.format != null) paragraph.format.color = color;
			for (run in paragraph.runs) if (run.format != null) run.format.color = color;
		}
	}
	private function _detachPaintDefault():Void {
		for (i in 0...spanTree.length) {
			var span = spanTree.get(i);
			if (span.format == _defaultFormat) { _defaultFormat = _defaultFormat.cloneResolved(); return; }
			for (segment in span.segments) for (run in segment.runs)
				if (run.format == _defaultFormat) { _defaultFormat = _defaultFormat.cloneResolved(); return; }
		}
		if (_paragraphs != null) for (paragraph in _paragraphs)
			if (paragraph.format == _defaultFormat) { _defaultFormat = _defaultFormat.cloneResolved(); return; }
	}

	private inline function _getActiveFormat():RichTextFormat {
		return _defaultFormat == null ? RichTextFormat.defaultTextFormat.cloneResolved() : _defaultFormat;
	}

	private inline function _getInsertionFormat(index:Int):RichTextFormat {
		return _getCaretFormatAtIndex(index);
	}

	private inline function _getReplacementFormat(startIndex:Int, endIndex:Int):RichTextFormat {
		return endIndex > startIndex ? _getCaretFormatAtIndex(endIndex) : _getInsertionFormat(startIndex);
	}

	private function _getFormatAtCharIndex(index:Int):RichTextFormat {
		if (_text.length == 0 || spanTree.length == 0) {
			return _getActiveFormat();
		}

		var lookupIndex:Int = _clampIndex(index);
		if (lookupIndex >= _text.length) {
			lookupIndex = _text.length - 1;
		}

		var span:TextSpan = spanTree.getSpanByCharIndex(lookupIndex);
		return span != null && span.format != null ? span.format : _getActiveFormat();
	}

	private inline function _getCaretFormatAtIndex(index:Int):RichTextFormat {
		if (_text.length == 0 || spanTree.length == 0) {
			return _getActiveFormat();
		}

		var lookupIndex:Int = _clampIndex(index);
		if (lookupIndex <= 0) {
			// AIR treats a leading empty paragraph before the first explicit newline
			// as fresh insertion space, so the active default format wins there.
			if (_text.charCodeAt(0) == 10) {
				return _getActiveFormat();
			}
			return _getFormatAtCharIndex(0);
		}

		// AIR keeps the usual "inherit from the left" caret rule at run seams, but
		// a caret that sits just after an explicit newline inherits from the first
		// character on the next line when one exists.
		if (lookupIndex < _text.length && _text.charCodeAt(lookupIndex - 1) == 10) {
			return _getFormatAtCharIndex(lookupIndex);
		}

		return _getFormatAtCharIndex(lookupIndex - 1);
	}

	private function _rebuildParagraphs():Void {
		var paragraphs:Array<TextParagraph> = [];
		var paragraphRuns:Array<GlyphRun> = [];
		var paragraphText:String = "";
		var paragraphStartIndex:Int = 0;
		var paragraphVisibleLength:Int = 0;

		for (i in 0...spanTree.length) {
			var span:TextSpan = spanTree.get(i);
			for (j in 0...span.segments.length) {
				var segment:TextSegment = span.segments[j];
				for (k in 0...segment.runs.length) {
					var run:GlyphRun = segment.runs[k];
					if (run.isNewline) {
						paragraphs.push(new TextParagraph(paragraphStartIndex, paragraphVisibleLength + 1, paragraphVisibleLength, paragraphText, paragraphRuns, true,
							_resolveParagraphFormat(paragraphRuns, run.format)));
						paragraphStartIndex += paragraphVisibleLength + 1;
						paragraphRuns = [];
						paragraphText = "";
						paragraphVisibleLength = 0;
						continue;
					}

					paragraphRuns.push(run);
					paragraphText += run.chars;
					paragraphVisibleLength += run.length;
				}
			}
		}

		var endsWithNewline:Bool = _text != null && _text.length > 0 && _text.charCodeAt(_text.length - 1) == 10;
		if (paragraphRuns.length > 0 || _text.length == 0 || endsWithNewline) {
			var paragraphFormat:RichTextFormat = endsWithNewline && paragraphRuns.length == 0 ? _getTrailingEmptyParagraphFormat() : _resolveParagraphFormat(paragraphRuns);
			paragraphs.push(new TextParagraph(paragraphStartIndex, paragraphVisibleLength, paragraphVisibleLength, paragraphText, paragraphRuns, false, paragraphFormat));
		}

		_paragraphs = paragraphs;
		_paragraphsDirty = false;
	}

	private function _tryRefreshSingleDirtyParagraph():Bool {
		if (spanTree.length > 1 || _paragraphs == null || _paragraphs.length == 0 || _contentDirtyStartIndex < 0 || _contentReuseOldStartIndex < 0 || _contentReuseNewStartIndex < 0) {
			return false;
		}

		var dirtyParagraphIndex:Int = _findParagraphIndexAtOrBefore(_paragraphs, _contentDirtyStartIndex);
		if (dirtyParagraphIndex < 0 || dirtyParagraphIndex >= _paragraphs.length) {
			return false;
		}

		var dirtyParagraph:TextParagraph = _paragraphs[dirtyParagraphIndex];
		var expectedOldReuseStart:Int = dirtyParagraph.startIndex + dirtyParagraph.length;
		if (_contentReuseOldStartIndex != expectedOldReuseStart) {
			return false;
		}

		var rebuiltParagraph:TextParagraph = _buildParagraphForRange(dirtyParagraph.startIndex, _contentReuseNewStartIndex);
		if (rebuiltParagraph == null) {
			return false;
		}

		// Editing an explicit newline changes paragraph boundaries. In that case
		// a single-paragraph refresh is not valid, so fall back to a full rebuild.
		if (rebuiltParagraph.hasExplicitBreak != dirtyParagraph.hasExplicitBreak) {
			return false;
		}

		_paragraphs[dirtyParagraphIndex] = rebuiltParagraph;
		var indexDelta:Int = _contentReuseNewStartIndex - _contentReuseOldStartIndex;
		if (indexDelta != 0) {
			for (i in dirtyParagraphIndex + 1..._paragraphs.length) {
				_paragraphs[i].startIndex += indexDelta;
			}
		}

		_paragraphsDirty = false;
		return true;
	}

	private function _findParagraphIndexAtOrBefore(paragraphs:Array<TextParagraph>, index:Int):Int {
		if (paragraphs == null || paragraphs.length == 0) {
			return -1;
		}

		var lookupIndex:Int = index;
		if (lookupIndex < 0) {
			lookupIndex = 0;
		}

		var min:Int = 0;
		var max:Int = paragraphs.length - 1;
		while (min <= max) {
			var mid:Int = Std.int((min + max) / 2);
			var paragraph:TextParagraph = paragraphs[mid];
			var paragraphEndIndex:Int = paragraph.startIndex + paragraph.length;
			if (lookupIndex < paragraph.startIndex) {
				max = mid - 1;
			} else if (lookupIndex >= paragraphEndIndex) {
				min = mid + 1;
			} else {
				return mid;
			}
		}

		return max < 0 ? 0 : max;
	}

	private function _buildParagraphForRange(startIndex:Int, stopBeforeIndex:Int):TextParagraph {
		var targetSpan:TextSpan = spanTree.last;
		if (targetSpan == null || targetSpan.segments.length == 0) {
			if (_text.length == 0 && startIndex == 0 && stopBeforeIndex == 0) {
				return new TextParagraph(0, 0, 0, "", [], false, _getActiveFormat().cloneResolved());
			}
			return null;
		}

		var paragraphRuns:Array<GlyphRun> = [];
		var paragraphText:String = "";
		var paragraphVisibleLength:Int = 0;
		var segment:TextSegment = targetSpan.getSegmentByIndex(startIndex);
		var segmentIndex:Int = 0;
		if (segment == null) {
			if (startIndex == _text.length && stopBeforeIndex == _text.length) {
				return new TextParagraph(startIndex, 0, 0, "", [], false, _getTrailingEmptyParagraphFormat());
			}
			return null;
		}

		while (segmentIndex < targetSpan.segments.length && targetSpan.segments[segmentIndex] != segment) {
			segmentIndex++;
		}
		if (segmentIndex >= targetSpan.segments.length) {
			return null;
		}

		var startRun:GlyphRun = segment.getGlyphRunByIndex(startIndex);
		var runIndex:Int = 0;
		var currentDocumentIndex:Int = startIndex;
		if (startRun != null) {
			runIndex = startRun.getLocalIndex();
			currentDocumentIndex = segment.index + startRun.getIndex();
		} else {
			runIndex = segment.runs.length;
			currentDocumentIndex = segment.index + segment.length;
		}

		for (i in segmentIndex...targetSpan.segments.length) {
			segment = targetSpan.segments[i];
			var startRunIndex:Int = i == segmentIndex ? runIndex : 0;
			if (i != segmentIndex) {
				currentDocumentIndex = segment.index;
			}

			for (j in startRunIndex...segment.runs.length) {
				var run:GlyphRun = segment.runs[j];
				var runStartIndex:Int = currentDocumentIndex;
				var runEndIndex:Int = runStartIndex + run.length;
				currentDocumentIndex = runEndIndex;

				var runToAppend:GlyphRun = run;
				if (runStartIndex < startIndex) {
					if (run.isNewline) {
						continue;
					}

					var localStartIndex:Int = startIndex - runStartIndex;
					if (localStartIndex >= run.length) {
						continue;
					}

					runToAppend = run.sliceShaped(localStartIndex, run.length);
					runStartIndex = startIndex;
					runEndIndex = runStartIndex + runToAppend.length;
				}

				if (runToAppend.isNewline) {
					if (runEndIndex != stopBeforeIndex) {
						return null;
					}
					return new TextParagraph(startIndex, paragraphVisibleLength + 1, paragraphVisibleLength, paragraphText, paragraphRuns, true,
						_resolveParagraphFormat(paragraphRuns, runToAppend.format));
				}

				if (runEndIndex > stopBeforeIndex) {
					return null;
				}

				paragraphRuns.push(runToAppend);
				paragraphText += runToAppend.chars;
				paragraphVisibleLength += runToAppend.length;

				if (runEndIndex == stopBeforeIndex) {
					return new TextParagraph(startIndex, paragraphVisibleLength, paragraphVisibleLength, paragraphText, paragraphRuns, false,
						_resolveParagraphFormat(paragraphRuns));
				}
			}
		}

		if (stopBeforeIndex == _text.length) {
			return new TextParagraph(startIndex, paragraphVisibleLength, paragraphVisibleLength, paragraphText, paragraphRuns, false,
				_resolveParagraphFormat(paragraphRuns));
		}

		return null;
	}

	private function _resolveParagraphFormat(paragraphRuns:Array<GlyphRun>, ?breakFormat:RichTextFormat):RichTextFormat {
		if (paragraphRuns != null && paragraphRuns.length > 0) {
			var firstRun:GlyphRun = paragraphRuns[0];
			if (firstRun != null && firstRun.format != null) {
				return firstRun.format;
			}
		}

		if (breakFormat != null) {
			return breakFormat;
		}

		return _getActiveFormat().cloneResolved();
	}

	private function _getTrailingEmptyParagraphFormat():RichTextFormat {
		if (_text != null && _text.length > 0 && _text.charCodeAt(_text.length - 1) == 10) {
			var breakFormat:RichTextFormat = _getFormatAtCharIndex(_text.length - 1);
			if (breakFormat != null) {
				if (breakFormat.bullet == true) {
					return _getActiveFormat().cloneResolved();
				}
				return breakFormat.cloneResolved(_getActiveFormat());
			}
		}

		return _getActiveFormat().cloneResolved();
	}

	private inline function _runsCanMerge(left:GlyphRun, right:GlyphRun):Bool {
		return left != null
			&& right != null
			&& !left.hasAttachment
			&& !right.hasAttachment
			&& !left.isNewline
			&& !right.isNewline
			&& !left.isSpace
			&& !right.isSpace
			&& left.direction == right.direction
			&& TextShapingSettings.equals(left.shapingSettings, right.shapingSettings)
			&& RichTextFormat.equals(left.format, right.format);
	}

	private static inline var _bidiClassWhitespace:Int = 0;
	private static inline var _bidiClassLtr:Int = 1;
	private static inline var _bidiClassRtl:Int = 2;

	private static inline function _isDirectionalWhitespaceChar(charCode:Int):Bool {
		return charCode == 32 || charCode == 9;
	}

	private static inline function _isDirectionalRtlChar(charCode:Int):Bool {
		return (charCode >= 0x0590 && charCode <= 0x08FF)
			|| (charCode >= 0xFB1D && charCode <= 0xFDFF)
			|| (charCode >= 0xFE70 && charCode <= 0xFEFF);
	}

	private static function _classifyDirectionalChar(charCode:Int):Int {
		if (_isDirectionalWhitespaceChar(charCode)) {
			return _bidiClassWhitespace;
		}

		return _isDirectionalRtlChar(charCode) ? _bidiClassRtl : _bidiClassLtr;
	}

	private inline function _shapeWithDirection(chars:String, format:RichTextFormat, directionMode:TextDirectionMode):GlyphRun {
		if (_shapingSettings.directionMode == directionMode) {
			return shape(chars, format);
		}

		return TextShaper.shape(
			chars,
			format,
			new TextShapingSettings(
				_shapingSettings.antiAliasType,
				_shapingSettings.sharpness,
				_shapingSettings.thickness,
				directionMode,
				_shapingSettings.cacheShapes
			)
		);
	}

	private function _appendDirectionalRunsForLine(line:String, format:RichTextFormat, runs:Array<GlyphRun>):Void {
		if (line == null || line.length == 0) {
			return;
		}

		var tokenStartIndex:Int = 0;
		var tokenClass:Int = _classifyDirectionalChar(line.charCodeAt(0));
		for (i in 1...line.length) {
			var charClass:Int = _classifyDirectionalChar(line.charCodeAt(i));
			if (charClass == tokenClass) {
				continue;
			}

			var token:String = line.substring(tokenStartIndex, i);
			runs.push(_shapeWithDirection(token, format, tokenClass == _bidiClassRtl ? TextDirectionMode.RTL : TextDirectionMode.LTR));
			tokenStartIndex = i;
			tokenClass = charClass;
		}

		var trailingToken:String = line.substring(tokenStartIndex);
		runs.push(_shapeWithDirection(trailingToken, format, tokenClass == _bidiClassRtl ? TextDirectionMode.RTL : TextDirectionMode.LTR));
	}

	private function _syncDocumentRootMetadata(targetSegment:TextSegment, recalculateLength:Bool = false):Void {
		if (targetSegment == null) {
			spanTree.refreshMetadata();
			return;
		}

		if (recalculateLength) {
			targetSegment.recalculateLength();
		}

		targetSegment.lastSearchedRunIndex = -1;

		if (spanTree.length == 1) {
			var rootSpan:TextSpan = spanTree.last;
			if (rootSpan != null && rootSpan.segments.length == 1 && rootSpan.lastSegment == targetSegment) {
				rootSpan.index = 0;
				targetSegment.parent = rootSpan;
				targetSegment.index = 0;
				return;
			}
		}

		spanTree.refreshMetadata();
	}

	private function _ensureDocumentRoot(?format:RichTextFormat):TextSegment {
		var resolvedFormat:RichTextFormat = format == null ? _getActiveFormat().cloneResolved() : format.cloneResolved(_getActiveFormat());
		if (spanTree.length == 0) {
			var span:TextSpan = new TextSpan(0, resolvedFormat);
			var segment:TextSegment = new TextSegment(0);
			span.add(segment);
			spanTree.add(span);
			return segment;
		}

		var existingSpan:TextSpan = spanTree.last;
		if (_text.length == 0) {
			existingSpan.format = resolvedFormat;
		}
		if (existingSpan.segments.length == 0) {
			existingSpan.add(new TextSegment(existingSpan.index));
		}

		var rootSegment:TextSegment = existingSpan.lastSegment;
		_syncDocumentRootMetadata(rootSegment);
		return rootSegment;
	}

	private function _createRuns(text:String, format:RichTextFormat):Array<GlyphRun> {
		var runs:Array<GlyphRun> = [];
		if (text == null || text.length == 0) {
			return runs;
		}

		var firstLineBreakIndex:Int = text.indexOf("\n");
		if (firstLineBreakIndex == -1) {
			if (_shapingSettings.directionMode == TextDirectionMode.AUTO) {
				runs.push(shape(text, format));
			} else {
				_appendDirectionalRunsForLine(text, format, runs);
			}
			return runs;
		}

		var lineStartIndex:Int = 0;
		var textLength:Int = text.length;
		while (lineStartIndex <= textLength) {
			var lineEndIndex:Int = lineStartIndex == 0 ? firstLineBreakIndex : text.indexOf("\n", lineStartIndex);
			var hasExplicitBreak:Bool = lineEndIndex != -1;
			if (!hasExplicitBreak) {
				lineEndIndex = textLength;
			}

			if (lineEndIndex > lineStartIndex) {
				var line:String = text.substring(lineStartIndex, lineEndIndex);
				if (_shapingSettings.directionMode == TextDirectionMode.AUTO) {
					runs.push(shape(line, format));
				} else {
					_appendDirectionalRunsForLine(line, format, runs);
				}
			}

			if (!hasExplicitBreak) {
				break;
			}

			runs.push(shape("\n", format));
			lineStartIndex = lineEndIndex + 1;
		}

		return runs;
	}

	private function _tryReuseSimpleDocumentRootRun(text:String, format:RichTextFormat):Bool {
		if (text == null) {
			text = "";
		}

		if (_shapingSettings.directionMode != TextDirectionMode.AUTO || text.indexOf("\n") != -1 || spanTree.length != 1) {
			return false;
		}

		var rootSpan:TextSpan = spanTree.last;
		if (rootSpan == null || rootSpan.segments.length != 1) {
			return false;
		}

		var rootSegment:TextSegment = rootSpan.lastSegment;
		if (rootSegment == null || rootSegment.runs.length > 1) {
			return false;
		}

		var resolvedFormat:RichTextFormat = format == null ? _getActiveFormat().cloneResolved() : format.cloneResolved(_getActiveFormat());
		rootSpan.index = 0;
		rootSpan.format = resolvedFormat;
		rootSegment.index = 0;
		rootSegment.parent = rootSpan;
		rootSegment.lastSearchedRunIndex = -1;

		if (text.length == 0) {
			rootSegment.runs.resize(0);
			rootSegment.length = 0;
			return true;
		}

		if (rootSegment.runs.length == 0) {
			var shapedRun:GlyphRun = shape(text, resolvedFormat);
			shapedRun.parent = rootSegment;
			rootSegment.runs.push(shapedRun);
			rootSegment.length = text.length;
			return true;
		}

		var existingRun:GlyphRun = rootSegment.runs[0];
		if (existingRun == null || existingRun.hasAttachment || existingRun.isNewline) {
			return false;
		}

		existingRun.format = resolvedFormat;
		existingRun.chars = text;
		reshape(existingRun);
		existingRun.parent = rootSegment;
		rootSegment.length = text.length;
		return true;
	}

	private function _rebuildDocument(text:String):Void {
		var format:RichTextFormat = _getActiveFormat();
		_setText(text == null ? "" : text);
		var reusedSimpleRoot:Bool = _tryReuseSimpleDocumentRootRun(_text, format);
		if (reusedSimpleRoot) {
			_markContentDirty(0, 0);
			return;
		}
		var runs:Array<GlyphRun> = _createRuns(_text, format);
		_replaceDocumentRootRuns(format, runs, _text.length);
		_markContentDirty(0, 0);
	}

	private function _replaceDocumentRootRuns(format:RichTextFormat, runs:Array<GlyphRun>, textLength:Int):Void {
		var resolvedRuns:Array<GlyphRun> = runs == null ? [] : runs;
		var resolvedFormat:RichTextFormat = format == null ? _getActiveFormat().cloneResolved() : format.cloneResolved(_getActiveFormat());
		var canReuseSimpleRoot:Bool = spanTree.length == 1 && spanTree.last != null && spanTree.last.segments.length == 1;
		var span:TextSpan = spanTree.length > 0 ? spanTree.last : new TextSpan(0, resolvedFormat);
		span.index = 0;
		span.format = resolvedFormat;

		var segment:TextSegment = span.segments.length > 0 ? span.lastSegment : new TextSegment(0);
		segment.index = 0;
		segment.parent = span;
		segment.runs = resolvedRuns;
		segment.length = textLength;
		segment.lastSearchedRunIndex = -1;
		for (i in 0...resolvedRuns.length) {
			resolvedRuns[i].parent = segment;
		}

		if (canReuseSimpleRoot) {
			return;
		}

		span.segments = [segment];
		spanTree.clear();
		spanTree.add(span);
	}

	private inline function _resolveFormattedSliceText(text:String, attachment:TextInlineAttachment):String {
		if (attachment != null) {
			return TextInlineAttachment.OBJECT_REPLACEMENT_CHAR;
		}

		return text == null ? "" : text;
	}

	private function _appendFormattedSlice(target:Array<TextFormattedSlice>, text:String, format:RichTextFormat, ?attachment:TextInlineAttachment,
			resolvedFormat:Bool = false):Void {
		var resolvedText:String = _resolveFormattedSliceText(text, attachment);
		if (resolvedText.length == 0) {
			return;
		}

		var resolvedSliceFormat:RichTextFormat = format == null
			? _getActiveFormat().cloneResolved()
			: (resolvedFormat ? format : format.cloneResolved(_getActiveFormat()));
		if (target.length > 0) {
			var previousSlice:TextFormattedSlice = target[target.length - 1];
			if (attachment == null && previousSlice.attachment == null && RichTextFormat.equals(previousSlice.format, resolvedSliceFormat)) {
				previousSlice.text += resolvedText;
				return;
			}
		}

		target.push(new TextFormattedSlice(resolvedText, resolvedSliceFormat, attachment, true));
	}

	private function _collectFormattedSlices():Array<TextFormattedSlice> {
		var slices:Array<TextFormattedSlice> = [];
		if (spanTree.length == 0) {
			return slices;
		}

		for (i in 0...spanTree.length) {
			var span:TextSpan = spanTree.get(i);
			for (j in 0...span.segments.length) {
				var segment:TextSegment = span.segments[j];
				for (k in 0...segment.runs.length) {
					var run:GlyphRun = segment.runs[k];
					_appendFormattedSlice(slices, run.chars, run.format, run.attachment, true);
				}
			}
		}

		return slices;
	}

	private function _normalizeFormattedSlices(slices:Array<TextFormattedSlice>, keepSingleRoot:Bool = true):Array<TextFormattedSlice> {
		var normalized:Array<TextFormattedSlice> = [];
		if (slices != null) {
			for (slice in slices) {
				if (slice == null || slice.text == null || slice.text.length == 0) {
					continue;
				}

				_appendFormattedSlice(normalized, slice.text, slice.format, slice.attachment, slice.resolvedFormat == true);
			}
		}

		if (normalized.length == 0 && keepSingleRoot) {
			normalized.push(new TextFormattedSlice("", _getActiveFormat().cloneResolved(), null, true));
		}

		return normalized;
	}

	private function _createInlineAttachmentFormat(format:RichTextFormat, attachment:TextInlineAttachment):RichTextFormat {
		var attachmentFormat:RichTextFormat = format == null ? _getActiveFormat().cloneResolved() : format.cloneResolved(_getActiveFormat());
		if (attachment != null) {
			var attachmentAscent = attachment.height;
			var attachmentDescent = 0.0;
			if (attachment.verticalAlign == TextInlineAttachment.VERTICAL_ALIGN_MIDDLE) {
				var textAscent = @:privateAccess attachmentFormat.__lineAscent;
				var textDescent = @:privateAccess attachmentFormat.__lineDescent;
				attachmentAscent = Math.max(0.0, (attachment.height + textAscent - textDescent) * 0.5);
				attachmentDescent = Math.max(0.0, attachment.height - attachmentAscent);
			}
			@:privateAccess attachmentFormat.__lineAscent = attachmentAscent;
			@:privateAccess attachmentFormat.__lineDescent = attachmentDescent;
			@:privateAccess attachmentFormat.__lineLeading = 0.0;
			@:privateAccess attachmentFormat.__lineHeight = attachmentAscent + attachmentDescent;
		}
		return attachmentFormat;
	}

	private function _createRunsForSlice(slice:TextFormattedSlice, resolvedFormat:RichTextFormat):Array<GlyphRun> {
		if (slice == null || slice.attachment == null) {
			return _createRuns(slice == null ? "" : slice.text, resolvedFormat);
		}

		return [GlyphRun.createInlineAttachment(slice.attachment, _createInlineAttachmentFormat(resolvedFormat, slice.attachment), _shapingSettings)];
	}

	private function _rebuildDocumentFromFormattedSlices(slices:Array<TextFormattedSlice>):Void {
		var normalizedSlices:Array<TextFormattedSlice> = _normalizeFormattedSlices(slices);
		spanTree.clear();

		var documentIndex:Int = 0;
		for (slice in normalizedSlices) {
			var sliceText:String = _resolveFormattedSliceText(slice.text, slice.attachment);
			var resolvedFormat:RichTextFormat = slice.format == null
				? _getActiveFormat().cloneResolved()
				: (slice.resolvedFormat == true ? slice.format : slice.format.cloneResolved(_getActiveFormat()));
			var span:TextSpan = new TextSpan(documentIndex, resolvedFormat);
			var segment:TextSegment = new TextSegment(documentIndex);
			segment.runs = _createRunsForSlice(slice, resolvedFormat);
			segment.length = sliceText.length;
			segment.parent = span;
			segment.lastSearchedRunIndex = -1;
			for (i in 0...segment.runs.length) {
				segment.runs[i].parent = segment;
			}
			span.segments = [segment];
			spanTree.add(span);
			documentIndex += sliceText.length;
		}

		spanTree.removeEmptySpans();
	}

	private function _reshapeSpan(span:TextSpan):Void {
		if (span == null) {
			return;
		}

		var resolvedFormat:RichTextFormat = span.format == null ? _getActiveFormat().cloneResolved() : span.format.cloneResolved(_getActiveFormat());
		var spanText:String = _text.substring(span.startIndex, span.endIndex);
		var segment:TextSegment = span.segments.length > 0 ? span.segments[0] : new TextSegment(span.index);
		var rebuiltRuns:Array<GlyphRun> = [];
		if (span.segments.length > 0 && span.segments[0] != null) {
			for (existingRun in span.segments[0].runs) {
				if (existingRun == null || existingRun.length == 0) {
					continue;
				}

				if (existingRun.hasAttachment) {
					rebuiltRuns.push(GlyphRun.createInlineAttachment(existingRun.attachment, _createInlineAttachmentFormat(resolvedFormat, existingRun.attachment),
						_shapingSettings));
					continue;
				}

				rebuiltRuns.push(shape(existingRun.chars, resolvedFormat));
			}
		}
		if (rebuiltRuns.length == 0 && spanText.length > 0) {
			rebuiltRuns = _createRuns(spanText, resolvedFormat);
		}
		segment.index = span.index;
		segment.runs = rebuiltRuns;
		segment.length = spanText.length;
		segment.parent = span;
		segment.lastSearchedRunIndex = -1;
		for (i in 0...segment.runs.length) {
			segment.runs[i].parent = segment;
		}
		span.format = resolvedFormat;
		span.segments = [segment];
	}

	private function _replaceViaFormattedSlices(replacementText:String, replaceStartIndex:Int, replaceEndIndex:Int):Bool {
		var oldText:String = _text;
		var slices:Array<TextFormattedSlice> = _collectFormattedSlices();
		var nextSlices:Array<TextFormattedSlice> = [];
		var insertionFormat:RichTextFormat = replacementText.length == 0 ? null : _getReplacementFormat(replaceStartIndex, replaceEndIndex);
		var inserted:Bool = false;
		var documentIndex:Int = 0;

		for (slice in slices) {
			var sliceStartIndex:Int = documentIndex;
			var sliceEndIndex:Int = sliceStartIndex + slice.text.length;

			if (!inserted && replacementText.length > 0 && replaceStartIndex <= sliceStartIndex) {
				_appendFormattedSlice(nextSlices, replacementText, insertionFormat);
				inserted = true;
			}

			if (sliceEndIndex <= replaceStartIndex || sliceStartIndex >= replaceEndIndex) {
				_appendFormattedSlice(nextSlices, slice.text, slice.format);
			} else {
				if (sliceStartIndex < replaceStartIndex) {
					_appendFormattedSlice(nextSlices, slice.text.substring(0, replaceStartIndex - sliceStartIndex), slice.format);
				}

				if (!inserted && replacementText.length > 0) {
					_appendFormattedSlice(nextSlices, replacementText, insertionFormat);
					inserted = true;
				}

				if (sliceEndIndex > replaceEndIndex) {
					_appendFormattedSlice(nextSlices, slice.text.substring(replaceEndIndex - sliceStartIndex), slice.format);
				}
			}

			documentIndex = sliceEndIndex;
		}

		if (!inserted && replacementText.length > 0) {
			_appendFormattedSlice(nextSlices, replacementText, insertionFormat);
		}

		_setText(oldText.substring(0, replaceStartIndex) + replacementText + oldText.substring(replaceEndIndex));
		_rebuildDocumentFromFormattedSlices(nextSlices);
		_markContentDirtyRange(replaceStartIndex, replaceStartIndex, oldText, replaceEndIndex, _text, replaceStartIndex + replacementText.length);
		return true;
	}

	private function stage_onKeyDown(keyCode:KeyCode, modifier:KeyModifier):Void {
		if (isTextCompositionActive != null && isTextCompositionActive()) {
			return;
		}

		if (_isShortcutModifierPressed(modifier)) {
			switch (keyCode) {
				case KeyCode.C:
					_handleCopyKey();
					return;
				case KeyCode.X:
					_handleCutKey();
					return;
				#if !js
				case KeyCode.V:
					_handlePasteKey();
					return;
				#end
				default:
			}
		}

		switch (keyCode) {
			case KeyCode.BACKSPACE:
				_handleBackspaceKey();
			case KeyCode.DELETE:
				_handleDeleteForwardKey();
			case KeyCode.TAB:
			case KeyCode.LEFT, KeyCode.RIGHT, KeyCode.UP, KeyCode.DOWN:
				onArrowKeyWithModifier.dispatch(keyCode, modifier);
				onArrowKey.dispatch(keyCode);
			case KeyCode.RETURN:
				_handleReturnKey();
			default:
		}
	}

	private inline function _isShortcutModifierPressed(modifier:KeyModifier):Bool {
		#if mac
		return modifier.metaKey;
		#elseif js
		return modifier.metaKey || modifier.ctrlKey;
		#else
		return modifier.ctrlKey && !modifier.altKey;
		#end
	}

	private #if !debug inline #end function _handleReturnKey():Void {
		if (onReturnKeyRequest != null && onReturnKeyRequest()) {
			return;
		}

		replace("\n", _getSelectionStart(), _getSelectionEnd());
	}

	private function stage_onTextInput(text:String):Void {
		// Can we improve things by using char codes more efficiently rather than strings?
		// https://github.com/openfl/lime/blob/68f531eaba117f578fcdb6a189ad542a4acf9e11/project/src/ExternalInterface.cpp#L1197
		// We could just create a new binding that allows us to use the code directly?

		_handleTextInput(text);
	}

	private function stage_onTextEdit(text:String, start:Int, length:Int):Void {
		if (onTextEditRequest != null && onTextEditRequest(text, start, length)) {
			return;
		}
	}

	private inline function _handleBackspaceKey():Void {
		if (onBackspaceRequest != null && onBackspaceRequest()) {
			return;
		}

		if (hasSelection()) {
			replace("", _getSelectionStart(), _getSelectionEnd());
		} else if (_caretIndex > 0) {
			replace("", _caretIndex - 1, _caretIndex);
		}
	}

	private inline function _handleDeleteForwardKey():Void {
		if (onDeleteForwardRequest != null && onDeleteForwardRequest()) {
			return;
		}

		if (hasSelection()) {
			replace("", _getSelectionStart(), _getSelectionEnd());
		} else if (_caretIndex < _text.length) {
			replace("", _caretIndex, _caretIndex + 1);
		}
	}

	private inline function _handleTextInput(text:String):Void {
		if (onTextInputRequest != null && onTextInputRequest(text)) {
			return;
		}

		replace(text, _getSelectionStart(), _getSelectionEnd());
	}

	private function _handleCopyKey():Void {
		if (onCopyRequest != null && onCopyRequest()) {
			return;
		}
	}

	private function _handleCutKey():Void {
		if (onCutRequest != null && onCutRequest()) {
			return;
		}
	}

	private function _handlePasteKey():Void {
		if (onPasteRequest != null && onPasteRequest()) {
			return;
		}
	}

	public function getTextFormatRange(startIndex:Int, endIndex:Int):RichTextFormat {
		var resolvedStartIndex:Int = _clampIndex(startIndex);
		var resolvedEndIndex:Int = _clampIndex(endIndex);
		if (resolvedEndIndex < resolvedStartIndex) {
			var swapIndex:Int = resolvedStartIndex;
			resolvedStartIndex = resolvedEndIndex;
			resolvedEndIndex = swapIndex;
		}

		if (_text.length == 0 || resolvedStartIndex >= resolvedEndIndex) {
			return new RichTextFormat(null, null, null, null, null);
		}

		var result:RichTextFormat = null;
		for (i in 0...spanTree.length) {
			var span:TextSpan = spanTree.get(i);
			if (span.endIndex <= resolvedStartIndex) {
				continue;
			}

			if (span.startIndex >= resolvedEndIndex) {
				break;
			}

			if (result == null) {
				result = _cloneQueryableFormat(span.format);
			} else {
				_reduceSharedFormat(result, span.format);
			}
		}

		return result == null ? new RichTextFormat(null, null, null, null, null) : result;
	}

	public function setSpan(format:RichTextFormat, startIndex:Int, endIndex:Int):Void {
		if (format == null || _text.length == 0) {
			return;
		}

		var resolvedStartIndex:Int = _clampIndex(startIndex);
		var resolvedEndIndex:Int = _clampIndex(endIndex);
		if (resolvedEndIndex < resolvedStartIndex) {
			var swapIndex:Int = resolvedStartIndex;
			resolvedStartIndex = resolvedEndIndex;
			resolvedEndIndex = swapIndex;
		}

		if (resolvedStartIndex >= resolvedEndIndex) {
			return;
		}

		// Check before splitting spans: an equivalent overlay must not reshape runs,
		// disturb ligature boundaries, invalidate paragraphs or dispatch an update.
		var changed = false;
		var colorOnly = format.color != null;
		var simpleColor = format.__isColorOnlyOverlay();
		for (index in 0...spanTree.length) {
			var span = spanTree.get(index);
			if (span.endIndex <= resolvedStartIndex || span.startIndex >= resolvedEndIndex) continue;
			var merged = simpleColor ? null : RichTextFormat.merge(span.format, format);
			if (simpleColor ? span.format.color != format.color : (!RichTextFormat.equals(span.format, merged) || span.format.__fontCacheKey != merged.__fontCacheKey)) {
				changed = true;
			}
			if (colorOnly) {
				if (!simpleColor && (!RichTextFormat.__equalsExceptColor(span.format, merged) || span.format.__fontCacheKey != merged.__fontCacheKey))
					colorOnly = false;
				else for (segment in span.segments) for (run in segment.runs) if (run.hasAttachment) colorOnly = false;
			}
			if (changed && !colorOnly) break;
		}
		if (!changed) return;
		if (colorOnly && resolvedStartIndex == 0 && resolvedEndIndex == _text.length) {
			// All document glyphs share the new color. Keep shaped runs and layout formats
			// alive; insertion defaults, selection and image attachments are not changed.
			// Empty/newline paragraph metadata can borrow the insertion-default format.
			// Detach that default before tinting any document-owned format references.
			_detachPaintDefault();
			_setDocumentColor(format.color);
			_uniformColorDirty = format.color;
			_dispatchUpdate();
			return;
		}
		if (colorOnly && _isSpanBoundary(resolvedStartIndex) && _isSpanBoundary(resolvedEndIndex)) {
			// Existing format spans already have independent paint ownership. Mutate the
			// shared format objects so paragraph/layout views retain identity and metrics.
			_detachPaintDefault();
			for (i in 0...spanTree.length) {
				var span = spanTree.get(i);
				if (span.endIndex <= resolvedStartIndex || span.startIndex >= resolvedEndIndex) continue;
				span.format.color = format.color;
				for (segment in span.segments) for (run in segment.runs) run.format.color = format.color;
			}
			_spanColorsDirty = true;
			_dispatchUpdate();
			return;
		}
		// Split shaped views only at real cluster boundaries. A range inside a ligature,
		// combining cluster or attachment still uses the authoritative shaping path.
		var reuseShaping = colorOnly && _isShapingBoundary(resolvedStartIndex) && _isShapingBoundary(resolvedEndIndex);

		var selectionBeginIndex:Int = _selectionBeginIndex;
		var selectionEndIndex:Int = _selectionEndIndex;
		var dirtyStartIndex:Int = _getRunStartIndexAt(resolvedStartIndex);
		var splitRange = spanTree.splitRangeBoundaries(resolvedStartIndex, resolvedEndIndex);
		for (i in splitRange.startSpanIndex...splitRange.endSpanIndex) {
			var span:TextSpan = spanTree.get(i);
			span.format = RichTextFormat.merge(span.format, format);
			if (reuseShaping) {
				for (segment in span.segments) for (run in segment.runs) run.format = span.format;
			} else _reshapeSpan(span);
		}
		if (reuseShaping) {
			// splitSpanAt creates borrowed shaped views on both sides. Their paint
			// formats must follow each owning span, not alias the pre-split format.
			for (i in 0...spanTree.length) {
				var span = spanTree.get(i);
				for (segment in span.segments) for (run in segment.runs) run.format = span.format;
			}
		}
		spanTree.mergeAdjacentEquivalentSpans();
		spanTree.removeEmptySpans();
		_markContentDirty(dirtyStartIndex, resolvedStartIndex);
		_setSelectionInternal(selectionBeginIndex, selectionEndIndex);
		_dispatchUpdate();
	}

	private function _isSpanBoundary(index:Int):Bool {
		if (index == 0 || index == _text.length) return true;
		for (i in 0...spanTree.length) if (spanTree.get(i).startIndex == index) return true;
		return false;
	}
	private function _isShapingBoundary(index:Int):Bool {
		if (_isSpanBoundary(index)) return true;
		var span = spanTree.getSpanByCharIndex(index);
		if (span == null) return false;
		for (segment in span.segments) {
			var start = segment.index;
			for (run in segment.runs) {
				if (index == start || index == start + run.length) return true;
				if (index > start && index < start + run.length) {
					if (run.hasAttachment) return false;
					var local = index-start;
					return run.getCharOffsetForGlyphBoundary(run.getGlyphOffsetForCharOffset(local)) == local;
				}
				start += run.length;
			}
		}
		return false;
	}

	public function moveRange(startIndex:Int, endIndex:Int, targetIndex:Int):Bool {
		var resolvedStartIndex:Int = _clampIndex(startIndex);
		var resolvedEndIndex:Int = _clampIndex(endIndex);
		if (resolvedEndIndex < resolvedStartIndex) {
			var swapIndex:Int = resolvedStartIndex;
			resolvedStartIndex = resolvedEndIndex;
			resolvedEndIndex = swapIndex;
		}

		if (resolvedStartIndex >= resolvedEndIndex) {
			return false;
		}

		var resolvedTargetIndex:Int = _clampIndex(targetIndex);
		if (resolvedTargetIndex >= resolvedStartIndex && resolvedTargetIndex <= resolvedEndIndex) {
			return false;
		}

		var movedLength:Int = resolvedEndIndex - resolvedStartIndex;
		var adjustedTargetIndex:Int = resolvedTargetIndex > resolvedEndIndex ? resolvedTargetIndex - movedLength : resolvedTargetIndex;
		var oldText:String = _text;
		var movedText:String = oldText.substring(resolvedStartIndex, resolvedEndIndex);
		var slices:Array<TextFormattedSlice> = _collectFormattedSlices();
		var movedSlices:Array<TextFormattedSlice> = _collectFormattedSliceRange(slices, resolvedStartIndex, resolvedEndIndex);
		if (movedSlices.length == 0) {
			return false;
		}

		var remainingSlices:Array<TextFormattedSlice> = _removeFormattedSliceRange(slices, resolvedStartIndex, resolvedEndIndex);
		var nextSlices:Array<TextFormattedSlice> = _insertFormattedSlices(remainingSlices, adjustedTargetIndex, movedSlices);
		var textWithoutRange:String = oldText.substring(0, resolvedStartIndex) + oldText.substring(resolvedEndIndex);
		_setText(textWithoutRange.substring(0, adjustedTargetIndex) + movedText + textWithoutRange.substring(adjustedTargetIndex));
		_rebuildDocumentFromFormattedSlices(nextSlices);
		var dirtyStartIndex:Int = adjustedTargetIndex < resolvedStartIndex ? adjustedTargetIndex : resolvedStartIndex;
		_markContentDirtyRange(dirtyStartIndex, dirtyStartIndex, oldText, oldText.length, _text, _text.length);
		_setSelectionInternal(adjustedTargetIndex, adjustedTargetIndex + movedLength);
		_dispatchUpdate();
		return true;
	}

	public function shape(characters:String, format:RichTextFormat):GlyphRun {
		return TextShaper.shape(characters, format, _shapingSettings);
	}

	public function reshape(run:GlyphRun):Void {
		TextShaper.reshape(run, _shapingSettings);
	}

	private function _appendSlicePortion(target:Array<TextFormattedSlice>, slice:TextFormattedSlice, localStartIndex:Int, localEndIndex:Int):Void {
		if (slice == null) {
			return;
		}

		var resolvedText:String = _resolveFormattedSliceText(slice.text, slice.attachment);
		var sliceLength:Int = resolvedText.length;
		var clampedStartIndex:Int = localStartIndex < 0 ? 0 : (localStartIndex > sliceLength ? sliceLength : localStartIndex);
		var clampedEndIndex:Int = localEndIndex < 0 ? 0 : (localEndIndex > sliceLength ? sliceLength : localEndIndex);
		if (clampedEndIndex <= clampedStartIndex) {
			return;
		}

		if (slice.attachment != null) {
			if (clampedStartIndex == 0 && clampedEndIndex == sliceLength) {
				_appendFormattedSlice(target, slice.text, slice.format, slice.attachment, slice.resolvedFormat == true);
			}
			return;
		}

		_appendFormattedSlice(target, resolvedText.substring(clampedStartIndex, clampedEndIndex), slice.format, null, slice.resolvedFormat == true);
	}

	private function _collectFormattedSliceRange(source:Array<TextFormattedSlice>, startIndex:Int, endIndex:Int):Array<TextFormattedSlice> {
		var result:Array<TextFormattedSlice> = [];
		var documentIndex:Int = 0;
		for (slice in source) {
			var resolvedText:String = _resolveFormattedSliceText(slice.text, slice.attachment);
			var sliceLength:Int = resolvedText.length;
			var sliceStartIndex:Int = documentIndex;
			var sliceEndIndex:Int = sliceStartIndex + sliceLength;
			if (sliceEndIndex > startIndex && sliceStartIndex < endIndex) {
				var localStartIndex:Int = startIndex > sliceStartIndex ? startIndex - sliceStartIndex : 0;
				var localEndIndex:Int = endIndex < sliceEndIndex ? endIndex - sliceStartIndex : sliceLength;
				_appendSlicePortion(result, slice, localStartIndex, localEndIndex);
			}
			documentIndex = sliceEndIndex;
		}
		return result;
	}

	private function _removeFormattedSliceRange(source:Array<TextFormattedSlice>, startIndex:Int, endIndex:Int):Array<TextFormattedSlice> {
		var result:Array<TextFormattedSlice> = [];
		var documentIndex:Int = 0;
		for (slice in source) {
			var resolvedText:String = _resolveFormattedSliceText(slice.text, slice.attachment);
			var sliceLength:Int = resolvedText.length;
			var sliceStartIndex:Int = documentIndex;
			var sliceEndIndex:Int = sliceStartIndex + sliceLength;
			if (sliceEndIndex <= startIndex || sliceStartIndex >= endIndex) {
				_appendSlicePortion(result, slice, 0, sliceLength);
			} else {
				if (sliceStartIndex < startIndex) {
					_appendSlicePortion(result, slice, 0, startIndex - sliceStartIndex);
				}
				if (sliceEndIndex > endIndex) {
					_appendSlicePortion(result, slice, endIndex - sliceStartIndex, sliceLength);
				}
			}
			documentIndex = sliceEndIndex;
		}
		return result;
	}

	private function _insertFormattedSlices(base:Array<TextFormattedSlice>, insertIndex:Int, insertSlices:Array<TextFormattedSlice>):Array<TextFormattedSlice> {
		var result:Array<TextFormattedSlice> = [];
		var baseLength:Int = 0;
		for (slice in base) {
			baseLength += _resolveFormattedSliceText(slice.text, slice.attachment).length;
		}
		var clampedInsertIndex:Int = insertIndex < 0 ? 0 : (insertIndex > baseLength ? baseLength : insertIndex);
		var documentIndex:Int = 0;
		var inserted:Bool = false;
		for (slice in base) {
			var resolvedText:String = _resolveFormattedSliceText(slice.text, slice.attachment);
			var sliceLength:Int = resolvedText.length;
			var sliceStartIndex:Int = documentIndex;
			var sliceEndIndex:Int = sliceStartIndex + sliceLength;
			if (!inserted) {
				if (clampedInsertIndex <= sliceStartIndex) {
					for (insertSlice in insertSlices) {
						_appendSlicePortion(result, insertSlice, 0, _resolveFormattedSliceText(insertSlice.text, insertSlice.attachment).length);
					}
					inserted = true;
				} else if (clampedInsertIndex < sliceEndIndex) {
					_appendSlicePortion(result, slice, 0, clampedInsertIndex - sliceStartIndex);
					for (insertSlice in insertSlices) {
						_appendSlicePortion(result, insertSlice, 0, _resolveFormattedSliceText(insertSlice.text, insertSlice.attachment).length);
					}
					_appendSlicePortion(result, slice, clampedInsertIndex - sliceStartIndex, sliceLength);
					inserted = true;
					documentIndex = sliceEndIndex;
					continue;
				}
			}
			_appendSlicePortion(result, slice, 0, sliceLength);
			documentIndex = sliceEndIndex;
		}

		if (!inserted) {
			for (insertSlice in insertSlices) {
				_appendSlicePortion(result, insertSlice, 0, _resolveFormattedSliceText(insertSlice.text, insertSlice.attachment).length);
			}
		}

		return result;
	}

	private function _reduceSharedFormat(target:RichTextFormat, comparison:RichTextFormat):Void {
		if (target == null || comparison == null) {
			return;
		}

		var targetFont:String = _getQueryableFontValue(target);
		var comparisonFont:String = _getQueryableFontValue(comparison);
		if (targetFont != comparisonFont) {
			target.font = null;
		} else if (target.font == null) {
			target.font = targetFont;
		}
		if (target.size != comparison.size) {
			target.size = null;
		}
		if (target.bold != comparison.bold) {
			target.bold = null;
		}
		if (target.italic != comparison.italic) {
			target.italic = null;
		}
		if (target.underline != comparison.underline) {
			target.underline = null;
		}
		if (target.color != comparison.color) {
			target.color = null;
		}
		if (target.url != comparison.url) {
			target.url = null;
		}
		if (target.target != comparison.target) {
			target.target = null;
		}
		if (target.kerning != comparison.kerning) {
			target.kerning = null;
		}
		if (target.align != comparison.align) {
			target.align = null;
		}
		if (target.leftMargin != comparison.leftMargin) {
			target.leftMargin = null;
		}
		if (target.rightMargin != comparison.rightMargin) {
			target.rightMargin = null;
		}
		if (target.indent != comparison.indent) {
			target.indent = null;
		}
		if (target.leading != comparison.leading) {
			target.leading = null;
		}
		if (target.blockIndent != comparison.blockIndent) {
			target.blockIndent = null;
		}
		if (target.bullet != comparison.bullet) {
			target.bullet = null;
		}
		if (target.letterSpacing != comparison.letterSpacing) {
			target.letterSpacing = null;
		}
		if (StrikethroughFormatExtension.getStrikethrough(target) != StrikethroughFormatExtension.getStrikethrough(comparison)) {
			StrikethroughFormatExtension.setStrikethrough(target, null);
		}
		@:privateAccess target.__reduceSharedExtensionValues(comparison);
		if (!RichTextFormat.tabStopsEqual(target.tabStops, comparison.tabStops)) {
			target.tabStops = null;
		}
	}

	private inline function _cloneQueryableFormat(format:RichTextFormat):RichTextFormat {
		var source:RichTextFormat = format == null ? _getActiveFormat() : format;
		if (source == null) {
			return new RichTextFormat(null, null, null, null, null);
		}

		var cloned:RichTextFormat = source.clone();
		if (cloned.font == null) {
			cloned.font = _getQueryableFontValue(source);
		}
		return cloned;
	}

	private inline function _getQueryableFontValue(format:RichTextFormat):String {
		if (format == null) {
			return null;
		}
		if (format.font != null) {
			return format.font;
		}
		var resolvedFont = @:privateAccess format.__font;
		return resolvedFont != null ? resolvedFont.fontName : null;
	}

	public inline function replace(text:String, startIndex:Int, endIndex:Int):Void {
		var replacementText:String = text == null ? "" : text;
		if (replacementText.length == 0) {
			_wrapCaretAffinity = WRAP_CARET_CURRENT_LINE;
		} else if (replacementText.indexOf("\n") != -1) {
			_wrapCaretAffinity = WRAP_CARET_CURRENT_LINE;
		} else {
			_wrapCaretAffinity = WRAP_CARET_PREVIOUS_LINE;
		}
		var replaceStartIndex:Int = _clampIndex(startIndex);
		var replaceEndIndex:Int = _clampIndex(endIndex);
		if (replaceEndIndex < replaceStartIndex) {
			var swapIndex:Int = replaceStartIndex;
			replaceStartIndex = replaceEndIndex;
			replaceEndIndex = swapIndex;
		}

		if (_text.substring(replaceStartIndex, replaceEndIndex) == replacementText) {
			_setSelectionInternal(replaceStartIndex + replacementText.length, replaceStartIndex + replacementText.length);
			_dispatchUpdate();
			return;
		}

		if (spanTree.length > 1 && _replaceViaFormattedSlices(replacementText, replaceStartIndex, replaceEndIndex)) {
			_setSelectionInternal(replaceStartIndex + replacementText.length, replaceStartIndex + replacementText.length);
			_dispatchUpdate();
			return;
		}

		if (replaceStartIndex != replaceEndIndex) {
			_prepareLocalizedReplaceRuns(replaceStartIndex, replaceEndIndex);
		}

		if (replaceStartIndex != replaceEndIndex && _tryInlineReplace(replacementText, replaceStartIndex, replaceEndIndex)) {
			_setSelectionInternal(replaceStartIndex + replacementText.length, replaceStartIndex + replacementText.length);
			_dispatchUpdate();
			return;
		}

		if (replaceStartIndex != replaceEndIndex && _trySegmentReplace(replacementText, replaceStartIndex, replaceEndIndex)) {
			_setSelectionInternal(replaceStartIndex + replacementText.length, replaceStartIndex + replacementText.length);
			_dispatchUpdate();
			return;
		}

		if (replaceStartIndex != replaceEndIndex) {
			delete(replaceStartIndex, replaceEndIndex, false);
		}

		if (replacementText.length > 0) {
			insert(replacementText, replaceStartIndex, false);
		}

		_setSelectionInternal(replaceStartIndex + replacementText.length, replaceStartIndex + replacementText.length);
		_dispatchUpdate();
	}

	private function _prepareLocalizedReplaceRuns(replaceStartIndex:Int, replaceEndIndex:Int):Void {
		if (spanTree.length == 0 || replaceStartIndex >= replaceEndIndex) {
			return;
		}

		var targetSpan:TextSpan = spanTree.last;
		if (targetSpan == null || targetSpan.segments.length == 0) {
			return;
		}

		var targetSegment:TextSegment = targetSpan.getSegmentByIndex(replaceStartIndex);
		if (targetSegment == null) {
			return;
		}

		var endLookupIndex:Int = replaceEndIndex - 1;
		var endSegment:TextSegment = targetSpan.getSegmentByIndex(endLookupIndex);
		if (endSegment == null || endSegment != targetSegment || targetSegment.runs.length == 0) {
			return;
		}

		var targetRun:GlyphRun = targetSegment.getGlyphRunByIndex(replaceStartIndex);
		if (targetRun == null || targetRun.isNewline || targetRun.hasAttachment) {
			return;
		}

		var targetRunIndex:Int = targetRun.getLocalIndex();
		if (targetRunIndex < 0) {
			return;
		}

		var targetRunStartIndex:Int = targetSegment.index + targetRun.getIndex();
		if (!_shouldRetokenizeRunForLocalizedReplace(targetRun, replaceStartIndex, replaceEndIndex, targetRunStartIndex)) {
			return;
		}

		var replacementRuns:Array<GlyphRun> = _createLocalizedEditRuns(targetRun);
		if (replacementRuns.length <= 1) {
			return;
		}

		targetSegment.replaceRunRange(targetRunIndex, 1, replacementRuns, 0);
		_syncDocumentRootMetadata(targetSegment);
	}

	private static inline function _isLocalizedEditWhitespaceChar(charCode:Int):Bool {
		return charCode == 32 || charCode == 9;
	}

	private function _shouldRetokenizeRunForLocalizedReplace(targetRun:GlyphRun, replaceStartIndex:Int, replaceEndIndex:Int, targetRunStartIndex:Int):Bool {
		if (targetRun == null || targetRun.length < LOCALIZED_REPLACE_RETOKENIZE_MIN_RUN_LENGTH || targetRun.isNewline || targetRun.hasAttachment) {
			return false;
		}

		var localStartIndex:Int = replaceStartIndex - targetRunStartIndex;
		var localEndIndex:Int = replaceEndIndex - targetRunStartIndex;
		if (localStartIndex < 0 || localEndIndex > targetRun.length || localStartIndex >= localEndIndex) {
			return false;
		}

		if (localStartIndex == 0 && localEndIndex == targetRun.length) {
			return false;
		}

		var chars:String = targetRun.chars;
		if (chars == null || chars.length != targetRun.length) {
			return false;
		}

		for (i in 0...chars.length) {
			if (_isLocalizedEditWhitespaceChar(chars.charCodeAt(i))) {
				return true;
			}
		}

		return false;
	}

	private function _createLocalizedEditRuns(targetRun:GlyphRun):Array<GlyphRun> {
		var runs:Array<GlyphRun> = [];
		if (targetRun == null || targetRun.length == 0) {
			return runs;
		}

		var tokenStartIndex:Int = 0;
		for (charIndex in 0...targetRun.length) {
			var charCode:Int = targetRun.chars.charCodeAt(charIndex);
			if (!_isLocalizedEditWhitespaceChar(charCode)) {
				continue;
			}

			if (charIndex > tokenStartIndex) {
				runs.push(targetRun.sliceShaped(tokenStartIndex, charIndex));
			}

			runs.push(targetRun.sliceShaped(charIndex, charIndex + 1));
			tokenStartIndex = charIndex + 1;
		}

		if (tokenStartIndex < targetRun.length) {
			runs.push(targetRun.sliceShaped(tokenStartIndex, targetRun.length));
		}

		return runs;
	}

	private function _tryInlineReplace(replacementText:String, replaceStartIndex:Int, replaceEndIndex:Int):Bool {
		if (replacementText.indexOf("\n") != -1 || spanTree.length == 0 || replaceStartIndex == replaceEndIndex) {
			return false;
		}

		var targetSegment:TextSegment = spanTree.last != null ? spanTree.last.lastSegment : null;
		if (targetSegment == null || targetSegment.runs.length == 0) {
			return false;
		}

		var targetRun:GlyphRun = targetSegment.getGlyphRunByIndex(replaceStartIndex);
		if (targetRun == null || targetRun.isNewline) {
			return false;
		}

		var targetRunStartIndex:Int = targetSegment.index + targetRun.getIndex();
		var localStartIndex:Int = replaceStartIndex - targetRunStartIndex;
		var localEndIndex:Int = replaceEndIndex - targetRunStartIndex;
		if (localStartIndex < 0 || localEndIndex > targetRun.length || localStartIndex > localEndIndex) {
			return false;
		}

		var updatedChars:String = targetRun.chars.substring(0, localStartIndex) + replacementText + targetRun.chars.substring(localEndIndex);
		if (updatedChars.length == 0) {
			return false;
		}

		var dirtyStartIndex:Int = targetRunStartIndex;
		targetRun.chars = updatedChars;
		reshape(targetRun);
		targetSegment.length += replacementText.length - (replaceEndIndex - replaceStartIndex);
		targetSegment.lastSearchedRunIndex = -1;
		var oldText:String = _text;
		_setText(_text.substring(0, replaceStartIndex) + replacementText + _text.substring(replaceEndIndex));
		_markContentDirtyRange(dirtyStartIndex, replaceStartIndex, oldText, replaceEndIndex, _text, replaceStartIndex + replacementText.length);
		return true;
	}

	private function _trySegmentReplace(replacementText:String, replaceStartIndex:Int, replaceEndIndex:Int):Bool {
		if (spanTree.length == 0 || replaceStartIndex >= replaceEndIndex) {
			return false;
		}

		var targetSpan:TextSpan = spanTree.last;
		if (targetSpan == null || targetSpan.segments.length == 0) {
			return false;
		}

		var targetSegment:TextSegment = targetSpan.getSegmentByIndex(replaceStartIndex);
		if (targetSegment == null) {
			return false;
		}

		var endLookupIndex:Int = replaceEndIndex - 1;
		var endSegment:TextSegment = targetSpan.getSegmentByIndex(endLookupIndex);
		if (endSegment == null || endSegment != targetSegment || targetSegment.runs.length == 0) {
			return false;
		}

		var startRun:GlyphRun = targetSegment.getGlyphRunByIndex(replaceStartIndex);
		var endRun:GlyphRun = targetSegment.getGlyphRunByIndex(endLookupIndex);
		if (startRun == null || endRun == null) {
			return false;
		}

		var startRunIndex:Int = startRun.getLocalIndex();
		var endRunIndex:Int = endRun.getLocalIndex();
		if (startRunIndex < 0 || endRunIndex < startRunIndex) {
			return false;
		}

		var startRunStartIndex:Int = targetSegment.index + startRun.getIndex();
		var endRunStartIndex:Int = targetSegment.index + endRun.getIndex();
		var localStartIndex:Int = replaceStartIndex - startRunStartIndex;
		var localEndIndex:Int = replaceEndIndex - endRunStartIndex;
		if (localStartIndex < 0 || localEndIndex < 0 || localStartIndex > startRun.length || localEndIndex > endRun.length) {
			return false;
		}

		if (_tryMergedSegmentReplace(replacementText, replaceStartIndex, replaceEndIndex, targetSegment, startRun, endRun, startRunIndex, endRunIndex,
			startRunStartIndex, localStartIndex, localEndIndex)) {
			return true;
		}

		var dirtyStartIndex:Int = startRunStartIndex;
		var replacementFormat:RichTextFormat = startRun.format;
		if (replacementFormat == null) {
			replacementFormat = endRun.format;
		}

		if (replacementFormat == null) {
			replacementFormat = _getActiveFormat();
		}

		if (!startRun.isNewline && !endRun.isNewline && !RichTextFormat.equals(startRun.format, endRun.format)) {
			return false;
		}

		var prefixText:String = startRun.isNewline ? "" : startRun.chars.substring(0, localStartIndex);
		var suffixText:String = endRun.isNewline ? "" : endRun.chars.substring(localEndIndex);
		var mergedText:String = prefixText + replacementText + suffixText;
		var replacementRuns:Array<GlyphRun> = _createRuns(mergedText, replacementFormat);

		var removeCount:Int = (endRunIndex - startRunIndex) + 1;
		var lengthDelta:Int = replacementText.length - (replaceEndIndex - replaceStartIndex);
		targetSegment.replaceRunRange(startRunIndex, removeCount, replacementRuns, lengthDelta);
		targetSegment.normalizeAround(startRunIndex);
		_syncDocumentRootMetadata(targetSegment);
		var oldText:String = _text;
		_setText(_text.substring(0, replaceStartIndex) + replacementText + _text.substring(replaceEndIndex));
		_markContentDirtyRange(dirtyStartIndex, replaceStartIndex, oldText, replaceEndIndex, _text, replaceStartIndex + replacementText.length);
		return true;
	}

	private function _tryMergedSegmentReplace(replacementText:String, replaceStartIndex:Int, replaceEndIndex:Int, targetSegment:TextSegment, startRun:GlyphRun,
			endRun:GlyphRun, startRunIndex:Int, endRunIndex:Int, startRunStartIndex:Int, localStartIndex:Int, localEndIndex:Int):Bool {
		if (replacementText.indexOf("\n") != -1 || startRun == null || endRun == null || startRun.isNewline || endRun.isNewline) {
			return false;
		}

		if (!RichTextFormat.equals(startRun.format, endRun.format)) {
			return false;
		}

		var prefixText:String = startRun.chars.substring(0, localStartIndex);
		var suffixText:String = endRun.chars.substring(localEndIndex);
		var updatedChars:String = prefixText + replacementText + suffixText;
		if (updatedChars.length == 0) {
			return false;
		}

		startRun.chars = updatedChars;
		reshape(startRun);

		var removeCount:Int = endRunIndex - startRunIndex;
		if (removeCount > 0) {
			targetSegment.runs.splice(startRunIndex + 1, removeCount);
		}

		targetSegment.length += replacementText.length - (replaceEndIndex - replaceStartIndex);
		_syncDocumentRootMetadata(targetSegment);
		var oldText:String = _text;
		_setText(_text.substring(0, replaceStartIndex) + replacementText + _text.substring(replaceEndIndex));
		_markContentDirtyRange(startRunStartIndex, replaceStartIndex, oldText, replaceEndIndex, _text, replaceStartIndex + replacementText.length);
		return true;
	}

	public #if !debug inline #end function insert(text:String, index:Int, dispatch:Bool = true):Void {
		var insertText:String = text == null ? "" : text;
		if (insertText.length == 0) {
			if (dispatch) {
				_dispatchUpdate();
			}
			return;
		}

		var insertIndex:Int = _clampIndex(index);
		if (insertIndex == _text.length) {
			append(insertText, dispatch);
			return;
		}

		var originText:String = _text;
		var prefix:String = originText.substring(0, insertIndex);
		var suffix:String = originText.substring(insertIndex);
		_setText(prefix + insertText + suffix);

		var targetSegment:TextSegment = _ensureDocumentRoot();
		var dirtyStartIndex:Int = insertIndex;
		var runsToInsert:Array<GlyphRun> = _createRuns(insertText, _getInsertionFormat(insertIndex));
		var normalizeRunIndex:Int = -1;
		if (targetSegment.runs.length == 0) {
			for (i in 0...runsToInsert.length) {
				targetSegment.add(runsToInsert[i]);
			}
			normalizeRunIndex = targetSegment.runs.length - 1;
		} else {
			var targetRun:GlyphRun = targetSegment.getGlyphRunByIndex(insertIndex);
			if (targetRun == null) {
				for (i in 0...runsToInsert.length) {
					targetSegment.add(runsToInsert[i]);
				}
				normalizeRunIndex = targetSegment.runs.length - runsToInsert.length;
			} else {
				var insertionIndex:Int = targetRun.getLocalIndex();
				var targetRunStartIndex:Int = targetSegment.index + targetRun.getIndex();
				dirtyStartIndex = targetRunStartIndex;
				var localIndex:Int = insertIndex - targetRunStartIndex;

				if (localIndex > 0 && localIndex < targetRun.length) {
					var trailingRun:GlyphRun = targetRun.split(localIndex);
					// split() shrinks targetRun in place without updating the
					// parent segment length; insert() then re-adds the trailing
					// portion's length. Decrement here so segment.length is not
					// double-counted by the split-off portion.
					targetSegment.length -= trailingRun.length;
					targetSegment.insert(insertionIndex + 1, trailingRun);
					insertionIndex++;
				} else if (localIndex == targetRun.length) {
					insertionIndex++;
				}

				for (i in 0...runsToInsert.length) {
					targetSegment.insert(insertionIndex + i, runsToInsert[i]);
				}
				normalizeRunIndex = insertionIndex;
			}
		}

		if (normalizeRunIndex >= 0) {
			targetSegment.normalizeAround(normalizeRunIndex);
		} else {
			targetSegment.compactRuns();
		}
		_syncDocumentRootMetadata(targetSegment);
		_markContentDirtyRange(dirtyStartIndex, insertIndex, originText, insertIndex, _text, insertIndex + insertText.length);
		if (dispatch) {
			_dispatchUpdate();
		}
	}

	/***
		`append()` Adds to the end of the tree. If the last segment is a space, 
		we start a new glyph run and work with that. If the last segment isnÃƒÆ’Ã‚Â¢ÃƒÂ¢Ã¢â‚¬Å¡Ã‚Â¬ÃƒÂ¢Ã¢â‚¬Å¾Ã‚Â¢t a space, 
		we add to the last glyph run. If we are appending, we give it its own glyph run. 
		If the appended text contains multiple spaces in a row, each has its own glyph run. 
		If the appended text contains a variety of spaces and regular glyphs, we separate them
		appropriately. We also give each new line its own special glyph run. 
	**/
	public #if !debug inline #end function append(text:String, dispatch:Bool = true):Void {
		var appendText:String = text == null ? "" : text;
		if (appendText.length == 0) {
			if (dispatch) {
				_dispatchUpdate();
			}
			return;
		}

		var appendStartIndex:Int = _text.length;
		var originText:String = _text;
		_setText(_text + appendText);
		var targetSegment:TextSegment = _ensureDocumentRoot();
		var dirtyStartIndex:Int = appendStartIndex;
		var existingLastRun:GlyphRun = targetSegment.lastRun;
		if (existingLastRun != null) {
			dirtyStartIndex = targetSegment.index + existingLastRun.getIndex();
		}
		var runsToAppend:Array<GlyphRun> = _createRuns(appendText, _getInsertionFormat(appendStartIndex));
		var appendStartRunIndex:Int = 0;
		if (existingLastRun != null && runsToAppend.length > 0 && _runsCanMerge(existingLastRun, runsToAppend[0])) {
			var mergedRun:GlyphRun = runsToAppend[0];
			existingLastRun.concat(mergedRun);
			targetSegment.length += mergedRun.length;
			appendStartRunIndex = 1;
		}

		for (i in appendStartRunIndex...runsToAppend.length) {
			targetSegment.add(runsToAppend[i]);
		}

		_syncDocumentRootMetadata(targetSegment);
		_markContentDirtyRange(dirtyStartIndex, appendStartIndex, originText, appendStartIndex, _text, _text.length);
		if (dispatch) {
			_dispatchUpdate();
		}
	}

	public #if !debug inline #end function delete(startIndex:Int, endIndex:Int, dispatch:Bool = true):Void {
		var deleteStartIndex:Int = _clampIndex(startIndex);
		var deleteEndIndex:Int = _clampIndex(endIndex);
		if (deleteStartIndex >= deleteEndIndex) {
			return;
		}

		var dirtyStartIndex:Int = _getRunStartIndexAt(deleteStartIndex);
		var originText:String = _text;
		spanTree.deleteGlyphsByRange(deleteStartIndex, deleteEndIndex);
		_sliceText(deleteStartIndex, deleteEndIndex);
		_setSelectionInternal(deleteStartIndex, deleteStartIndex);
		_markContentDirtyRange(dirtyStartIndex, deleteStartIndex, originText, deleteEndIndex, _text, deleteStartIndex);
		if (dispatch) {
			_dispatchUpdate();
		}
	}

	private inline function _sliceText(startIndex:Int, endIndex:Int):Void {
		var partA:String = _text.substring(0, startIndex);
		var partB:String = _text.substring(endIndex);
		_text = partA + partB;
	}

}
