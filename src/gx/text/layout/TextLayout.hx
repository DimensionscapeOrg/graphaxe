package gx.text.layout;

import gx.math.Rectangle;
import gx.text.AntiAliasType;
import gx.text.engine.TextEngine;
import gx.text.engine.TextParagraph;
import gx.text.engine.TextSpanTree;
import gx.text.engine.GlyphRun;
import gx.text.engine.TextSpan;
import gx.text.engine.TextSegment;

@:access(gx.text.RichTextFormat)
@:access(gx.text.Font)
final class TextLayout {
	private static inline var HORIZONTAL_GUTTER:Float = 2.0;
	private static inline var VERTICAL_GUTTER:Float = 2.0;
	private static inline var HIT_TEST_EPSILON:Float = 0.005;
	private static inline var BULLET_LEFT_INSET:Float = 36.0;
	private static inline var DEFAULT_TAB_INTERVAL_EM:Float = 2.2;

	// List of LineBox objects representing each line of laid-out text
	public var lineBoxes:Array<LineBox>;

	// The width available for laying out the text
	private var availableWidth:Float;
	private var availableHeight:Float;
	private var viewportOffsetX:Float;
	private var viewportOffsetY:Float;
	private var viewportScrollH:Int;
	private var viewportScrollV:Int;
	private var viewportAutoScrollToCaret:Bool;

	/**
	 * A line's width as drawn, when that differs from its laid-out width: a password field draws
	 * one mask character per character. Horizontal scrolling stops at the widest drawn line.
	 */
	public var drawnLineWidth:Null<LineBox->Float> = null;

	// Reference to the span tree from TextEngine
	private var spanTree:TextSpanTree;
	private var textEngine:TextEngine;

	// The vertical gap between lines
	private var lineSpacing:Float;

	// Flag to indicate if word wrapping is enabled
	public var wordWrap:Bool;

	// Flag to indicate if multiline is enabled
	public var multiline:Bool;
	public var antiAliasType:AntiAliasType;
	public var usesCompiledFontMetrics:Bool;
	public var excludeTrailingEmptyHtmlParagraphFromTextHeight:Bool;

	public var textWidth(default, null):Float;
	public var textHeight(default, null):Float;
	public var lastLayoutStartLineIndex(default, null):Int;

	private var activeMetricsModel:LayoutMetricsModel;
	private var currentLineWidth:Float = 0.0;
	private var currentLineRawWidth:Float = 0.0;
	private var currentLineVisibleWidth:Float = 0.0;
	private var currentLineRuns:Array<LayoutRun> = [];
	private var currentLineTextParts:Array<String> = [];
	private var currentLineLength:Int = 0;
	private var currentLineHasExplicitBreak:Bool = false;
	private var currentLineBreakFormat:RichTextFormat = null;
	private var currentLineStartIndex:Int = 0;
	private var currentLineGlyphStartIndex:Int = 0;
	private var currentLineGlyphCount:Int = 0;
	private var currentLineSoftWrapped:Bool = false;
	private var currentParagraphFormat:RichTextFormat = null;
	private var currentParagraphFirstLine:Bool = true;
	private var _lastProcessedRunWasNewline:Bool = false;

	/**
	 * Constructor for creating a TextLayout instance.
	 *
	 * @param spanTree The span tree from TextEngine containing the text to be laid out.
	 * @param availableWidth The available width for laying out gx.text.
	 * @param lineSpacing The vertical spacing between lines (default to 1.2 for example).
	 * @param wordWrap Indicates whether word wrapping should be used.
	 * @param multiline Indicates whether the text is allowed to span multiple lines.
	 */
	public function new(textEngine:TextEngine, availableWidth:Float, availableHeight:Float, lineSpacing:Float = 1.0, wordWrap:Bool = true, multiline:Bool = true,
			antiAliasType:AntiAliasType = null, usesCompiledFontMetrics:Bool = false) {
		this.textEngine = textEngine;
		this.spanTree = textEngine.spanTree;
		this.availableWidth = availableWidth;
		this.availableHeight = availableHeight;
		this.lineSpacing = lineSpacing;
		this.wordWrap = wordWrap;
		this.multiline = multiline;
		this.antiAliasType = antiAliasType == null ? AntiAliasType.NORMAL : antiAliasType;
		this.usesCompiledFontMetrics = usesCompiledFontMetrics;
		this.excludeTrailingEmptyHtmlParagraphFromTextHeight = false;
		this.viewportOffsetX = 0.0;
		this.viewportOffsetY = 0.0;
		this.viewportScrollH = 0;
		this.viewportScrollV = 1;
		this.viewportAutoScrollToCaret = true;
		this.lineBoxes = [];
		this.textWidth = 0.0;
		this.textHeight = 0.0;
		this.lastLayoutStartLineIndex = 0;
		this.activeMetricsModel = LayoutMetricsModel.RAW;
	}

	/**
	 * Layouts the text into lines based on available width and alignment.
	 */
	public function layout(dirtyStartIndex:Int = 0, reuseOldStartIndex:Int = -1, reuseNewStartIndex:Int = -1, changeStartIndex:Int = -1):Void {
		_resetViewportOffset();
		activeMetricsModel = _resolveMetricsModel();
		var relayoutLineIndex:Int = _resolveRelayoutLineIndex(dirtyStartIndex);
		var previousLines:Array<LineBox> = (reuseOldStartIndex >= 0 && reuseNewStartIndex >= 0 && relayoutLineIndex < lineBoxes.length)
			? lineBoxes.slice(relayoutLineIndex)
			: null;
		var paragraphs:Array<TextParagraph> = textEngine.getParagraphs();
		var relayoutStartIndex:Int = relayoutLineIndex > 0 ? lineBoxes[relayoutLineIndex].startIndex : 0;
		var effectiveChangeStartIndex:Int = changeStartIndex >= 0 ? changeStartIndex : dirtyStartIndex;
		lastLayoutStartLineIndex = relayoutLineIndex;
		_beginLayout(relayoutLineIndex, relayoutStartIndex);

		var shouldStop:Bool = false;
		var suffixReused:Bool = false;
		var documentIndex:Int = 0;

		for (i in 0...paragraphs.length) {
			var paragraph:TextParagraph = paragraphs[i];
			var paragraphStartIndex:Int = paragraph.startIndex;
			var paragraphEndIndex:Int = paragraphStartIndex + paragraph.length;
			if (paragraphEndIndex <= relayoutStartIndex) {
				documentIndex = paragraphEndIndex;
				continue;
			}
			// Explicit paragraph breaks commit outside _processRun. Check their stable
			// boundary before adding the next run, or the reusable suffix is missed.
			if (_tryReuseUnchangedSuffix(previousLines, reuseOldStartIndex, reuseNewStartIndex)) {
				suffixReused = true;
				break;
			}

			var paragraphLocalStartIndex:Int = relayoutStartIndex > paragraphStartIndex ? relayoutStartIndex - paragraphStartIndex : 0;
			var paragraphIndex:Int = paragraphStartIndex;
			currentParagraphFormat = paragraph.format != null ? paragraph.format : _getDefaultFormat();
			currentParagraphFirstLine = paragraphLocalStartIndex <= 0;

			for (j in 0...paragraph.runs.length) {
				var run:GlyphRun = paragraph.runs[j];
				var runStartIndex:Int = paragraphIndex;
				var runEndIndex:Int = runStartIndex + run.length;
				paragraphIndex = runEndIndex;
				documentIndex = runEndIndex;

				if (runEndIndex <= relayoutStartIndex) {
					continue;
				}

				var runToProcess:LayoutRun = LayoutRun.fromGlyphRun(run);
				if (paragraphLocalStartIndex > 0 && runStartIndex < relayoutStartIndex) {
					var localStartIndex:Int = relayoutStartIndex - runStartIndex;
					if (localStartIndex >= run.length) {
						continue;
					}
					runToProcess = runToProcess.slice(localStartIndex, run.length);
				}

				if (_processRun(runToProcess)) {
					shouldStop = true;
					break;
				}

				if (_tryReuseUnchangedSuffix(previousLines, reuseOldStartIndex, reuseNewStartIndex)) {
					shouldStop = true;
					suffixReused = true;
					break;
				}

				if (_tryReuseStabilizedWrapSuffix(previousLines, reuseOldStartIndex, reuseNewStartIndex, effectiveChangeStartIndex)) {
					shouldStop = true;
					suffixReused = true;
					break;
				}
			}

			if (shouldStop) {
				break;
			}

			documentIndex = paragraphEndIndex;
			if (paragraph.hasExplicitBreak && relayoutStartIndex <= paragraphEndIndex) {
				_lastProcessedRunWasNewline = true;
				if (_attachExplicitBreakToPreviousLine(paragraph)) {
					continue;
				}
				currentLineLength += 1;
				currentLineHasExplicitBreak = true;
				currentLineBreakFormat = textEngine.getFormatAtCharIndex(paragraphEndIndex - 1);
				_commitCurrentLine();
			}
		}

		if (!suffixReused && (currentLineRuns.length > 0 || currentLineLength > 0 || lineBoxes.length == 0 || _lastProcessedRunWasNewline)) {
			_commitCurrentLine();
		}

		assignPositions(relayoutLineIndex);
	}

	private inline function _beginLayout(relayoutLineIndex:Int, relayoutStartIndex:Int):Void {
		currentLineWidth = 0.0;
		currentLineRawWidth = 0.0;
		currentLineVisibleWidth = 0.0;
		currentLineRuns = [];
		currentLineTextParts = [];
		currentLineLength = 0;
		currentLineHasExplicitBreak = false;
		currentLineBreakFormat = null;
		currentLineStartIndex = relayoutStartIndex;
		currentLineGlyphCount = 0;
		currentLineSoftWrapped = false;
		// When relayout starts immediately after an explicit newline, we still need
		// to preserve the trailing empty visual line if the following paragraph is empty.
		_lastProcessedRunWasNewline = _isImmediatelyAfterExplicitBreak(relayoutStartIndex);

		if (relayoutLineIndex <= 0 || lineBoxes.length == 0) {
			currentLineGlyphStartIndex = 0;
			textWidth = 0.0;
			textHeight = 0.0;
			lineBoxes = [];
			return;
		}

		currentLineGlyphStartIndex = lineBoxes[relayoutLineIndex].glyphStartIndex;
		_truncateLineBoxes(relayoutLineIndex);
		currentParagraphFormat = null;
		currentParagraphFirstLine = true;
	}

	private function _resolveRelayoutLineIndex(dirtyStartIndex:Int):Int {
		if (dirtyStartIndex <= 0 || lineBoxes.length == 0) {
			return 0;
		}

		var currentTextLength:Int = _getCurrentLayoutTextLength();
		if (currentTextLength <= 0) {
			return 0;
		}

		var lineIndex:Int = getLineIndexOfChar(dirtyStartIndex, currentTextLength);
		if (lineIndex <= 0) {
			return lineIndex < 0 ? 0 : lineIndex;
		}

		var line:LineBox = lineBoxes[lineIndex];
		if (dirtyStartIndex != line.startIndex) {
			return lineIndex;
		}

		if (_isImmediatelyAfterExplicitBreak(dirtyStartIndex)) {
			return lineIndex;
		}

		var previousLine:LineBox = lineBoxes[lineIndex - 1];
		var previousLineEndsWithExplicitBreak:Bool = previousLine.hasExplicitBreak;
		if (!previousLineEndsWithExplicitBreak && previousLine.startIndex + previousLine.length == dirtyStartIndex) {
			return lineIndex - 1;
		}

		return lineIndex;
	}

