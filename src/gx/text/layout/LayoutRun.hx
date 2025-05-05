package gx.text.layout;

import lime.text.Glyph;
import gx.errors.RangeError;
import gx.text.RichTextFormat;
import gx.text.engine.GlyphRun;
import gx.text.engine.TextInlineAttachment;

final class LayoutRun {
	private static inline var HIT_TEST_EPSILON:Float = 0.005;

	public var attachment(get, never):Null<TextInlineAttachment>;
	public var source(default, null):GlyphRun;
	public var format(default, null):RichTextFormat;
	public var hasAttachment(get, never):Bool;
	public var chars(default, null):String;
	public var width(default, null):Float;
	public var rawWidth(default, null):Float;
	public var layoutWidth(default, null):Float;
	public var isNewline(default, null):Bool;
	public var length(get, never):Int;
	public var glyphLength(get, never):Int;

	private var _startChar:Int;
	private var _endChar:Int;
	private var _startGlyph:Int;
	private var _endGlyph:Int;
	private var _baseX:Float;
	private var _sourceVersion:Int;
	private var _activeMetricsModel:LayoutMetricsModel;
	private var _rawGlyphPenPositions:Array<Float>;
	private var _layoutGlyphPenPositions:Array<Float>;
	private var _compiledBaseX:Float;
	private var _justifiedBoundaryOffsets:Array<Float>;
	private var _justifiedTotalOffset:Float;

	public function new(source:GlyphRun, startChar:Int, endChar:Int) {
		this.source = source;
		this.format = source.format;
		this.isNewline = source.isNewline;
		_startChar = startChar;
		_endChar = endChar;
		_refreshFromSource();
	}

	private inline function get_attachment():Null<TextInlineAttachment> {
		return source == null ? null : source.attachment;
	}

	private inline function get_hasAttachment():Bool {
		return source != null && source.hasAttachment;
	}

	private function _refreshFromSource():Void {
		_startGlyph = source.getGlyphOffsetForCharOffset(_startChar);
		_endGlyph = source.getGlyphOffsetForCharOffset(_endChar);
		_baseX = source.getXAtCharOffset(_startChar);
		rawWidth = source.getXAtCharOffset(_endChar) - _baseX;
		width = rawWidth;
		layoutWidth = rawWidth;
		chars = (_startChar == 0 && _endChar == source.length) ? source.chars : source.chars.substring(_startChar, _endChar);
		_activeMetricsModel = null;
		_rawGlyphPenPositions = null;
		_layoutGlyphPenPositions = null;
		_compiledBaseX = 0.0;
		_justifiedBoundaryOffsets = null;
		_justifiedTotalOffset = 0.0;
		_sourceVersion = source.version;
	}

	private function _ensureSynchronized():Void {
		if (_sourceVersion != source.version) {
			_refreshFromSource();
		}
	}

	public static function fromGlyphRun(source:GlyphRun):LayoutRun {
		return new LayoutRun(source, 0, source.length);
	}

	public function slice(startChar:Int, endChar:Int):LayoutRun {
		if (startChar < 0 || endChar > length || startChar > endChar) {
			throw new RangeError("Invalid layout slice range.");
		}

		return new LayoutRun(source, _startChar + startChar, _startChar + endChar);
	}

	public function getGlyphAt(index:Int):Glyph {
		_ensureSynchronized();
		return source.getGlyphAt(_startGlyph + index);
	}

	public function getGlyphAdvanceAt(index:Int):Float {
		_ensureSynchronized();
		return source.getGlyphAdvanceAt(_startGlyph + index);
	}

	public function getGlyphXOffsetAt(index:Int):Float {
		_ensureSynchronized();
		return source.getGlyphXOffsetAt(_startGlyph + index);
	}

	public function getGlyphYOffsetAt(index:Int):Float {
		_ensureSynchronized();
		return source.getGlyphYOffsetAt(_startGlyph + index);
	}

