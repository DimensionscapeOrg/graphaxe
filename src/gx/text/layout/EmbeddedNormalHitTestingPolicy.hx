package gx.text.layout;

import gx.text.RichTextFormat;

private class EmbeddedBoundaryRuleDecision {
	public var boundaryX:Float;
	public var ruleId:String;

	public function new(boundaryX:Float, ruleId:String) {
		this.boundaryX = boundaryX;
		this.ruleId = ruleId;
	}
}

private class EmbeddedRunBoundaryDecision {
	public var size:Int;
	public var rawWidth:Float;
	public var slotClass:String;
	public var baseBoundaryX:Float;
	public var finalBoundaryX:Float;
	public var overrideStages:Array<String>;

	public function new(size:Int, rawWidth:Float, slotClass:String, baseBoundaryX:Float, finalBoundaryX:Float, overrideStages:Array<String>) {
		this.size = size;
		this.rawWidth = rawWidth;
		this.slotClass = slotClass;
		this.baseBoundaryX = baseBoundaryX;
		this.finalBoundaryX = finalBoundaryX;
		this.overrideStages = overrideStages;
	}
}

/**
 * Isolated AIR-parity hit-testing policy for embedded NORMAL text that uses
 * compiled font metrics. The surrounding layout code only supplies geometry and
 * context; this module owns the tiny-text regime rules.
 */
final class EmbeddedNormalHitTestingPolicy {
	public static inline var ENABLE_SMALL_HIT_COMPENSATION:Bool = true;
	private static inline var TWIPS_PER_PIXEL:Float = 20.0;
	private static inline var TRAILING_TAIL_TWIPS:Int = 19;
	private static inline var START_HANDOFF_MAX_TWIPS:Int = 21;
	private static inline var RIGHT_EDGE_EXACT_CASCADE_MAX_TWIPS:Int = 19;
	private static inline var RIGHT_EDGE_WHITESPACE_CASCADE_MAX_TWIPS:Int = 20;
	private static inline var RIGHT_EDGE_PIPE_TO_SPACE_CASCADE_MAX_TWIPS:Int = 16;
	private static inline var RIGHT_EDGE_TINY_DIVIDER_MAX_TWIPS:Int = 17;
	private static inline var RIGHT_EDGE_L_TO_DIVIDER_CASCADE_MAX_TWIPS:Int = 16;
	private static inline var RIGHT_EDGE_L_TO_DIVIDER_CURRENT_MAX_TWIPS:Int = 22;

	public static inline function getHeuristicBoundaryX(startX:Float, endX:Float):Float {
		var width:Float = endX - startX;
		if (width <= 0.0) {
			return endX;
		}

		return endX - (width * 0.1);
	}

	public static inline function shouldUseRunBoundary(metricsModel:LayoutMetricsModel, format:RichTextFormat, currentChar:String, rawWidth:Float, layoutWidth:Float):Bool {
		if (!ENABLE_SMALL_HIT_COMPENSATION) {
			return false;
		}

		if (metricsModel != LayoutMetricsModel.COMPILED_ASSET_NORMAL) {
			return false;
		}

		if (format == null || format.__resolvedSize > 11) {
			return false;
		}

		if (layoutWidth <= 0.0) {
			return false;
		}

		if (!_isSmallHitCompensationChar(currentChar)) {
			return false;
		}

		return rawWidth > 0.0;
	}

	public static inline function resolveRunBoundaryX(startX:Float, endX:Float, rawStart:Float, rawEnd:Float, format:RichTextFormat, currentChar:String, previousChar:String,
		nextChar:String):Float {
		return describeRunBoundaryDecision(startX, endX, rawStart, rawEnd, format, currentChar, previousChar, nextChar).finalBoundaryX;
	}