	private inline function _getCurrentLayoutTextLength():Int {
		if (lineBoxes.length == 0) {
			return 0;
		}

		var lastLine:LineBox = lineBoxes[lineBoxes.length - 1];
		return lastLine.startIndex + lastLine.length;
	}

	private inline function _truncateLineBoxes(keepCount:Int):Void {
		while (lineBoxes.length > keepCount) {
			lineBoxes.pop();
		}
	}

	private inline function _reusePreviousLineSuffix(previousLines:Array<LineBox>, startLineIndex:Int, indexDelta:Int):Bool {
		if (startLineIndex < 0 || startLineIndex >= previousLines.length) {
			return false;
		}

		var firstSuffixLine:LineBox = previousLines[startLineIndex];
		var glyphDelta:Int = currentLineGlyphStartIndex - firstSuffixLine.glyphStartIndex;

		for (i in startLineIndex...previousLines.length) {
			var reusedLine:LineBox = previousLines[i];
			reusedLine.startIndex += indexDelta;
			reusedLine.glyphStartIndex += glyphDelta;
			lineBoxes.push(reusedLine);
		}

		return true;
	}

	private function _tryReuseUnchangedSuffix(previousLines:Array<LineBox>, reuseOldStartIndex:Int, reuseNewStartIndex:Int):Bool {
		if (previousLines == null || reuseOldStartIndex < 0 || reuseNewStartIndex < 0 || currentLineRuns.length > 0 || currentLineStartIndex != reuseNewStartIndex) {
			return false;
		}

		var suffixLineIndex:Int = _findLineIndexAtOrAfter(previousLines, reuseOldStartIndex, 0);
		if (suffixLineIndex < 0 || suffixLineIndex >= previousLines.length) {
			return false;
		}

		var indexDelta:Int = reuseNewStartIndex - reuseOldStartIndex;
		return _reusePreviousLineSuffix(previousLines, suffixLineIndex, indexDelta);
	}

	private function _findLineIndexAtOrAfter(lines:Array<LineBox>, startIndex:Int, searchStartLineIndex:Int):Int {
		var beginIndex:Int = searchStartLineIndex;
		if (beginIndex < 0) {
			beginIndex = 0;
		}

		for (i in beginIndex...lines.length) {
			if (lines[i].startIndex >= startIndex) {
				return i;
			}
		}

		return -1;
	}

	private function _findLineIndexByStartIndex(lines:Array<LineBox>, startIndex:Int, searchStartLineIndex:Int):Int {
		var beginIndex:Int = searchStartLineIndex;
		if (beginIndex < 0) {
			beginIndex = 0;
		}

		for (i in beginIndex...lines.length) {
			var lineStartIndex:Int = lines[i].startIndex;
			if (lineStartIndex == startIndex) {
				return i;
			}
			if (lineStartIndex > startIndex) {
				return -1;
			}
		}

		return -1;
	}

	private inline function _linesMatchForWrapReuse(currentLine:LineBox, previousLine:LineBox, indexDelta:Int):Bool {
		if (currentLine == null || previousLine == null) {
			return false;
		}

		if (currentLine.text != previousLine.text || currentLine.length != previousLine.length || currentLine.visibleLength != previousLine.visibleLength
			|| currentLine.hasExplicitBreak != previousLine.hasExplicitBreak || currentLine.glyphCount != previousLine.glyphCount) {
			return false;
		}

		if (Math.abs(currentLine.width - previousLine.width) > 0.01 || Math.abs(currentLine.height - previousLine.height) > 0.01) {
			return false;
		}

		return currentLineStartIndex == previousLine.startIndex + previousLine.length + indexDelta;
	}

	private function _tryReuseStabilizedWrapSuffix(previousLines:Array<LineBox>, reuseOldStartIndex:Int, reuseNewStartIndex:Int, changeStartIndex:Int):Bool {
		if (previousLines == null || reuseOldStartIndex < 0 || reuseNewStartIndex < 0 || lineBoxes.length == 0 || currentLineRuns.length > 0 || currentLineLength > 0) {
			return false;
		}

		var committedLine:LineBox = lineBoxes[lineBoxes.length - 1];
		// Do not reuse a wrapped suffix until we have rebuilt through the line that
		// actually contains the edit. The relayout start can be earlier than the true
		// edit position, and reusing too early leaves stale wrapped slices later on.
		if (committedLine.startIndex + committedLine.length <= changeStartIndex) {
			return false;
		}

		var indexDelta:Int = reuseNewStartIndex - reuseOldStartIndex;
		var previousLineIndex:Int = _findLineIndexByStartIndex(previousLines, committedLine.startIndex - indexDelta, 0);
		if (previousLineIndex < 0) {
			return false;
		}

		var previousLine:LineBox = previousLines[previousLineIndex];
		if (!_linesMatchForWrapReuse(committedLine, previousLine, indexDelta)) {
			return false;
		}

		return _reusePreviousLineSuffix(previousLines, previousLineIndex + 1, indexDelta);
	}

	private inline function _getDefaultFormat():RichTextFormat {
		if (spanTree.length > 0 && spanTree.last != null) {
			return spanTree.last.format;
		}

		return RichTextFormat.defaultTextFormat;
	}

	private inline function _getCurrentParagraphFormat():RichTextFormat {
		return currentParagraphFormat == null ? _getDefaultFormat() : currentParagraphFormat;
	}

	private inline function _getParagraphBaseLeftInset(format:RichTextFormat):Float {
		var leftMargin:Float = format != null && format.leftMargin != null ? format.leftMargin : 0.0;
		var blockIndent:Float = format != null && format.blockIndent != null ? format.blockIndent : 0.0;
		var bulletInset:Float = format != null && format.bullet == true ? BULLET_LEFT_INSET : 0.0;
		return leftMargin + blockIndent + bulletInset;
	}

	private inline function _getLineLeftInset(?format:RichTextFormat, ?firstLine:Bool):Float {
		var resolvedFormat:RichTextFormat = format == null ? _getCurrentParagraphFormat() : format;
		var resolvedFirstLine:Bool = firstLine == null ? currentParagraphFirstLine : firstLine;
		var indent:Float = resolvedFirstLine && resolvedFormat != null && resolvedFormat.indent != null ? resolvedFormat.indent : 0.0;
		return _getParagraphBaseLeftInset(resolvedFormat) + indent;
	}

	private inline function _getLineRightInset(?format:RichTextFormat):Float {
		var resolvedFormat:RichTextFormat = format == null ? _getCurrentParagraphFormat() : format;
		return resolvedFormat != null && resolvedFormat.rightMargin != null ? resolvedFormat.rightMargin : 0.0;
	}

	private inline function _getLineContentWidth(leftInset:Float, rightInset:Float):Float {
		var contentWidth:Float = _getContentWidth() - leftInset - rightInset;
		return contentWidth > 0.0 ? contentWidth : 0.0;
	}

	private inline function _getCurrentLineContentWidth():Float {
		return _getLineContentWidth(_getLineLeftInset(), _getLineRightInset());
	}

	private inline function _createPlaceholderRun(?format:RichTextFormat):LayoutRun {
		return LayoutRun.fromGlyphRun(new GlyphRun("", format == null ? _getDefaultFormat() : format, [], [], null, false, false, null));
	}

	private function _attachExplicitBreakToPreviousLine(paragraph:TextParagraph):Bool {
		if (paragraph == null || !paragraph.hasExplicitBreak || paragraph.visibleLength <= 0) {
			return false;
		}

		if (currentLineRuns.length > 0 || currentLineLength > 0 || lineBoxes.length == 0) {
			return false;
		}

		var previousLine:LineBox = lineBoxes[lineBoxes.length - 1];
		var paragraphVisibleEndIndex:Int = paragraph.startIndex + paragraph.visibleLength;
		var previousVisibleEndIndex:Int = previousLine.startIndex + previousLine.visibleLength;
		if (previousVisibleEndIndex != paragraphVisibleEndIndex) {
			return false;
		}

		previousLine.length = previousLine.visibleLength + 1;
		previousLine.hasExplicitBreak = true;
		currentLineStartIndex = paragraph.startIndex + paragraph.length;
		return true;
	}

	private inline function _appendRunToCurrentLine(run:LayoutRun):Void {
		run.applyMetricsModel(activeMetricsModel);
		currentLineRuns.push(run);
		currentLineRawWidth += run.rawWidth;
		currentLineWidth += run.layoutWidth;
		currentLineTextParts.push(run.chars);
		currentLineLength += run.length;
		currentLineGlyphCount += run.glyphLength;
	}

	private function _commitCurrentLine():Void {
		var runs:Array<LayoutRun> = currentLineRuns;
		var format:RichTextFormat = _getCurrentParagraphFormat();
		var currentLineText:String = currentLineTextParts.length == 0 ? "" : (currentLineTextParts.length == 1 ? currentLineTextParts[0] : currentLineTextParts.join(""));
		if (runs.length == 0) {
			runs = [_createPlaceholderRun(format)];
		}

		var lineLeftInset:Float = _getLineLeftInset(format, currentParagraphFirstLine);
		var lineRightInset:Float = _getLineRightInset(format);
		var lineContentWidth:Float = _getLineContentWidth(lineLeftInset, lineRightInset);
		var tabAdjustedLineWidth:Float = _applyTabStopsToLineRuns(runs, format, lineLeftInset);
		var trailingWhitespaceWidth:Float = _getTrailingBreakWhitespaceWidth(runs);
		var reportedLineWidth:Float = tabAdjustedLineWidth;
		var fullLineWidth:Float = tabAdjustedLineWidth;
		if (_shouldJustifyLine(format, currentLineSoftWrapped, currentLineText, runs)) {
			reportedLineWidth -= trailingWhitespaceWidth;
			if (reportedLineWidth < 0.0) {
				reportedLineWidth = 0.0;
			}
			fullLineWidth = _applyJustificationToLineRuns(runs, currentLineText, reportedLineWidth, lineContentWidth);
		}

		var visibleLength:Int = currentLineHasExplicitBreak ? currentLineLength - 1 : currentLineLength;
		if (visibleLength < 0) {
			visibleLength = 0;
		}

		var metrics = _measureLineMetrics(runs, currentLineBreakFormat);
		currentLineVisibleWidth = _computeLineVisibleWidth(runs, reportedLineWidth, currentLineSoftWrapped);
		var lineShowsBullet:Bool = currentParagraphFirstLine && format != null && format.bullet == true;
		lineBoxes.push(new LineBox(runs, currentLineVisibleWidth, fullLineWidth, currentLineStartIndex, currentLineLength, visibleLength, currentLineText, metrics.height, metrics.ascent,
			metrics.descent, metrics.leading, currentLineGlyphStartIndex, currentLineGlyphCount, currentLineHasExplicitBreak, lineLeftInset, lineRightInset, lineShowsBullet));

		currentLineStartIndex += currentLineLength;
		currentLineGlyphStartIndex += currentLineGlyphCount;
		currentLineRuns = [];
		currentLineWidth = 0.0;
		currentLineRawWidth = 0.0;
		currentLineVisibleWidth = 0.0;
		currentLineTextParts = [];
		currentLineLength = 0;
		currentLineHasExplicitBreak = false;
		currentLineBreakFormat = null;
		currentLineGlyphCount = 0;
		currentLineSoftWrapped = false;
		currentParagraphFirstLine = false;
	}