	public function getRawGlyphPenXAt(glyphOffset:Int):Float {
		_ensureSynchronized();
		var clampedOffset:Int = _clampGlyphOffset(glyphOffset);
		if (clampedOffset >= glyphLength) {
			return rawWidth;
		}

		_ensureRawGlyphPenPositions();
		return _rawGlyphPenPositions[clampedOffset];
	}

	public function getLayoutGlyphPenXAt(glyphOffset:Int):Float {
		_ensureSynchronized();
		var clampedOffset:Int = _clampGlyphOffset(glyphOffset);
		if (clampedOffset >= glyphLength) {
			return getRawGlyphPenXAt(clampedOffset);
		}

		var justificationOffset:Float = _getJustificationOffsetAtGlyphBoundary(clampedOffset);
		if (_usesCompiledMetricsModel(_activeMetricsModel)) {
			_ensureLayoutGlyphPenPositions();
			return _layoutGlyphPenPositions[clampedOffset] + justificationOffset;
		}

		return getRawGlyphPenXAt(clampedOffset) + justificationOffset;
	}

	public function getRawXAtCharOffset(charOffset:Int):Float {
		_ensureSynchronized();
		return source.getXAtCharOffset(_startChar + _clampCharOffset(charOffset)) - _baseX;
	}

	public function getGlyphOffsetForCharOffset(charOffset:Int):Int {
		_ensureSynchronized();
		return source.getGlyphOffsetForCharOffset(_startChar + _clampCharOffset(charOffset)) - _startGlyph;
	}

	public function getCharOffsetForGlyphBoundary(glyphOffset:Int):Int {
		_ensureSynchronized();
		return source.getCharOffsetForGlyphBoundary(_startGlyph + _clampGlyphOffset(glyphOffset)) - _startChar;
	}

	public function getRawCharWidthAt(charOffset:Int):Float {
		_ensureSynchronized();
		var clampedOffset:Int = _clampCharOffset(charOffset);
		if (clampedOffset >= length) {
			return 0.0;
		}

		return source.getXAtCharOffset(_startChar + clampedOffset + 1) - source.getXAtCharOffset(_startChar + clampedOffset);
	}

	public function getXAtCharOffset(charOffset:Int):Float {
		_ensureSynchronized();
		var clampedOffset:Int = _clampCharOffset(charOffset);
		if (_usesCompiledMetricsModel(_activeMetricsModel)) {
			return (source.getCompiledXAtCharOffset(_startChar + clampedOffset) - _compiledBaseX) + _getJustificationOffsetAtCharBoundary(clampedOffset);
		}

		return getRawXAtCharOffset(clampedOffset) + _getJustificationOffsetAtCharBoundary(clampedOffset);
	}

	public function getCharWidthAt(charOffset:Int):Float {
		_ensureSynchronized();
		var clampedOffset:Int = _clampCharOffset(charOffset);
		if (clampedOffset >= length) {
			return 0.0;
		}

		return getXAtCharOffset(clampedOffset + 1) - getXAtCharOffset(clampedOffset);
	}

	public function getLayoutXAtCharOffset(charOffset:Int):Float {
		return getXAtCharOffset(charOffset);
	}

	public function getLayoutCharWidthAt(charOffset:Int):Float {
		return getCharWidthAt(charOffset);
	}

	public function isOnTrackedRightEdge(localX:Float):Bool {
		_ensureSynchronized();
		if (length <= 0 || Math.abs(localX - width) > HIT_TEST_EPSILON) {
			return false;
		}

		var lastCharOffset:Int = length - 1;
		var startX:Float = getXAtCharOffset(lastCharOffset);
		var endX:Float = getXAtCharOffset(length);
		return _shouldUseAdvanceCaretBoundary(lastCharOffset, startX, endX);
	}

	public static function getNearestHitBoundaryX(startX:Float, endX:Float, charValue:String):Float {
		return EmbeddedNormalHitTestingPolicy.getHeuristicBoundaryX(startX, endX);
	}