	public static function describeRunBoundaryDecision(startX:Float, endX:Float, rawStart:Float, rawEnd:Float, format:RichTextFormat, currentChar:String, previousChar:String,
		nextChar:String):EmbeddedRunBoundaryDecision {
		var rawWidth:Float = rawEnd - rawStart;
		var boundary:Float = _clampBoundaryX((startX + endX) * 0.5, startX, endX);
		var stages:Array<String> = [];
		var slotClass:String = _classifySlotClass(currentChar);
		if (format == null) {
			return new EmbeddedRunBoundaryDecision(0, rawWidth, slotClass, boundary, boundary, stages);
		}

		if (!ENABLE_SMALL_HIT_COMPENSATION) {
			return new EmbeddedRunBoundaryDecision(format.__resolvedSize, rawWidth, slotClass, boundary, boundary, stages);
		}

		var size:Int = format.__resolvedSize;
		var baseDecision:EmbeddedBoundaryRuleDecision = _describeSlotTailBoundaryDecision(size, currentChar, startX, endX);
		var baseBoundaryX:Float = baseDecision.boundaryX;
		boundary = baseBoundaryX;
		stages.push(baseDecision.ruleId);

		var seamDecision:Null<EmbeddedBoundaryRuleDecision> = _getRunLocalSeamBoundaryDecision(size, currentChar, previousChar, nextChar, startX, endX);
		if (seamDecision != null) {
			boundary = seamDecision.boundaryX;
			stages.push(seamDecision.ruleId);
		}
		return new EmbeddedRunBoundaryDecision(size, rawWidth, slotClass, _clampBoundaryX(baseBoundaryX, startX, endX), boundary, stages);
	}

	public static inline function getCrossRunWhitespaceHandoffBoundaryX(size:Int, currentChar:String, nextChar:String, startX:Float, endX:Float):Null<Float> {
		var decision:Null<EmbeddedBoundaryRuleDecision> = describeCrossRunWhitespaceHandoffBoundary(size, currentChar, nextChar, startX, endX);
		return decision != null ? decision.boundaryX : null;
	}

	public static inline function describeCrossRunWhitespaceHandoffBoundary(size:Int, currentChar:String, nextChar:String, startX:Float,
		endX:Float):Null<EmbeddedBoundaryRuleDecision> {
		return null;
	}

	public static inline function getWhitespaceFlankedDividerBoundaryX(size:Int, previousChar:String, currentChar:String, nextChar:String, startX:Float, endX:Float):Null<Float> {
		var decision:Null<EmbeddedBoundaryRuleDecision> = describeWhitespaceFlankedDividerBoundary(size, previousChar, currentChar, nextChar, startX, endX);
		return decision != null ? decision.boundaryX : null;
	}

	public static inline function describeWhitespaceFlankedDividerBoundary(size:Int, previousChar:String, currentChar:String, nextChar:String, startX:Float,
		endX:Float):Null<EmbeddedBoundaryRuleDecision> {
		return null;
	}

	public static inline function getLineEndBoundaryOverrideX(size:Int, charValue:String, startX:Float, endX:Float):Null<Float> {
		var decision:Null<EmbeddedBoundaryRuleDecision> = describeLineEndBoundaryOverride(size, charValue, startX, endX);
		return decision != null ? decision.boundaryX : null;
	}

	public static inline function describeLineEndBoundaryOverride(size:Int, charValue:String, startX:Float, endX:Float):Null<EmbeddedBoundaryRuleDecision> {
		return null;
	}

	public static inline function isWhitespaceChar(charValue:String):Bool {
		return charValue == " " || charValue == "\t";
	}

	public static function shouldCascadeRightEdgeHandoff(size:Int, currentChar:String, currentSlotWidth:Float, nextChar:String, nextNextChar:String, nextSlotWidth:Float,
		probeX:Float, slotEndX:Float):Bool {
		if (!ENABLE_SMALL_HIT_COMPENSATION || size != 4) {
			return false;
		}

		var nextSlotWidthTwips:Int = _toTwips(nextSlotWidth);
		if (slotEndX - probeX <= 0.005) {
			if (currentChar == "|") {
				var currentSlotWidthTwips:Int = _toTwips(currentSlotWidth);
				return isWhitespaceChar(nextChar)
					&& (nextSlotWidthTwips <= RIGHT_EDGE_PIPE_TO_SPACE_CASCADE_MAX_TWIPS
						|| (nextNextChar == "|" && currentSlotWidthTwips <= RIGHT_EDGE_TINY_DIVIDER_MAX_TWIPS
							&& nextSlotWidthTwips <= RIGHT_EDGE_EXACT_CASCADE_MAX_TWIPS));
			}

			return nextChar != "1" && nextSlotWidthTwips <= RIGHT_EDGE_EXACT_CASCADE_MAX_TWIPS;
		}

		var rightInset:Float = currentSlotWidth > 1.0 ? Math.min(currentSlotWidth * 0.1, 0.5) : 0.0;
		if (probeX < (slotEndX - rightInset - 0.005)) {
			return false;
		}

		if (currentChar == "|" && isWhitespaceChar(nextChar)) {
			return nextSlotWidthTwips <= RIGHT_EDGE_PIPE_TO_SPACE_CASCADE_MAX_TWIPS;
		}

		if (currentChar == "l" && nextChar == "|" && nextSlotWidthTwips <= RIGHT_EDGE_L_TO_DIVIDER_CASCADE_MAX_TWIPS) {
			return _toTwips(currentSlotWidth) <= RIGHT_EDGE_L_TO_DIVIDER_CURRENT_MAX_TWIPS;
		}

		return false;
	}