	private function _processRun(run:LayoutRun):Bool {
		if (run.isNewline) {
			_lastProcessedRunWasNewline = true;
			currentLineLength += run.length;
			currentLineHasExplicitBreak = true;
			currentLineBreakFormat = run.format;
			_commitCurrentLine();
			return false;
		}

		_lastProcessedRunWasNewline = false;

		run.applyMetricsModel(activeMetricsModel);
		var runWidth:Float = run.layoutWidth;
		var contentWidth:Float = _getCurrentLineContentWidth();
		if (multiline && wordWrap && currentLineLength > 0 && currentLineWidth + runWidth > contentWidth) {
			if (_isBreakWhitespaceRun(run)) {
				_appendRunToCurrentLine(run);
				currentLineSoftWrapped = true;
				_commitCurrentLine();
				return false;
			}

			var remainingWidth:Float = contentWidth - currentLineWidth;
			if (remainingWidth > 0) {
				var splitEndIndex:Int = _findSplitEndIndex(run, 0, remainingWidth, false);
				if (splitEndIndex > 0 && splitEndIndex < run.length) {
					_appendRunToCurrentLine(run.slice(0, splitEndIndex));
					currentLineSoftWrapped = true;
					_commitCurrentLine();
					return _processRun(run.slice(splitEndIndex, run.length));
				}
			}

			currentLineSoftWrapped = true;
			_commitCurrentLine();
		}

		if (multiline && wordWrap && contentWidth > 0 && runWidth > contentWidth) {
			var splitEndIndex:Int = _findSplitEndIndex(run, 0, contentWidth, true);
			if (splitEndIndex <= 0) {
				splitEndIndex = 1;
			}
			if (splitEndIndex >= run.length) {
				_appendRunToCurrentLine(run);
				return false;
			}

			_appendRunToCurrentLine(run.slice(0, splitEndIndex));
			currentLineSoftWrapped = true;
			_commitCurrentLine();
			return _processRun(run.slice(splitEndIndex, run.length));
		}

		_appendRunToCurrentLine(run);
		return false;
	}

	private static inline function _isBreakWhitespaceRun(run:LayoutRun):Bool {
		return _isBreakWhitespaceChars(run.chars);
	}

	private static inline function _isBreakWhitespaceGlyphRun(run:GlyphRun):Bool {
		return _isBreakWhitespaceChars(run.chars);
	}

	private static function _isBreakWhitespaceChars(value:String):Bool {
		if (value == null || value.length == 0) {
			return false;
		}

		for (i in 0...value.length) {
			var charCode:Int = value.charCodeAt(i);
			if (charCode != 32 && charCode != 9) {
				return false;
			}
		}

		return true;
	}

	private static inline function _isJustifiableWhitespaceChar(charCode:Int):Bool {
		return charCode == 32 || charCode == 9;
	}

	private static inline function _runHasTabs(run:LayoutRun):Bool {
		return run != null && run.chars != null && run.chars.indexOf("\t") != -1;
	}

	private static function _lineHasTabs(line:LineBox):Bool {
		if (line == null) {
			return false;
		}

		for (run in line.runs) {
			if (_runHasTabs(run)) {
				return true;
			}
		}

		return false;
	}

	private inline function _getTabStopInterval(tabStops:Array<Int>):Float {
		if (tabStops == null || tabStops.length == 0) {
			return 0.0;
		}

		if (tabStops.length == 1) {
			return tabStops[0] > 0 ? tabStops[0] : 48.0;
		}

		var interval:Float = tabStops[tabStops.length - 1] - tabStops[tabStops.length - 2];
		return interval > 0.0 ? interval : 48.0;
	}

	private function _getDefaultTabStopInterval(format:RichTextFormat):Float {
		var interval:Float = (format != null ? format.__resolvedSize : RichTextFormat.defaultTextFormat.__resolvedSize) * DEFAULT_TAB_INTERVAL_EM;
		return interval > 0.0 ? interval : 48.0;
	}

	private function _resolveNextTabStopLocalX(tabStops:Array<Int>, format:RichTextFormat, lineLeftInset:Float, paragraphBaseLeftInset:Float, currentLineX:Float):Float {
		var lineOriginAbsoluteX:Float = HORIZONTAL_GUTTER + lineLeftInset;
		var currentAbsoluteX:Float = lineOriginAbsoluteX + currentLineX;
		if (tabStops != null) {
			for (stop in tabStops) {
				var stopAbsoluteX:Float = HORIZONTAL_GUTTER + paragraphBaseLeftInset + stop;
				if (stopAbsoluteX > currentAbsoluteX + 0.0001) {
					return stopAbsoluteX - lineOriginAbsoluteX;
				}
			}
		}

		var interval:Float = (tabStops != null && tabStops.length > 0) ? _getTabStopInterval(tabStops) : _getDefaultTabStopInterval(format);
		var lastStopAbsoluteX:Float = (tabStops != null && tabStops.length > 0)
			? (HORIZONTAL_GUTTER + paragraphBaseLeftInset + tabStops[tabStops.length - 1])
			: interval;
		while (lastStopAbsoluteX <= currentAbsoluteX + 0.0001) {
			lastStopAbsoluteX += interval;
		}
		return lastStopAbsoluteX - lineOriginAbsoluteX;
	}

	private function _applyTabStopsToLineRuns(runs:Array<LayoutRun>, format:RichTextFormat, lineLeftInset:Float):Float {
		if (runs == null || runs.length == 0) {
			return 0.0;
		}

		var currentLineX:Float = 0.0;
		var tabStops:Array<Int> = format != null ? format.tabStops : null;
		var paragraphBaseLeftInset:Float = _getParagraphBaseLeftInset(format);
		for (run in runs) {
			if (!_runHasTabs(run)) {
				currentLineX += run.layoutWidth;
				continue;
			}

			var runBaseX:Float = currentLineX;
			var boundaryOffsets:Array<Float> = [0.0];
			for (charIndex in 0...run.length) {
				var nextBoundaryX:Float = currentLineX + run.getLayoutCharWidthAt(charIndex);
				if (run.chars.charCodeAt(charIndex) == 9) {
					nextBoundaryX = _resolveNextTabStopLocalX(tabStops, format, lineLeftInset, paragraphBaseLeftInset, currentLineX);
				}

				var originalBoundaryX:Float = run.getLayoutXAtCharOffset(charIndex + 1);
				boundaryOffsets.push((nextBoundaryX - runBaseX) - originalBoundaryX);
				currentLineX = nextBoundaryX;
			}
			run.setJustificationOffsets(boundaryOffsets);
		}

		return currentLineX;
	}

	private function _shouldJustifyLine(format:RichTextFormat, softWrapped:Bool, text:String, runs:Array<LayoutRun>):Bool {
		if (!softWrapped || format == null || format.__resolvedAlign != JUSTIFY || text == null || text.length == 0 || runs == null || runs.length == 0) {
			return false;
		}

		for (run in runs) {
			run.clearJustification();
		}

		return true;
	}

	private function _findLastJustifiableContentIndex(text:String):Int {
		if (text == null || text.length == 0) {
			return -1;
		}

		for (i in 0...text.length) {
			var reverseIndex:Int = text.length - 1 - i;
			if (!_isJustifiableWhitespaceChar(text.charCodeAt(reverseIndex))) {
				return reverseIndex;
			}
		}

		return -1;
	}

	private function _applyJustificationToLineRuns(runs:Array<LayoutRun>, text:String, reportedLineWidth:Float, contentWidth:Float):Float {
		if (contentWidth <= reportedLineWidth || runs == null || runs.length == 0 || text == null || text.length == 0) {
			return reportedLineWidth;
		}

		var lastContentIndex:Int = _findLastJustifiableContentIndex(text);
		if (lastContentIndex <= 0) {
			return reportedLineWidth;
		}

		var expandableCount:Int = 0;
		for (charIndex in 0...lastContentIndex) {
			if (_isJustifiableWhitespaceChar(text.charCodeAt(charIndex))) {
				expandableCount++;
			}
		}

		if (expandableCount <= 0) {
			return reportedLineWidth;
		}

		var extraWidth:Float = contentWidth - reportedLineWidth;
		if (extraWidth <= 0.0) {
			return reportedLineWidth;
		}

		var extraPerWhitespace:Float = extraWidth / expandableCount;
		var accumulatedOffset:Float = 0.0;
		var globalCharIndex:Int = 0;
		for (run in runs) {
			var runStartOffset:Float = accumulatedOffset;
			var boundaryOffsets:Array<Float> = [0.0];
			for (localCharIndex in 0...run.length) {
				if (globalCharIndex < lastContentIndex && _isJustifiableWhitespaceChar(text.charCodeAt(globalCharIndex))) {
					accumulatedOffset += extraPerWhitespace;
				}
				boundaryOffsets.push(accumulatedOffset - runStartOffset);
				globalCharIndex++;
			}
			run.setJustificationOffsets(boundaryOffsets);
		}

		return contentWidth;
	}

	private inline function _splitRuns(run:LayoutRun):Array<LayoutRun> {
		var runSplits:Array<LayoutRun> = [];
		var contentWidth:Float = _getContentWidth();

		// Early exit for edge cases
		if (run.length == 0 || contentWidth <= 0) {
			return runSplits;
		}

		run.applyMetricsModel(activeMetricsModel);
		var lineStartIndex:Int = 0;
		while (lineStartIndex < run.length) {
			var splitEndIndex:Int = _findSplitEndIndex(run, lineStartIndex, contentWidth, true);
			if (splitEndIndex == -1) {
				break;
			}

			if (splitEndIndex >= run.length) {
				runSplits.push(run.slice(lineStartIndex, run.length));
				break;
			}

			if (splitEndIndex <= lineStartIndex) {
				splitEndIndex = lineStartIndex + 1;
			}

			runSplits.push(run.slice(lineStartIndex, splitEndIndex));
			lineStartIndex = splitEndIndex;
		}

		return runSplits;
	}

	private inline function _resolveMetricsModel():LayoutMetricsModel {
		if (!usesCompiledFontMetrics) {
			return LayoutMetricsModel.RAW;
		}

		if (antiAliasType == null || antiAliasType == AntiAliasType.NORMAL) {
			return LayoutMetricsModel.COMPILED_ASSET_NORMAL;
		}

		return LayoutMetricsModel.RAW;
	}

	public inline function usesCompiledLayoutMetrics():Bool {
		var metricsModel:LayoutMetricsModel = activeMetricsModel != null ? activeMetricsModel : _resolveMetricsModel();
		return metricsModel != LayoutMetricsModel.RAW;
	}

	private function _computeLineVisibleWidth(runs:Array<LayoutRun>, fullWidth:Float, softWrapped:Bool):Float {
		if (!softWrapped || runs == null || runs.length == 0) {
			return fullWidth;
		}

		var align:TextAlign = runs[0].format != null ? runs[0].format.__resolvedAlign : LEFT;
		if (align != CENTER) {
			return fullWidth;
		}

		var trailingWhitespaceWidth:Float = _getTrailingBreakWhitespaceWidth(runs);

		var visibleWidth:Float = fullWidth - trailingWhitespaceWidth;
		return visibleWidth > 0 ? visibleWidth : 0.0;
	}