	public function getNearestHitBoundaryXAt(charOffset:Int):Float {
		_ensureSynchronized();
		var clampedOffset:Int = _clampCharOffset(charOffset);
		var startX:Float = getXAtCharOffset(clampedOffset);
		var endX:Float = getXAtCharOffset(clampedOffset + 1);
		if (!_shouldUseAdvanceCaretBoundary(clampedOffset, startX, endX)) {
			return EmbeddedNormalHitTestingPolicy.getHeuristicBoundaryX(startX, endX);
		}

		var rawStart:Float = getRawXAtCharOffset(clampedOffset);
		var rawEnd:Float = getRawXAtCharOffset(clampedOffset + 1);
		var currentChar:String = chars.charAt(clampedOffset);
		var nextChar:String = clampedOffset < length - 1 ? chars.charAt(clampedOffset + 1) : "";
		var previousChar:String = clampedOffset > 0 ? chars.charAt(clampedOffset - 1) : "";
		// LayoutRun now just gathers the local slot geometry. The AIR-specific tiny
		// text regime lives in EmbeddedNormalHitTestingPolicy.
		return EmbeddedNormalHitTestingPolicy.resolveRunBoundaryX(startX, endX, rawStart, rawEnd, format, currentChar, previousChar, nextChar);
	}

	public function applyMetricsModel(model:LayoutMetricsModel):Void {
		_ensureSynchronized();
		if (_activeMetricsModel == model) {
			return;
		}

		_activeMetricsModel = model;

		switch (model) {
			case RAW:
				_layoutGlyphPenPositions = null;
				_compiledBaseX = 0.0;
				width = rawWidth;
				layoutWidth = rawWidth;

			case COMPILED_ASSET_NORMAL:
				_compiledBaseX = source.getCompiledXAtCharOffset(_startChar);
				_layoutGlyphPenPositions = null;
				width = source.getCompiledXAtCharOffset(_endChar) - _compiledBaseX;
				layoutWidth = width;
		}

		_applyJustificationWidth();
	}

	public function clearJustification():Void {
		_justifiedBoundaryOffsets = null;
		_justifiedTotalOffset = 0.0;
		_applyJustificationWidth();
	}

	public function setJustificationOffsets(boundaryOffsets:Array<Float>):Void {
		if (boundaryOffsets == null || boundaryOffsets.length != length + 1) {
			clearJustification();
			return;
		}

		_justifiedBoundaryOffsets = boundaryOffsets;
		_justifiedTotalOffset = boundaryOffsets[boundaryOffsets.length - 1];
		_applyJustificationWidth();
	}

	public function getCharOffsetAtX(x:Float, nearest:Bool = false):Int {
		_ensureSynchronized();
		if (length == 0) {
			return 0;
		}

		if (x <= 0) {
			return 0;
		}

		if (x >= layoutWidth) {
			return length;
		}

		for (i in 0...length) {
			var startX:Float = getXAtCharOffset(i);
			var endX:Float = getXAtCharOffset(i + 1);
			var onTrackedRightEdge:Bool = nearest && _shouldUseAdvanceCaretBoundary(i, startX, endX) && Math.abs(x - endX) <= HIT_TEST_EPSILON;
			if (x < endX || onTrackedRightEdge || i == length - 1) {
				if (nearest) {
					var nextBoundary:Float = getNearestHitBoundaryXAt(i);
					var resolvedOffset:Int = x < nextBoundary - HIT_TEST_EPSILON ? i : i + 1;
					if (resolvedOffset == i + 1 && format != null && format.__resolvedSize == 4 && i + 1 < length) {
						var currentWidth:Float = endX - startX;
						var currentChar:String = chars.charAt(i);
						var nextChar:String = chars.charAt(i + 1);
						var nextNextChar:String = i + 2 < length ? chars.charAt(i + 2) : "";
						var nextWidth:Float = getXAtCharOffset(i + 2) - getXAtCharOffset(i + 1);
						if (EmbeddedNormalHitTestingPolicy.shouldCascadeRightEdgeHandoff(format.__resolvedSize, currentChar, currentWidth, nextChar, nextNextChar, nextWidth,
							x, endX)) {
							resolvedOffset++;
						}
					}
					return resolvedOffset;
				}

				return i;
			}
		}

		return length;
	}