	private static inline function _describeSlotTailBoundaryDecision(size:Int, currentChar:String, startX:Float, endX:Float):EmbeddedBoundaryRuleDecision {
		var slotWidthTwips:Int = _toTwips(endX - startX);
		var boundaryOffsetTwips:Int = _getBoundaryOffsetTwips(size, currentChar, slotWidthTwips);
		if (boundaryOffsetTwips <= 0) {
			return new EmbeddedBoundaryRuleDecision(startX, "slot-start-handoff");
		}

		return new EmbeddedBoundaryRuleDecision(_clampBoundaryX(startX + (boundaryOffsetTwips / TWIPS_PER_PIXEL), startX, endX),
			'slot-tail-${slotWidthTwips - boundaryOffsetTwips}tw');
	}

	private static inline function _getBoundaryOffsetTwips(size:Int, currentChar:String, slotWidthTwips:Int):Int {
		if (size > 11) {
			return slotWidthTwips;
		}

		if (currentChar != "1" && slotWidthTwips <= START_HANDOFF_MAX_TWIPS) {
			return 0;
		}

		var boundaryOffsetTwips:Int = slotWidthTwips - TRAILING_TAIL_TWIPS;
		return boundaryOffsetTwips > 0 ? boundaryOffsetTwips : 0;
	}

	private static inline function _getRunLocalSeamBoundaryDecision(size:Int, currentChar:String, previousChar:String, nextChar:String, startX:Float,
		endX:Float):Null<EmbeddedBoundaryRuleDecision> {
		var dividerBoundary:Null<EmbeddedBoundaryRuleDecision> = _getDividerRunLocalSeamBoundaryDecision(size, currentChar, previousChar, nextChar, startX, endX);
		if (dividerBoundary != null) {
			return dividerBoundary;
		}

		return _getThinWhitespaceRunLocalSeamBoundaryDecision(size, currentChar, nextChar, startX, endX);
	}

	private static inline function _getDividerRunLocalSeamBoundaryDecision(size:Int, currentChar:String, previousChar:String, nextChar:String, startX:Float,
		endX:Float):Null<EmbeddedBoundaryRuleDecision> {
		if (size == 6 && currentChar == "|" && isWhitespaceChar(nextChar)) {
			if (previousChar == "" || isWhitespaceChar(previousChar)) {
				return new EmbeddedBoundaryRuleDecision(startX + ((endX - startX) * 0.2), "run-local-divider-leading-whitespace");
			}

			return new EmbeddedBoundaryRuleDecision(Math.floor((((startX + endX) * 0.5) + 1e-6)), "run-local-divider-whitespace");
		}

		return null;
	}

	private static inline function _getThinWhitespaceRunLocalSeamBoundaryDecision(size:Int, currentChar:String, nextChar:String, startX:Float,
		endX:Float):Null<EmbeddedBoundaryRuleDecision> {
		return null;
	}

	private static inline function _toTwips(value:Float):Int {
		return Std.int(Math.round(value * TWIPS_PER_PIXEL));
	}

	private static inline function _isSmallHitCompensationChar(currentChar:String):Bool {
		return isWhitespaceChar(currentChar) || currentChar == "i" || currentChar == "l" || currentChar == "|" || currentChar == "1";
	}

	private static inline function _clampBoundaryX(boundary:Float, startX:Float, endX:Float):Float {
		if (boundary < startX) {
			return startX;
		}

		if (boundary > endX) {
			return endX;
		}

		return boundary;
	}

	private static inline function _classifySlotClass(currentChar:String):String {
		if (isWhitespaceChar(currentChar)) {
			return "whitespace";
		}
		if (currentChar == "|") {
			return "divider";
		}
		return "thin-visible";
	}
}