	private function _getTrailingBreakWhitespaceWidth(runs:Array<LayoutRun>):Float {
		if (runs == null || runs.length == 0) {
			return 0.0;
		}

		var trailingWhitespaceWidth:Float = 0.0;
		var runIndex:Int = runs.length - 1;
		while (runIndex >= 0) {
			var run:LayoutRun = runs[runIndex];
			if (run == null || run.length <= 0) {
				runIndex--;
				continue;
			}

			var localIndex:Int = run.length - 1;
			while (localIndex >= 0) {
				var charCode:Int = run.chars.charCodeAt(localIndex);
				if (charCode != 32 && charCode != 9) {
					return trailingWhitespaceWidth;
				}

				trailingWhitespaceWidth += run.getLayoutCharWidthAt(localIndex);
				localIndex--;
			}

			runIndex--;
		}

		return trailingWhitespaceWidth;
	}

	private inline function _findSplitEndIndex(run:LayoutRun, startIndex:Int, maxWidth:Float, forceCharacterSplit:Bool):Int {
		if (run.length == 0 || maxWidth <= 0 || startIndex < 0 || startIndex >= run.length) {
			return -1;
		}

		var currentWidth:Float = 0.0;
		var lastBreakIndex:Int = -1;
		var charIndex:Int = startIndex;

		while (charIndex < run.length) {
			currentWidth += run.getLayoutCharWidthAt(charIndex);
			var charCode:Int = run.chars.charCodeAt(charIndex);
			if (charCode == 32 || charCode == 9) {
				lastBreakIndex = charIndex + 1;
			}

			if (currentWidth > maxWidth) {
				break;
			}

			charIndex++;
		}

		if (charIndex >= run.length) {
			return run.length;
		}

		if (lastBreakIndex > startIndex) {
			return lastBreakIndex;
		}

		// When the current character is the one that overflowed maxWidth, the split
		// point belongs before it. Callers already guard against zero-length slices.
		return forceCharacterSplit ? charIndex : -1;
	}

	public function setLineWidth(value:Float):Void {
		availableWidth = value;
		// layout();
	}

	public function setFieldHeight(value:Float):Void {
		availableHeight = value;
	}

	public function refreshLinePositions():Void {
		_resetViewportOffset();
		assignPositions(0);
	}

	public inline function getReportedLineX(line:LineBox):Float {
		return line == null ? 0.0 : line.x + viewportOffsetX;
	}

	public inline function enableAutoScrollToCaret():Void {
		viewportAutoScrollToCaret = true;
	}

	public inline function disableAutoScrollToCaret():Void {
		viewportAutoScrollToCaret = false;
	}

	public function getScrollV():Int {
		viewportScrollV = _clampScrollV(viewportScrollV);
		return viewportScrollV;
	}

	public function getScrollH():Int {
		viewportScrollH = _clampScrollH(viewportScrollH);
		return viewportScrollH;
	}

	public function setScrollH(value:Int):Int {
		viewportAutoScrollToCaret = false;
		viewportScrollH = _clampScrollH(value);
		return viewportScrollH;
	}

	public function setScrollV(value:Int):Int {
		viewportAutoScrollToCaret = false;
		viewportScrollV = _clampScrollV(value);
		return viewportScrollV;
	}

	public function getBottomScrollV():Int {
		if (lineBoxes.length <= 1) {
			return 1;
		}

		var firstVisibleLineIndex:Int = getScrollV() - 1;
		return _resolveBottomVisibleLineIndex(firstVisibleLineIndex) + 1;
	}

	public function getMaxScrollV():Int {
		if (lineBoxes.length <= 1) {
			return 1;
		}

		return _resolveBottomAlignedFirstLineIndex() + 1;
	}

	public function getMaxScrollH():Int {
		return _clampScrollH(0x7FFFFFFF);
	}

	public function syncViewport(allowCaretAutoScroll:Bool, caretIndex:Int, wrapCaretAffinity:Int = 0, caretXOverride:Null<Float> = null):Bool {
		var targetOffsetX:Float = 0.0;
		var targetOffsetY:Float = 0.0;
		if (lineBoxes.length > 0) {
			var firstVisibleLineIndex:Int = 0;
			if (allowCaretAutoScroll && viewportAutoScrollToCaret) {
				firstVisibleLineIndex = _resolveViewportFirstLineIndex(caretIndex, wrapCaretAffinity);
				viewportScrollV = firstVisibleLineIndex + 1;
			} else {
				viewportScrollV = _clampScrollV(viewportScrollV);
				firstVisibleLineIndex = viewportScrollV - 1;
			}

			if (firstVisibleLineIndex > 0 && firstVisibleLineIndex < lineBoxes.length) {
				targetOffsetY = lineBoxes[firstVisibleLineIndex].y + viewportOffsetY - VERTICAL_GUTTER;
			}

			if (allowCaretAutoScroll && viewportAutoScrollToCaret) {
				viewportScrollH = _resolveViewportScrollH(caretIndex, wrapCaretAffinity, caretXOverride);
			} else {
				viewportScrollH = _clampScrollH(viewportScrollH);
			}
			targetOffsetX = viewportScrollH;
		} else {
			viewportScrollH = 0;
			viewportScrollV = 1;
		}

		return _applyViewportOffset(targetOffsetX, targetOffsetY);
	}

	/**
	 * Assigns the x and y positions for each line based on alignment and spacing.
	 */
	private function assignPositions(startLineIndex:Int = 0):Void {
		var contentYPosition:Float = 0.0;
		textWidth = 0.0;
		if (startLineIndex > 0 && lineBoxes.length > 0) {
			for (i in 0...startLineIndex) {
				var existingLine:LineBox = lineBoxes[i];
				if (existingLine.width > textWidth) {
					textWidth = existingLine.width;
				}
			}

			var previousLine:LineBox = lineBoxes[startLineIndex - 1];
			contentYPosition = (previousLine.y - VERTICAL_GUTTER) + (previousLine.height * lineSpacing);
		}

		for (i in startLineIndex...lineBoxes.length) {
			var line:LineBox = lineBoxes[i];
			var lineContentWidth:Float = _getLineContentWidth(line.leftInset, line.rightInset);
			var startX:Float = HORIZONTAL_GUTTER + line.leftInset + getAlignedStartX(line.width, lineContentWidth, line.align);
			var lineY:Float = VERTICAL_GUTTER + contentYPosition;
			line.setPosition(startX, lineY, lineY + line.ascent);
			if (line.width > textWidth) {
				textWidth = line.width;
			}

			contentYPosition += line.height * lineSpacing;
		}

		textHeight = _getReportedTextHeight();
		if (lineBoxes.length == 1 && lineBoxes[0].text.length == 0) {
			textWidth = 0.0;
		}
	}

	/**
	 * Calculates the x-position for a line based on the given alignment.
	 *
	 * @param lineWidth The width of the line to align.
	 * @param containerWidth The total available width for the gx.text.
	 * @param alignment The text alignment ("left", "center", "right").
	 * @return The x-position where the line should start.
	 */
	private inline function getAlignedStartX(lineWidth:Float, containerWidth:Float, ?align:TextAlign):Float {
		var ret:Float = 0.0;
		switch (align) {
			case LEFT:
				ret = 0.0;
			case CENTER:
				ret = (containerWidth - lineWidth) / 2;
			case RIGHT:
				ret = containerWidth - lineWidth;
			default:
		}

		return ret;
	}

	private inline function _getContentWidth():Float {
		var contentWidth:Float = availableWidth - (HORIZONTAL_GUTTER * 2.0);
		return contentWidth > 0 ? contentWidth : 0.0;
	}

	private inline function _getHorizontalContentRight():Float {
		return availableWidth - HORIZONTAL_GUTTER;
	}

	private inline function _getHorizontalHitTestRight():Float {
		return _getHorizontalContentRight() - 1.0;
	}

	private inline function _isLineVisible(line:LineBox):Bool {
		return line != null && line.y >= VERTICAL_GUTTER - 0.001 && line.y < availableHeight;
	}

	private inline function _isDocumentLineVisible(line:LineBox):Bool {
		return line != null && _getDocumentLineY(line) >= VERTICAL_GUTTER - 0.001 && _getDocumentLineY(line) < availableHeight;
	}

	private function _getFirstVisibleLineIndex():Int {
		for (i in 0...lineBoxes.length) {
			if (_isLineVisible(lineBoxes[i])) {
				return i;
			}
		}

		return -1;
	}

	private function _getLastVisibleLineIndex():Int {
		for (i in 0...lineBoxes.length) {
			var reverseIndex:Int = lineBoxes.length - 1 - i;
			if (_isLineVisible(lineBoxes[reverseIndex])) {
				return reverseIndex;
			}
		}

		return -1;
	}

	private inline function _isWithinHorizontalContentBounds(x:Float):Bool {
		return x >= HORIZONTAL_GUTTER && x < _getHorizontalHitTestRight();
	}

	/**
	 * Measures the height of a line by finding the maximum height of its glyphs.
	 *
	 * @param line The LineBox containing the glyph runs for the line.
	 * @return The height of the line.
	 */
	private inline function _measureLineMetrics(runs:Array<LayoutRun>, ?breakFormat:RichTextFormat) {
		var maxHeight:Float = 0.0;
		var maxAscent:Float = 0.0;
		var maxDescent:Float = 0.0;
		var maxLeading:Float = 0.0;

		for (run in runs) {
			var format:RichTextFormat = run.format;
			if (format.__lineHeight > maxHeight) {
				maxHeight = format.__lineHeight;
			}
			if (format.__lineAscent > maxAscent) {
				maxAscent = format.__lineAscent;
			}
			if (format.__lineDescent > maxDescent) {
				maxDescent = format.__lineDescent;
			}
			if (format.__lineLeading > maxLeading) {
				maxLeading = format.__lineLeading;
			}
		}

		if (breakFormat != null) {
			if (breakFormat.__lineHeight > maxHeight) {
				maxHeight = breakFormat.__lineHeight;
			}
			if (breakFormat.__lineAscent > maxAscent) {
				maxAscent = breakFormat.__lineAscent;
			}
			if (breakFormat.__lineDescent > maxDescent) {
				maxDescent = breakFormat.__lineDescent;
			}
			if (breakFormat.__lineLeading > maxLeading) {
				maxLeading = breakFormat.__lineLeading;
			}
		}

		var height:Float = maxHeight;
		var minimumHeight:Float = maxAscent + maxDescent;
		if (height < minimumHeight) {
			height = minimumHeight;
		}

		var leading:Float = height - minimumHeight;
		if (leading < maxLeading) {
			leading = maxLeading;
			height = minimumHeight + leading;
		}

		return {
			height: height,
			ascent: maxAscent,
			descent: maxDescent,
			leading: leading
		};
	}

	/**
	 * Measures the width of a GlyphRun by summing the advanceX values of its glyph metrics.
	 *
	 * @param run The GlyphRun to measure.
	 * @return The total width of the glyph run.
	 */
	private function measureGlyphRun(run:LayoutRun):Float {
		var width:Float = 0.0;
		for (i in 0...run.glyphLength) {
			width += run.getGlyphAdvanceAt(i);
		}
		return width;
	}