	private function get_length():Int {
		return _endChar - _startChar;
	}

	private function get_glyphLength():Int {
		_ensureSynchronized();
		return _endGlyph - _startGlyph;
	}

	private function _clampCharOffset(value:Int):Int {
		if (value < 0) {
			return 0;
		}

		if (value > length) {
			return length;
		}

		return value;
	}

	private function _clampGlyphOffset(value:Int):Int {
		if (value < 0) {
			return 0;
		}

		if (value > glyphLength) {
			return glyphLength;
		}

		return value;
	}

	private function _shouldUseAdvanceCaretBoundary(charOffset:Int, startX:Float, endX:Float):Bool {
		var rawWidth:Float = getRawXAtCharOffset(charOffset + 1) - getRawXAtCharOffset(charOffset);
		return EmbeddedNormalHitTestingPolicy.shouldUseRunBoundary(_activeMetricsModel, format, chars.charAt(charOffset), rawWidth, endX - startX);
	}

	private function _applyJustificationWidth():Void {
		if (_usesCompiledMetricsModel(_activeMetricsModel)) {
			width = (source.getCompiledXAtCharOffset(_endChar) - _compiledBaseX) + _justifiedTotalOffset;
		} else {
			width = rawWidth + _justifiedTotalOffset;
		}
		layoutWidth = width;
	}

	private function _getJustificationOffsetAtCharBoundary(charOffset:Int):Float {
		if (_justifiedBoundaryOffsets == null) {
			return 0.0;
		}

		var clampedOffset:Int = _clampCharOffset(charOffset);
		return _justifiedBoundaryOffsets[clampedOffset];
	}

	private function _getJustificationOffsetAtGlyphBoundary(glyphOffset:Int):Float {
		if (_justifiedBoundaryOffsets == null) {
			return 0.0;
		}

		var localCharOffset:Int = source.getCharOffsetForGlyphBoundary(_startGlyph + _clampGlyphOffset(glyphOffset)) - _startChar;
		if (localCharOffset < 0) {
			localCharOffset = 0;
		} else if (localCharOffset > length) {
			localCharOffset = length;
		}
		return _justifiedBoundaryOffsets[localCharOffset];
	}

	private function _ensureRawGlyphPenPositions():Void {
		if (_rawGlyphPenPositions != null && _rawGlyphPenPositions.length == glyphLength) {
			return;
		}

		var positions:Array<Float> = [];
		var currentX:Float = 0.0;
		for (i in 0...glyphLength) {
			positions.push(currentX);
			currentX += getGlyphAdvanceAt(i);
		}
		_rawGlyphPenPositions = positions;
	}

	private function _ensureLayoutGlyphPenPositions():Void {
		if (!_usesCompiledMetricsModel(_activeMetricsModel)) {
			_layoutGlyphPenPositions = null;
			return;
		}

		if (_layoutGlyphPenPositions != null && _layoutGlyphPenPositions.length == glyphLength) {
			return;
		}

		_ensureRawGlyphPenPositions();
		var positions:Array<Float> = [];
		for (i in 0...glyphLength) {
			var localCharOffset:Int = source.getCharOffsetForGlyphBoundary(_startGlyph + i) - _startChar;
			if (localCharOffset < 0) {
				localCharOffset = 0;
			} else if (localCharOffset > length) {
				localCharOffset = length;
			}

			var rawBoundaryX:Float = source.getXAtCharOffset(_startChar + localCharOffset) - _baseX;
			var compiledBoundaryX:Float = source.getCompiledXAtCharOffset(_startChar + localCharOffset) - _compiledBaseX;
			positions.push(_rawGlyphPenPositions[i] + (compiledBoundaryX - rawBoundaryX));
		}

		_layoutGlyphPenPositions = positions;
	}

	private static inline function _usesCompiledMetricsModel(model:LayoutMetricsModel):Bool {
		return model == LayoutMetricsModel.COMPILED_ASSET_NORMAL;
	}

}