	public function getCaretPosition(caretIndex:Int, wrapCaretAffinity:Int = 0):{x:Float, y:Float, height:Float} {
		if (lineBoxes.length == 0) {
			return {x: 0.0, y: 0.0, height: 0.0};
		}

		var lastLine:LineBox = lineBoxes[lineBoxes.length - 1];
		var totalTextLength:Int = lastLine.startIndex + lastLine.length;
		var targetIndex:Int = caretIndex;
		if (targetIndex < 0) {
			targetIndex = 0;
		} else if (targetIndex > totalTextLength) {
			targetIndex = totalTextLength;
		}

		var lineIndex:Int = getLineIndexOfChar(targetIndex, totalTextLength);
		if (lineIndex == -1) {
			lineIndex = lineBoxes.length - 1;
		}
		lineIndex = _resolveCaretLineIndex(lineIndex, targetIndex, wrapCaretAffinity);

		var lineBox:LineBox = lineBoxes[lineIndex];
		var visibleLength:Int = lineBox.visibleLength;
		var localVisibleIndex:Int = targetIndex - lineBox.startIndex;
		if (localVisibleIndex < 0) {
			localVisibleIndex = 0;
		} else if (localVisibleIndex > visibleLength) {
			localVisibleIndex = visibleLength;
		}

		var x:Float = lineBox.x;
		var remaining:Int = localVisibleIndex;
		for (i in 0...lineBox.runs.length) {
			var run:LayoutRun = lineBox.runs[i];
			if (remaining <= run.length) {
				x += run.getXAtCharOffset(remaining);
				break;
			}

			x += run.width;
			remaining -= run.length;
		}

		var caretFormat:RichTextFormat = textEngine != null ? textEngine.getCaretFormatAtIndex(targetIndex) : null;
		var caretAscent:Float = caretFormat != null ? @:privateAccess caretFormat.__lineAscent : lineBox.ascent;
		var caretDescent:Float = caretFormat != null ? @:privateAccess caretFormat.__lineDescent : lineBox.descent;
		var caretHeight:Float = caretAscent + caretDescent;
		if (Math.isNaN(caretHeight) || caretHeight <= 0.0) {
			caretAscent = lineBox.ascent;
			caretDescent = lineBox.descent;
			caretHeight = _getLineContentHeight(lineBox);
		}

		return {x: x, y: lineBox.baselineY - caretAscent, height: caretHeight};
	}

	public function getCaretLineIndex(caretIndex:Int, wrapCaretAffinity:Int = 0):Int {
		if (lineBoxes.length == 0) {
			return -1;
		}

		var lastLine:LineBox = lineBoxes[lineBoxes.length - 1];
		var totalTextLength:Int = lastLine.startIndex + lastLine.length;
		var targetIndex:Int = caretIndex;
		if (targetIndex < 0) {
			targetIndex = 0;
		} else if (targetIndex > totalTextLength) {
			targetIndex = totalTextLength;
		}

		var lineIndex:Int = getLineIndexOfChar(targetIndex, totalTextLength);
		if (lineIndex == -1) {
			lineIndex = lineBoxes.length - 1;
		}

		return _resolveCaretLineIndex(lineIndex, targetIndex, wrapCaretAffinity);
	}

	private inline function _resolveCaretLineIndex(lineIndex:Int, targetIndex:Int, wrapCaretAffinity:Int):Int {
		if (lineIndex <= 0 || lineIndex >= lineBoxes.length) {
			return lineIndex;
		}

		var line:LineBox = lineBoxes[lineIndex];
		if (targetIndex != line.startIndex) {
			return lineIndex;
		}

		if (_isImmediatelyAfterExplicitBreak(targetIndex)) {
			return lineIndex;
		}

		var previousLine:LineBox = lineBoxes[lineIndex - 1];
		var previousEndIndex:Int = previousLine.startIndex + previousLine.length;
		var previousLineEndsWithExplicitBreak:Bool = previousLine.hasExplicitBreak;
		if (!previousLineEndsWithExplicitBreak && previousEndIndex == targetIndex) {
			if (wrapCaretAffinity > 0) {
				return lineIndex;
			}
			if (wrapCaretAffinity < 0) {
				return lineIndex - 1;
			}
			return lineIndex - 1;
		}

		return lineIndex;
	}

	private inline function _isImmediatelyAfterExplicitBreak(index:Int):Bool {
		if (index <= 0) {
			return false;
		}

		var value:String = textEngine.getText();
		return value != null && index <= value.length && value.charCodeAt(index - 1) == 10;
	}

	public inline function getLineCount():Int {
		return lineBoxes.length > 0 ? lineBoxes.length : 1;
	}

	public inline function getLine(lineIndex:Int):LineBox {
		if (lineIndex < 0 || lineIndex >= lineBoxes.length) {
			return null;
		}

		return lineBoxes[lineIndex];
	}

	public inline function getReportedTextHeightValue():Float {
		return _getReportedTextHeight();
	}

	private inline function _getLineVisibleLength(line:LineBox):Int {
		return line.visibleLength;
	}

	private function _getLineXAtCharIndex(line:LineBox, charIndex:Int):Float {
		var visibleEndIndex:Int = line.startIndex + _getLineVisibleLength(line);
		var clampedIndex:Int = charIndex;
		if (clampedIndex < line.startIndex) {
			clampedIndex = line.startIndex;
		} else if (clampedIndex > visibleEndIndex) {
			clampedIndex = visibleEndIndex;
		}

		var currentX:Float = line.x;
		var currentIndex:Int = line.startIndex;
		for (i in 0...line.runs.length) {
			var run:LayoutRun = line.runs[i];
			var runEndIndex:Int = currentIndex + run.length;
			if (clampedIndex <= runEndIndex) {
				return currentX + run.getXAtCharOffset(clampedIndex - currentIndex);
			}

			currentX += run.width;
			currentIndex = runEndIndex;
		}

		return currentX;
	}

	private inline function _getLineBottom(line:LineBox):Float {
		return line.y + line.height;
	}

	private inline function _getDocumentLineX(line:LineBox):Float {
		return line.x + viewportOffsetX;
	}

	private inline function _getDocumentLineY(line:LineBox):Float {
		return line.y + viewportOffsetY;
	}

	private inline function _getDocumentBaselineY(line:LineBox):Float {
		return line.baselineY + viewportOffsetY;
	}

	private inline function _getDocumentLineBottom(line:LineBox):Float {
		return _getDocumentLineY(line) + line.height;
	}

	private inline function _getLineContentTop(line:LineBox):Float {
		return line.baselineY - line.ascent;
	}

	private inline function _getDocumentLineContentTop(line:LineBox):Float {
		return _getDocumentBaselineY(line) - line.ascent;
	}

	private inline function _getLineContentHeight(line:LineBox):Float {
		var contentHeight:Float = line.ascent + line.descent;
		return contentHeight > 0 ? contentHeight : line.height;
	}

	private inline function _getLineContentBottom(line:LineBox):Float {
		return _getLineContentTop(line) + _getLineContentHeight(line);
	}

	private inline function _getReportedLineHeight(line:LineBox):Float {
		return line.height > 0.05 ? line.height - 0.05 : line.height;
	}

	private function _getReportedTextHeight():Float {
		if (lineBoxes.length == 0) {
			return 0.0;
		}

		var lineCount:Int = lineBoxes.length;
		if (excludeTrailingEmptyHtmlParagraphFromTextHeight && lineCount > 1 && _getLineVisibleLength(lineBoxes[lineCount - 1]) == 0) {
			lineCount--;
		}

		var totalHeight:Float = 0.0;
		for (i in 0...lineCount) {
			var line:LineBox = lineBoxes[i];
			var reportedHeight:Float = i == lineCount - 1 ? _getLineContentHeight(line) : _getReportedLineHeight(line);
			totalHeight += i == lineCount - 1 ? reportedHeight : reportedHeight * lineSpacing;
		}

		return totalHeight;
	}

	public function getSelectionRectangles(beginIndex:Int, endIndex:Int, textLength:Int):Array<Rectangle> {
		var rectangles:Array<Rectangle> = [];
		if (textLength == 0 || beginIndex == endIndex) {
			return rectangles;
		}

		var selectionStart:Int = beginIndex < endIndex ? beginIndex : endIndex;
		var selectionEnd:Int = beginIndex > endIndex ? beginIndex : endIndex;
		if (selectionStart < 0) {
			selectionStart = 0;
		}

		if (selectionEnd > textLength) {
			selectionEnd = textLength;
		}

		for (i in 0...lineBoxes.length) {
			var line:LineBox = lineBoxes[i];
			var visibleLength:Int = _getLineVisibleLength(line);
			var selectableLength:Int = visibleLength;
			if (selectableLength == 0 && line.hasExplicitBreak) {
				selectableLength = 1;
			}
			if (selectableLength == 0) {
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
				// Empty explicit-break lines still own a selectable newline slot.
				rectX = _getLineXAtCharIndex(line, line.startIndex);
				rectEndX = rectX + (HORIZONTAL_GUTTER * 2.0);
			} else {
				var rectStartIndex:Int = selectionStart > lineSelectableStart ? selectionStart : lineSelectableStart;
				var rectEndIndex:Int = selectionEnd < (line.startIndex + visibleLength) ? selectionEnd : (line.startIndex + visibleLength);
				rectX = _getLineXAtCharIndex(line, rectStartIndex);
				rectEndX = _getLineXAtCharIndex(line, rectEndIndex);
			}
			if (rectEndX > rectX) {
				rectangles.push(new Rectangle(rectX, _getLineContentTop(line), rectEndX - rectX, _getLineContentHeight(line)));
			}
		}

		return rectangles;
	}

	public function getLineIndexAtPoint(x:Float, y:Float):Int {
		if (!_isWithinHorizontalContentBounds(x)) {
			return -1;
		}

		if (lineBoxes.length == 0) {
			return -1;
		}

		var firstVisibleLineIndex:Int = _getFirstVisibleLineIndex();
		if (firstVisibleLineIndex == -1) {
			return -1;
		}

		var lastVisibleLineIndex:Int = _getLastVisibleLineIndex();
		if (lastVisibleLineIndex == -1) {
			return -1;
		}

		var targetLineIndex:Int = 0;
		var firstLine:LineBox = lineBoxes[firstVisibleLineIndex];
		if (y <= firstLine.y) {
			targetLineIndex = firstVisibleLineIndex;
		} else {
			var lastVisibleLine:LineBox = lineBoxes[lastVisibleLineIndex];
			if (y >= _getLineBottom(lastVisibleLine)) {
				targetLineIndex = lastVisibleLineIndex;
			} else {
				targetLineIndex = lastVisibleLineIndex;
				for (i in firstVisibleLineIndex...lastVisibleLineIndex + 1) {
					var line:LineBox = lineBoxes[i];
					if (!_isLineVisible(line)) {
						continue;
					}

					if (y >= line.y && y <= _getLineBottom(line)) {
						targetLineIndex = i;
						break;
					}

					if (i < lastVisibleLineIndex) {
						var nextLine:LineBox = lineBoxes[i + 1];
						if (!_isLineVisible(nextLine)) {
							targetLineIndex = i;
							break;
						}

						if (y < nextLine.y) {
							var distanceToCurrent:Float = Math.abs(y - _getLineBottom(line));
							var distanceToNext:Float = Math.abs(nextLine.y - y);
							targetLineIndex = distanceToCurrent <= distanceToNext ? i : i + 1;
							break;
						}
					}
				}
			}
		}

		var targetLine:LineBox = lineBoxes[targetLineIndex];
		if (!_isLineVisible(targetLine)) {
			return -1;
		}

		if (_getLineVisibleLength(targetLine) == 0) {
			return targetLineIndex;
		}

		return targetLineIndex;
	}

	public function getDocumentLineIndexAtPoint(x:Float, y:Float):Int {
		if (!_isWithinHorizontalContentBounds(x) || lineBoxes.length == 0) {
			return -1;
		}

		var firstVisibleLineIndex:Int = -1;
		for (i in 0...lineBoxes.length) {
			if (_isDocumentLineVisible(lineBoxes[i])) {
				firstVisibleLineIndex = i;
				break;
			}
		}
		if (firstVisibleLineIndex == -1) {
			return -1;
		}

		var lastVisibleLineIndex:Int = -1;
		for (i in 0...lineBoxes.length) {
			var reverseIndex:Int = lineBoxes.length - 1 - i;
			if (_isDocumentLineVisible(lineBoxes[reverseIndex])) {
				lastVisibleLineIndex = reverseIndex;
				break;
			}
		}
		if (lastVisibleLineIndex == -1) {
			return -1;
		}

		var targetLineIndex:Int = 0;
		var firstLine:LineBox = lineBoxes[firstVisibleLineIndex];
		if (y <= _getDocumentLineY(firstLine)) {
			targetLineIndex = firstVisibleLineIndex;
		} else {
			var lastLine:LineBox = lineBoxes[lastVisibleLineIndex];
			if (y >= _getDocumentLineBottom(lastLine)) {
				targetLineIndex = lastVisibleLineIndex;
			} else {
				targetLineIndex = lastVisibleLineIndex;
				for (i in firstVisibleLineIndex...lastVisibleLineIndex + 1) {
					var line:LineBox = lineBoxes[i];
					if (!_isDocumentLineVisible(line)) {
						continue;
					}
					var lineTop:Float = _getDocumentLineY(line);
					var lineBottom:Float = _getDocumentLineBottom(line);
					if (y >= lineTop && y <= lineBottom) {
						targetLineIndex = i;
						break;
					}

					if (i < lastVisibleLineIndex) {
						var nextLine:LineBox = lineBoxes[i + 1];
						if (!_isDocumentLineVisible(nextLine)) {
							targetLineIndex = i;
							break;
						}
						var nextLineTop:Float = _getDocumentLineY(nextLine);
						if (y < nextLineTop) {
							var distanceToCurrent:Float = Math.abs(y - lineBottom);
							var distanceToNext:Float = Math.abs(nextLineTop - y);
							targetLineIndex = distanceToCurrent <= distanceToNext ? i : i + 1;
							break;
						}
					}
				}
			}
		}

		var targetLine:LineBox = lineBoxes[targetLineIndex];
		if (_getLineVisibleLength(targetLine) == 0) {
			return targetLineIndex;
		}

		return targetLineIndex;
	}

	public function getLineIndexAtY(y:Float):Int {
		for (i in 0...lineBoxes.length) {
			var line:LineBox = lineBoxes[i];
			if (_isLineVisible(line) && y >= line.y && y <= _getLineBottom(line)) {
				return i;
			}
		}

		return -1;
	}

	public function getCharBoundaries(charIndex:Int, textLength:Int):Rectangle {
		if (charIndex < 0 || charIndex >= textLength) {
			return null;
		}

		for (line in lineBoxes) {
			if (!_isLineVisible(line)) {
				continue;
			}

			var visibleLength:Int = _getLineVisibleLength(line);
			var lineStartIndex:Int = line.startIndex;
			var lineVisibleEndIndex:Int = lineStartIndex + visibleLength;
			var lineEndIndex:Int = lineStartIndex + line.length;

			if (charIndex < lineStartIndex || charIndex >= lineEndIndex) {
				continue;
			}

			var currentX:Float = line.x;
			var currentIndex:Int = lineStartIndex;
			for (i in 0...line.runs.length) {
				var run:LayoutRun = line.runs[i];
				var runEndIndex:Int = currentIndex + run.length;
				if (charIndex < runEndIndex) {
					var localCharIndex:Int = charIndex - currentIndex;
					var rectX:Float = currentX + run.getXAtCharOffset(localCharIndex);
					var rectWidth:Float = run.getCharWidthAt(localCharIndex);
					return new Rectangle(rectX, _getLineContentTop(line), rectWidth, _getLineContentHeight(line));
				}

				currentX += run.width;
				currentIndex = runEndIndex;
			}

			if (charIndex == lineVisibleEndIndex && lineEndIndex > lineVisibleEndIndex) {
				return null;
			}
		}

		return null;
	}

	public function getDocumentCharBoundaries(charIndex:Int, textLength:Int):Rectangle {
		if (charIndex < 0 || charIndex >= textLength) {
			return null;
		}

		for (line in lineBoxes) {
			if (!_isDocumentLineVisible(line)) {
				continue;
			}

			var visibleLength:Int = _getLineVisibleLength(line);
			var lineStartIndex:Int = line.startIndex;
			var lineVisibleEndIndex:Int = lineStartIndex + visibleLength;
			var lineEndIndex:Int = lineStartIndex + line.length;

			if (charIndex < lineStartIndex || charIndex >= lineEndIndex) {
				continue;
			}

			var currentX:Float = _getDocumentLineX(line);
			var currentIndex:Int = lineStartIndex;
			for (i in 0...line.runs.length) {
				var run:LayoutRun = line.runs[i];
				var runEndIndex:Int = currentIndex + run.length;
				if (charIndex < runEndIndex) {
					var localCharIndex:Int = charIndex - currentIndex;
					var rectX:Float = currentX + run.getXAtCharOffset(localCharIndex);
					var rectWidth:Float = run.getCharWidthAt(localCharIndex);
					return new Rectangle(rectX, _getDocumentLineContentTop(line), rectWidth, _getLineContentHeight(line));
				}

				currentX += run.width;
				currentIndex = runEndIndex;
			}

			if (charIndex == lineVisibleEndIndex && lineEndIndex > lineVisibleEndIndex) {
				return null;
			}
		}

		return null;
	}

	public function getCharIndexAtPoint(x:Float, y:Float, textLength:Int):Int {
		if (textLength == 0) {
			return -1;
		}

		if (!_isWithinHorizontalContentBounds(x)) {
			return -1;
		}

		var lineIndex:Int = getLineIndexAtPoint(x, y);
		if (lineIndex == -1) {
			return -1;
		}

		var line:LineBox = lineBoxes[lineIndex];
		if (x < line.x || _isPastLastVisibleCharHitBoundary(line, x) || x >= line.x + line.fullWidth) {
			return -1;
		}
		if (y < _getLineContentTop(line) || y >= _getLineContentBottom(line)) {
			return -1;
		}

		var useNearestHitBoundary:Bool = y >= line.y && y <= _getLineBottom(line);
		if (!useNearestHitBoundary && lineBoxes.length == 1 && !_lineHasTabs(line)) {
			useNearestHitBoundary = true;
		}
		if (!useNearestHitBoundary && line.align == JUSTIFY) {
			useNearestHitBoundary = true;
		}
		var currentX:Float = line.x;
		var currentIndex:Int = line.startIndex;
		var visibleEndIndex:Int = line.startIndex + _getLineVisibleLength(line);
		for (i in 0...line.runs.length) {
			var run:LayoutRun = line.runs[i];
			var localX:Float = x - currentX;
			var effectiveNearestHitBoundary:Bool = useNearestHitBoundary || _runHasTabs(run);
			var onTrackedRunRightEdge:Bool = effectiveNearestHitBoundary && run.isOnTrackedRightEdge(localX);
			if (x < currentX + run.width || onTrackedRunRightEdge) {
				var resolvedIndex:Int = currentIndex + run.getCharOffsetAtX(localX, effectiveNearestHitBoundary);
				resolvedIndex = _resolveNearestHitIndex(line, run, currentIndex, currentX, resolvedIndex, visibleEndIndex, x, effectiveNearestHitBoundary,
					useNearestHitBoundary, false);
				if (!useNearestHitBoundary && resolvedIndex == currentIndex + run.length - 1 && i < line.runs.length - 1) {
					var nextRun:LayoutRun = line.runs[i + 1];
					if (nextRun.length > 0) {
						var nextChar:String = nextRun.chars.substr(0, 1);
						if (nextChar == " " || nextChar == "\t") {
							var nextWidth:Float = nextRun.getXAtCharOffset(1);
							var nextBoundary:Float = (currentX + run.width) - Math.min(nextWidth * 0.3, 1.2);
							if (x >= nextBoundary - HIT_TEST_EPSILON) {
								resolvedIndex += 1;
							}
						}
					}
				}
				if (resolvedIndex >= visibleEndIndex) {
					return -1;
				}
				return resolvedIndex;
			}

			currentX += run.width;
			currentIndex += run.length;
		}

		return currentIndex >= visibleEndIndex ? -1 : currentIndex;
	}

	public function getDocumentCharIndexAtPoint(x:Float, y:Float, textLength:Int):Int {
		if (textLength == 0 || !_isWithinHorizontalContentBounds(x)) {
			return -1;
		}

		var lineIndex:Int = getDocumentLineIndexAtPoint(x, y);
		if (lineIndex == -1) {
			return -1;
		}

		var line:LineBox = lineBoxes[lineIndex];
		var lineX:Float = _getDocumentLineX(line);
		if (x < lineX || _isPastLastDocumentCharHitBoundary(line, x) || x >= lineX + line.fullWidth) {
			return -1;
		}
		if (y < _getDocumentLineContentTop(line) || y >= _getDocumentLineContentTop(line) + _getLineContentHeight(line)) {
			return -1;
		}

		var useNearestHitBoundary:Bool = y >= _getDocumentLineY(line) && y <= _getDocumentLineBottom(line);
		if (!useNearestHitBoundary && lineBoxes.length == 1 && !_lineHasTabs(line)) {
			useNearestHitBoundary = true;
		}
		if (!useNearestHitBoundary && line.align == JUSTIFY) {
			useNearestHitBoundary = true;
		}
		var currentX:Float = lineX;
		var currentIndex:Int = line.startIndex;
		var visibleEndIndex:Int = line.startIndex + _getLineVisibleLength(line);
		for (i in 0...line.runs.length) {
			var run:LayoutRun = line.runs[i];
			var localX:Float = x - currentX;
			var effectiveNearestHitBoundary:Bool = useNearestHitBoundary || _runHasTabs(run);
			var onTrackedRunRightEdge:Bool = effectiveNearestHitBoundary && run.isOnTrackedRightEdge(localX);
			if (x < currentX + run.width || onTrackedRunRightEdge) {
				var resolvedIndex:Int = currentIndex + run.getCharOffsetAtX(localX, effectiveNearestHitBoundary);
				resolvedIndex = _resolveNearestHitIndex(line, run, currentIndex, currentX, resolvedIndex, visibleEndIndex, x, effectiveNearestHitBoundary,
					useNearestHitBoundary, true);
				if (!useNearestHitBoundary && resolvedIndex == currentIndex + run.length - 1 && i < line.runs.length - 1) {
					var nextRun:LayoutRun = line.runs[i + 1];
					if (nextRun.length > 0) {
						var nextChar:String = nextRun.chars.substr(0, 1);
						if (nextChar == " " || nextChar == "\t") {
							var nextWidth:Float = nextRun.getXAtCharOffset(1);
							var nextBoundary:Float = (currentX + run.width) - Math.min(nextWidth * 0.3, 1.2);
							if (x >= nextBoundary - HIT_TEST_EPSILON) {
								resolvedIndex += 1;
							}
						}
					}
				}
				if (resolvedIndex >= visibleEndIndex) {
					return -1;
				}
				return resolvedIndex;
			}

			currentX += run.width;
			currentIndex += run.length;
		}

		return currentIndex >= visibleEndIndex ? -1 : currentIndex;
	}

	private function _isPastLastVisibleCharHitBoundary(line:LineBox, x:Float):Bool {
		var visibleLength:Int = _getLineVisibleLength(line);
		if (visibleLength <= 0) {
			return false;
		}

		var lastVisibleCharIndex:Int = line.startIndex + visibleLength - 1;
		var lastCharStartX:Float = _getLineXAtCharIndex(line, lastVisibleCharIndex);
		if (x < lastCharStartX) {
			return false;
		}

		var lastCharEndX:Float = _getLineXAtCharIndex(line, lastVisibleCharIndex + 1);
		if (lastCharEndX <= lastCharStartX) {
			return true;
		}

		var hitBoundaryX:Float = _getLineHitBoundaryX(line, lastVisibleCharIndex, false);
		return x >= hitBoundaryX - HIT_TEST_EPSILON;
	}

	private inline function _resolveNearestHitIndex(line:LineBox, run:LayoutRun, currentIndex:Int, currentX:Float, resolvedIndex:Int, visibleEndIndex:Int, x:Float,
		useNearestHitBoundary:Bool, insideLineContent:Bool, documentSpace:Bool):Int {
		if (!useNearestHitBoundary) {
			return resolvedIndex;
		}

		// Keep the public hit-test flow simple. Tiny embedded NORMAL quirks are
		// quarantined behind the policy lookup and a few geometry helpers here.
		var adjustedIndex:Int = resolvedIndex;
		if (!insideLineContent && _runHasTabs(run)) {
			adjustedIndex = _resolveTabRunMidpointBoundary(run, currentIndex, adjustedIndex, visibleEndIndex, currentX, x);
		}
		if (EmbeddedNormalHitTestingPolicy.ENABLE_SMALL_HIT_COMPENSATION) {
			adjustedIndex = _resolveCrossRunTinyRightEdgeCascade(line, run, currentIndex, adjustedIndex, visibleEndIndex, x, documentSpace);
			adjustedIndex = _resolveCrossRunThinWhitespaceBoundary(line, run, currentIndex, currentX, adjustedIndex, visibleEndIndex, x);
			adjustedIndex = _resolveWhitespaceFlankedPipeBoundary(line, run, currentIndex, adjustedIndex, visibleEndIndex, x);
		}

		return adjustedIndex;
	}

	private inline function _resolveTabRunMidpointBoundary(run:LayoutRun, runStartIndex:Int, resolvedIndex:Int, visibleEndIndex:Int, runStartX:Float, x:Float):Int {
		if (resolvedIndex < runStartIndex || resolvedIndex + 1 >= visibleEndIndex) {
			return resolvedIndex;
		}

		var localCharIndex:Int = resolvedIndex - runStartIndex;
		var startX:Float = runStartX + run.getXAtCharOffset(localCharIndex);
		var endX:Float = runStartX + run.getXAtCharOffset(localCharIndex + 1);
		if (endX <= startX) {
			return resolvedIndex;
		}

		var midpointX:Float = startX + ((endX - startX) * 0.5);
		return x >= midpointX - HIT_TEST_EPSILON ? resolvedIndex + 1 : resolvedIndex;
	}

	private function _resolveCrossRunTinyRightEdgeCascade(line:LineBox, run:LayoutRun, runStartIndex:Int, resolvedIndex:Int, visibleEndIndex:Int, x:Float,
		documentSpace:Bool):Int {
		if (run.format == null || run.format.__resolvedSize != 4) {
			return resolvedIndex;
		}

		var runEndIndex:Int = runStartIndex + run.length;
		if (resolvedIndex != runEndIndex || runEndIndex + 1 >= visibleEndIndex) {
			return resolvedIndex;
		}

		var value:String = textEngine.getText();
		if (value == null || runEndIndex <= 0 || runEndIndex >= value.length) {
			return resolvedIndex;
		}

		var currentCharIndex:Int = runEndIndex - 1;
		var currentChar:String = value.charAt(currentCharIndex);
		var nextChar:String = value.charAt(runEndIndex);
		var nextNextChar:String = runEndIndex + 1 < value.length ? value.charAt(runEndIndex + 1) : "";
		if (nextChar == null || nextChar.length == 0) {
			return resolvedIndex;
		}

		var currentStartX:Float = _getLineXAtCharIndex(line, currentCharIndex);
		var currentEndX:Float = _getLineXAtCharIndex(line, runEndIndex);
		var nextEndX:Float = _getLineXAtCharIndex(line, runEndIndex + 1);
		if (documentSpace) {
			currentStartX += viewportOffsetX;
			currentEndX += viewportOffsetX;
			nextEndX += viewportOffsetX;
		}

		var currentWidth:Float = currentEndX - currentStartX;
		var nextWidth:Float = nextEndX - currentEndX;
		if (currentWidth <= 0.0 || nextWidth <= 0.0) {
			return resolvedIndex;
		}

		return EmbeddedNormalHitTestingPolicy.shouldCascadeRightEdgeHandoff(run.format.__resolvedSize, currentChar, currentWidth, nextChar, nextNextChar, nextWidth, x,
			currentEndX)
			? runEndIndex + 1
			: resolvedIndex;
	}

	private function _resolveCrossRunThinWhitespaceBoundary(line:LineBox, run:LayoutRun, runStartIndex:Int, runStartX:Float, resolvedIndex:Int, visibleEndIndex:Int, x:Float):Int {
		if (run.format == null) {
			return resolvedIndex;
		}

		var size:Int = run.format.__resolvedSize;
		if (size != 6 && size != 7) {
			return resolvedIndex;
		}

		var runEndIndex:Int = runStartIndex + run.length;
		if (runEndIndex >= visibleEndIndex) {
			return resolvedIndex;
		}

		var currentCharIndex:Int = runEndIndex - 1;
		if (resolvedIndex != currentCharIndex) {
			return resolvedIndex;
		}

		var value:String = textEngine.getText();
		if (value == null || runEndIndex >= value.length) {
			return resolvedIndex;
		}

		var nextChar:String = value.charAt(runEndIndex);
		var currentChar:String = value.charAt(currentCharIndex);
		var startX:Float = runStartX + run.getXAtCharOffset(run.length - 1);
		var endX:Float = runStartX + run.getXAtCharOffset(run.length);
		var boundary:Null<Float> = EmbeddedNormalHitTestingPolicy.getCrossRunWhitespaceHandoffBoundaryX(size, currentChar, nextChar, startX, endX);
		if (boundary == null) {
			return resolvedIndex;
		}

		// These are the surviving 6px/7px cross-run seams: a tiny visible glyph at the
		// end of one run handing off into a leading whitespace run.
		return x >= boundary - HIT_TEST_EPSILON ? runEndIndex : resolvedIndex;
	}

	private function _resolveWhitespaceFlankedPipeBoundary(line:LineBox, run:LayoutRun, runStartIndex:Int, resolvedIndex:Int, visibleEndIndex:Int, x:Float):Int {
		if (run.format == null || run.format.__resolvedSize != 6) {
			return resolvedIndex;
		}

		var value:String = textEngine.getText();
		if (value == null || value.length == 0) {
			return resolvedIndex;
		}

		var candidateIndex:Int = resolvedIndex > runStartIndex ? resolvedIndex - 1 : resolvedIndex;
		if (candidateIndex < 0 || candidateIndex >= visibleEndIndex || candidateIndex >= value.length) {
			return resolvedIndex;
		}

		if (value.charAt(candidateIndex) != "|" || candidateIndex == 0 || candidateIndex + 1 >= value.length) {
			return resolvedIndex;
		}

		var startX:Float = _getLineXAtCharIndex(line, candidateIndex);
		var endX:Float = _getLineXAtCharIndex(line, candidateIndex + 1);
		var boundary:Null<Float> = EmbeddedNormalHitTestingPolicy.getWhitespaceFlankedDividerBoundaryX(run.format.__resolvedSize, value.charAt(candidateIndex - 1),
			value.charAt(candidateIndex), value.charAt(candidateIndex + 1), startX, endX);
		if (boundary == null) {
			return resolvedIndex;
		}

		return x < boundary - HIT_TEST_EPSILON ? candidateIndex : candidateIndex + 1;
	}

	private function _isPastLastDocumentCharHitBoundary(line:LineBox, x:Float):Bool {
		var visibleLength:Int = _getLineVisibleLength(line);
		if (visibleLength <= 0) {
			return false;
		}

		var lastVisibleCharIndex:Int = line.startIndex + visibleLength - 1;
		var lastCharStartX:Float = _getLineXAtCharIndex(line, lastVisibleCharIndex) + viewportOffsetX;
		if (x < lastCharStartX) {
			return false;
		}

		var lastCharEndX:Float = _getLineXAtCharIndex(line, lastVisibleCharIndex + 1) + viewportOffsetX;
		if (lastCharEndX <= lastCharStartX) {
			return true;
		}

		var hitBoundaryX:Float = _getLineHitBoundaryX(line, lastVisibleCharIndex, true);
		return x >= hitBoundaryX - HIT_TEST_EPSILON;
	}

	private function _getLineEndHitBoundaryOverride(line:LineBox, charIndex:Int, documentSpace:Bool):Null<Float> {
		if (line != null && line.hasExplicitBreak && line.visibleLength == 1 && charIndex == line.startIndex) {
			var singleCharStartX:Float = _getLineXAtCharIndex(line, charIndex);
			if (documentSpace) {
				singleCharStartX += viewportOffsetX;
			}
			var singleCharEndX:Float = _getLineXAtCharIndex(line, charIndex + 1);
			if (documentSpace) {
				singleCharEndX += viewportOffsetX;
			}
			return singleCharStartX + ((singleCharEndX - singleCharStartX) * 0.6);
		}

		var currentX:Float = documentSpace ? _getDocumentLineX(line) : line.x;
		var currentIndex:Int = line.startIndex;
		for (i in 0...line.runs.length) {
			var run:LayoutRun = line.runs[i];
			var runEndIndex:Int = currentIndex + run.length;
			if (charIndex < runEndIndex) {
				if (!EmbeddedNormalHitTestingPolicy.ENABLE_SMALL_HIT_COMPENSATION
					|| run.format == null
					|| (run.format.__resolvedSize != 5 && run.format.__resolvedSize != 7 && run.format.__resolvedSize != 10)) {
					return null;
				}

				var localCharIndex:Int = charIndex - currentIndex;
				var startX:Float = currentX + run.getXAtCharOffset(localCharIndex);
				var endX:Float = currentX + run.getXAtCharOffset(localCharIndex + 1);
				return EmbeddedNormalHitTestingPolicy.getLineEndBoundaryOverrideX(run.format.__resolvedSize, run.chars.charAt(localCharIndex), startX, endX);
			}

			currentX += run.width;
			currentIndex = runEndIndex;
		}

		return null;
	}

	private function _getLineNearestHitBoundaryX(line:LineBox, charIndex:Int, documentSpace:Bool):Float {
		var currentX:Float = documentSpace ? _getDocumentLineX(line) : line.x;
		var currentIndex:Int = line.startIndex;
		for (i in 0...line.runs.length) {
			var run:LayoutRun = line.runs[i];
			var runEndIndex:Int = currentIndex + run.length;
			if (charIndex < runEndIndex) {
				var localCharIndex:Int = charIndex - currentIndex;
				return currentX + run.getNearestHitBoundaryXAt(localCharIndex);
			}

			currentX += run.width;
			currentIndex = runEndIndex;
		}

		return currentX;
	}

	private inline function _getLineHitBoundaryX(line:LineBox, charIndex:Int, documentSpace:Bool):Float {
		var boundary:Float = _getLineNearestHitBoundaryX(line, charIndex, documentSpace);
		var overrideBoundary:Null<Float> = _getLineEndHitBoundaryOverride(line, charIndex, documentSpace);
		return overrideBoundary != null ? overrideBoundary : boundary;
	}

	public function getNearestCharIndexAtPoint(x:Float, y:Float, textLength:Int):Int {
		if (textLength == 0 || lineBoxes.length == 0) {
			return 0;
		}

		var firstVisibleLineIndex:Int = _getFirstVisibleLineIndex();
		if (firstVisibleLineIndex == -1) {
			return 0;
		}

		var targetLine:LineBox = lineBoxes[firstVisibleLineIndex];
		if (y <= targetLine.y) {
			return targetLine.startIndex;
		}

		var lastVisibleLineIndex:Int = _getLastVisibleLineIndex();
		if (lastVisibleLineIndex == -1) {
			return 0;
		}

		var lastLine:LineBox = lineBoxes[lastVisibleLineIndex];
		if (y >= _getLineContentBottom(lastLine)) {
			return lastLine.startIndex + _getLineVisibleLength(lastLine);
		}

		for (i in firstVisibleLineIndex...lastVisibleLineIndex + 1) {
			var line:LineBox = lineBoxes[i];
			if (!_isLineVisible(line)) {
				continue;
			}
			if (y >= line.y && y <= _getLineBottom(line)) {
				targetLine = line;
				break;
			}

			if (i < lastVisibleLineIndex) {
				var nextLine:LineBox = lineBoxes[i + 1];
				if (!_isLineVisible(nextLine)) {
					targetLine = line;
					break;
				}

				if (y < nextLine.y) {
					var distanceToCurrent:Float = Math.abs(y - _getLineBottom(line));
					var distanceToNext:Float = Math.abs(nextLine.y - y);
					targetLine = distanceToCurrent <= distanceToNext ? line : nextLine;
					break;
				}
			}
		}

		var visibleLength:Int = _getLineVisibleLength(targetLine);
		if (x <= targetLine.x) {
			return targetLine.startIndex;
		}

		if (x >= targetLine.x + targetLine.fullWidth) {
			return targetLine.startIndex + visibleLength;
		}

		var currentX:Float = targetLine.x;
		var currentIndex:Int = targetLine.startIndex;
		for (i in 0...targetLine.runs.length) {
			var run:LayoutRun = targetLine.runs[i];
			if (x <= currentX + run.width) {
				return currentIndex + run.getCharOffsetAtX(x - currentX, true);
			}

			currentX += run.width;
			currentIndex += run.length;
		}

		return targetLine.startIndex + visibleLength;
	}

	public function getLineIndexOfChar(charIndex:Int, textLength:Int):Int {
		if (charIndex < 0 || charIndex > textLength) {
			return -1;
		}

		if (textLength == 0) {
			return -1;
		}

		var low:Int = 0;
		var high:Int = lineBoxes.length - 1;
		while (low <= high) {
			var mid:Int = low + ((high - low) >> 1);
			var line:LineBox = lineBoxes[mid];
			var lineStart:Int = line.startIndex;
			var lineEnd:Int = lineStart + line.length;
			if (charIndex < lineStart) {
				high = mid - 1;
			} else if (charIndex >= lineEnd) {
				low = mid + 1;
			} else {
				return mid;
			}
		}

		return -1;
	}

	public function getNearestCharIndexOnLine(lineIndex:Int, x:Float):Int {
		var targetLine:LineBox = getLine(lineIndex);
		if (targetLine == null) {
			return -1;
		}

		var visibleLength:Int = _getLineVisibleLength(targetLine);
		if (visibleLength <= 0) {
			return targetLine.startIndex;
		}

		if (x <= targetLine.x) {
			return targetLine.startIndex;
		}

		if (x >= targetLine.x + targetLine.fullWidth) {
			return targetLine.startIndex + visibleLength;
		}

		var currentX:Float = targetLine.x;
		var currentIndex:Int = targetLine.startIndex;
		for (i in 0...targetLine.runs.length) {
			var run:LayoutRun = targetLine.runs[i];
			if (x <= currentX + run.width) {
				var resolvedIndex:Int = currentIndex + run.getCharOffsetAtX(x - currentX, true);
				var visibleEndIndex:Int = targetLine.startIndex + visibleLength;
				return resolvedIndex > visibleEndIndex ? visibleEndIndex : resolvedIndex;
			}

			currentX += run.width;
			currentIndex += run.length;
		}

		return targetLine.startIndex + visibleLength;
	}

	private inline function _resetViewportOffset():Void {
		if (viewportOffsetX == 0.0 && viewportOffsetY == 0.0) {
			return;
		}

		for (line in lineBoxes) {
			line.x += viewportOffsetX;
			line.y += viewportOffsetY;
			line.baselineY += viewportOffsetY;
		}

		viewportOffsetX = 0.0;
		viewportOffsetY = 0.0;
	}

	private function _applyViewportOffset(targetOffsetX:Float, targetOffsetY:Float):Bool {
		var deltaX:Float = targetOffsetX - viewportOffsetX;
		var deltaY:Float = targetOffsetY - viewportOffsetY;
		if (Math.abs(deltaX) <= 0.001 && Math.abs(deltaY) <= 0.001) {
			return false;
		}

		for (line in lineBoxes) {
			line.x -= deltaX;
			line.y -= deltaY;
			line.baselineY -= deltaY;
		}

		viewportOffsetX = targetOffsetX;
		viewportOffsetY = targetOffsetY;
		return true;
	}

	private function _resolveViewportFirstLineIndex(caretIndex:Int, wrapCaretAffinity:Int):Int {
		if (lineBoxes.length == 0) {
			return 0;
		}

		var caretLineIndex:Int = getCaretLineIndex(caretIndex, wrapCaretAffinity);
		if (caretLineIndex <= 0) {
			return 0;
		}

		var firstVisibleLineIndex:Int = 0;
		while (firstVisibleLineIndex < caretLineIndex && !_isLineVisibleFrom(firstVisibleLineIndex, caretLineIndex)) {
			firstVisibleLineIndex++;
		}

		return firstVisibleLineIndex;
	}

	private inline function _clampScrollV(value:Int):Int {
		if (lineBoxes.length <= 1) {
			return 1;
		}

		if (value < 1) {
			return 1;
		}

		var maxScrollV:Int = _resolveBottomAlignedFirstLineIndex() + 1;
		return value > maxScrollV ? maxScrollV : value;
	}

	private inline function _clampScrollH(value:Int):Int {
		if (lineBoxes.length == 0) {
			return 0;
		}

		if (value < 0) {
			return 0;
		}

		var maxScrollH:Int = _resolveMaxScrollH();
		return value > maxScrollH ? maxScrollH : value;
	}

	private function _resolveViewportScrollH(caretIndex:Int, wrapCaretAffinity:Int, caretXOverride:Null<Float>):Int {
		var maxScrollH:Int = _resolveMaxScrollH();
		if (maxScrollH <= 0) {
			return 0;
		}

		var currentScrollH:Int = _clampScrollH(viewportScrollH);
		var caretX:Float = caretXOverride != null ? caretXOverride : getCaretPosition(caretIndex, wrapCaretAffinity).x;
		var rawCaretX:Float = caretX + viewportOffsetX;
		var targetScrollH:Int = currentScrollH;
		var leftBoundary:Float = HORIZONTAL_GUTTER;
		var rightBoundary:Float = _getHorizontalHitTestRight();
		if (rawCaretX < currentScrollH + leftBoundary) {
			targetScrollH = Std.int(Math.floor(rawCaretX - leftBoundary));
		} else if (rawCaretX > currentScrollH + rightBoundary) {
			targetScrollH = Std.int(Math.ceil(rawCaretX - rightBoundary));
		}

		return _clampScrollH(targetScrollH);
	}

	private function _resolveMaxScrollH():Int {
		if (wordWrap) {
			return 0;
		}

		var overflowWidth:Float = getDrawnTextWidth() - _getContentWidth();
		return overflowWidth > 0.0 ? Std.int(Math.ceil(overflowWidth)) : 0;
	}

	/** The widest line as drawn (see `drawnLineWidth`); `textWidth` when lines are drawn as laid out. */
	public function getDrawnTextWidth():Float {
		if (drawnLineWidth == null) {
			return textWidth;
		}

		var widest:Float = 0.0;
		for (line in lineBoxes) {
			var lineWidth:Float = drawnLineWidth(line);
			if (lineWidth > widest) {
				widest = lineWidth;
			}
		}

		return widest;
	}

	private function _resolveBottomVisibleLineIndex(firstVisibleLineIndex:Int):Int {
		if (lineBoxes.length == 0) {
			return 0;
		}

		var clampedFirstVisibleLineIndex:Int = firstVisibleLineIndex;
		if (clampedFirstVisibleLineIndex < 0) {
			clampedFirstVisibleLineIndex = 0;
		} else if (clampedFirstVisibleLineIndex >= lineBoxes.length) {
			clampedFirstVisibleLineIndex = lineBoxes.length - 1;
		}

		var bottomVisibleLineIndex:Int = clampedFirstVisibleLineIndex;
		while (bottomVisibleLineIndex + 1 < lineBoxes.length && _isLineVisibleFrom(clampedFirstVisibleLineIndex, bottomVisibleLineIndex + 1)) {
			bottomVisibleLineIndex++;
		}

		return bottomVisibleLineIndex;
	}

	private function _resolveBottomAlignedFirstLineIndex():Int {
		if (lineBoxes.length <= 1) {
			return 0;
		}

		var firstVisibleLineIndex:Int = lineBoxes.length - 1;
		while (firstVisibleLineIndex > 0 && _isLineVisibleFrom(firstVisibleLineIndex - 1, lineBoxes.length - 1)) {
			firstVisibleLineIndex--;
		}

		return firstVisibleLineIndex;
	}

	private function _isLineVisibleFrom(firstVisibleLineIndex:Int, targetLineIndex:Int):Bool {
		var lineTop:Float = VERTICAL_GUTTER;
		for (i in firstVisibleLineIndex...targetLineIndex + 1) {
			var line:LineBox = lineBoxes[i];
			if (i == targetLineIndex) {
				return lineTop + _getLineContentHeight(line) <= availableHeight + 0.001;
			}

			lineTop += line.height * lineSpacing;
		}

		return false;
	}

	
}
