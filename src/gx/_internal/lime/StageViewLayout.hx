package gx._internal.lime;

import gx.utils.ScaleMode;
import gx.utils.StageAlign;

class StageViewLayout
{
	/** The most `ScaleMode.EXPAND` scales the design size up (0: no limit); past it the stage just grows. */
	public static var maxExpandScale:Float = 0;

	public var contentScaleFactor(default, null):Float = 1.0;
	public var renderScaleX(default, null):Float = 1.0;
	public var renderScaleY(default, null):Float = 1.0;
	public var renderX(default, null):Float = 0.0;
	public var renderY(default, null):Float = 0.0;
	public var stageHeight(default, null):Int = 0;
	public var stageScaleX(default, null):Float = 1.0;
	public var stageScaleY(default, null):Float = 1.0;
	public var stageWidth(default, null):Int = 0;
	public var viewHeight(default, null):Float = 0.0;
	public var viewWidth(default, null):Float = 0.0;
	public var viewX(default, null):Float = 0.0;
	public var viewY(default, null):Float = 0.0;
	public var viewportHeight(default, null):Int = 0;
	public var viewportWidth(default, null):Int = 0;
	public var viewportX(default, null):Int = 0;
	public var viewportY(default, null):Int = 0;

	public function new() {}

	public function configure(windowWidth:Float, windowHeight:Float, pixelRatio:Float, baseStageWidth:Int, baseStageHeight:Int, scaleMode:ScaleMode,
			stageAlign:StageAlign):StageViewLayout
	{
		var resolvedWindowWidth = windowWidth > 0.0 ? windowWidth : (baseStageWidth > 0 ? baseStageWidth : 320);
		var resolvedWindowHeight = windowHeight > 0.0 ? windowHeight : (baseStageHeight > 0 ? baseStageHeight : 480);
		var resolvedPixelRatio = pixelRatio > 0.0 ? pixelRatio : 1.0;
		var resolvedBaseStageWidth = baseStageWidth > 0 ? baseStageWidth : 320;
		var resolvedBaseStageHeight = baseStageHeight > 0 ? baseStageHeight : 480;
		var resolvedScaleMode = ScaleMode.isValid(scaleMode) ? scaleMode : ScaleMode.NO_SCALE;
		var resolvedStageAlign = StageAlign.isValid(stageAlign) ? stageAlign : StageAlign.TOP_LEFT;

		stageWidth = resolvedBaseStageWidth;
		stageHeight = resolvedBaseStageHeight;
		stageScaleX = 1.0;
		stageScaleY = 1.0;
		viewX = 0.0;
		viewY = 0.0;
		viewWidth = resolvedWindowWidth;
		viewHeight = resolvedWindowHeight;

		switch (resolvedScaleMode)
		{
			case NO_SCALE:
				stageWidth = Std.int(Math.max(1, Math.round(resolvedWindowWidth)));
				stageHeight = Std.int(Math.max(1, Math.round(resolvedWindowHeight)));
				viewWidth = stageWidth;
				viewHeight = stageHeight;

			case EXACT_FIT:
				stageScaleX = resolvedWindowWidth / resolvedBaseStageWidth;
				stageScaleY = resolvedWindowHeight / resolvedBaseStageHeight;
				viewWidth = resolvedWindowWidth;
				viewHeight = resolvedWindowHeight;

			case NO_BORDER:
				var borderlessScale = Math.max(resolvedWindowWidth / resolvedBaseStageWidth, resolvedWindowHeight / resolvedBaseStageHeight);
				stageScaleX = borderlessScale;
				stageScaleY = borderlessScale;
				viewWidth = resolvedBaseStageWidth * borderlessScale;
				viewHeight = resolvedBaseStageHeight * borderlessScale;
				viewX = resolveAlignedX(resolvedWindowWidth, viewWidth, resolvedStageAlign);
				viewY = resolveAlignedY(resolvedWindowHeight, viewHeight, resolvedStageAlign);

			case EXPAND:
				var expandScale = Math.min(resolvedWindowWidth / resolvedBaseStageWidth, resolvedWindowHeight / resolvedBaseStageHeight);
				if (maxExpandScale > 0 && expandScale > maxExpandScale) expandScale = maxExpandScale;
				stageScaleX = expandScale;
				stageScaleY = expandScale;
				// The design size fits; the stage takes the rest of the window along its longer side
				stageWidth = Std.int(Math.max(resolvedBaseStageWidth, Math.round(resolvedWindowWidth / expandScale)));
				stageHeight = Std.int(Math.max(resolvedBaseStageHeight, Math.round(resolvedWindowHeight / expandScale)));
				viewWidth = stageWidth * expandScale;
				viewHeight = stageHeight * expandScale;
				viewX = resolveAlignedX(resolvedWindowWidth, viewWidth, resolvedStageAlign);
				viewY = resolveAlignedY(resolvedWindowHeight, viewHeight, resolvedStageAlign);

			case SHOW_ALL:
				var fittedScale = Math.min(resolvedWindowWidth / resolvedBaseStageWidth, resolvedWindowHeight / resolvedBaseStageHeight);
				stageScaleX = fittedScale;
				stageScaleY = fittedScale;
				viewWidth = resolvedBaseStageWidth * fittedScale;
				viewHeight = resolvedBaseStageHeight * fittedScale;
				viewX = resolveAlignedX(resolvedWindowWidth, viewWidth, resolvedStageAlign);
				viewY = resolveAlignedY(resolvedWindowHeight, viewHeight, resolvedStageAlign);

			default:
				var fallbackScale = Math.min(resolvedWindowWidth / resolvedBaseStageWidth, resolvedWindowHeight / resolvedBaseStageHeight);
				stageScaleX = fallbackScale;
				stageScaleY = fallbackScale;
				viewWidth = resolvedBaseStageWidth * fallbackScale;
				viewHeight = resolvedBaseStageHeight * fallbackScale;
				viewX = resolveAlignedX(resolvedWindowWidth, viewWidth, resolvedStageAlign);
				viewY = resolveAlignedY(resolvedWindowHeight, viewHeight, resolvedStageAlign);
		}

		renderScaleX = stageScaleX * resolvedPixelRatio;
		renderScaleY = stageScaleY * resolvedPixelRatio;
		renderX = viewX * resolvedPixelRatio;
		renderY = viewY * resolvedPixelRatio;
		viewportX = 0;
		viewportY = 0;
		viewportWidth = Std.int(Math.max(1, Math.round(resolvedWindowWidth * resolvedPixelRatio)));
		viewportHeight = Std.int(Math.max(1, Math.round(resolvedWindowHeight * resolvedPixelRatio)));
		contentScaleFactor = Math.min(Math.abs(renderScaleX), Math.abs(renderScaleY));
		if (contentScaleFactor <= 0.0) contentScaleFactor = resolvedPixelRatio;
		return this;
	}

	private static inline function resolveAlignedX(availableWidth:Float, contentWidth:Float, align:StageAlign):Float
	{
		var extra = availableWidth - contentWidth;
		return switch (align)
		{
			case StageAlign.TOP, StageAlign.CENTER, StageAlign.BOTTOM:
				extra * 0.5;
			case StageAlign.TOP_RIGHT, StageAlign.RIGHT, StageAlign.BOTTOM_RIGHT:
				extra;
			default:
				0.0;
		};
	}

	private static inline function resolveAlignedY(availableHeight:Float, contentHeight:Float, align:StageAlign):Float
	{
		var extra = availableHeight - contentHeight;
		return switch (align)
		{
			case StageAlign.LEFT, StageAlign.CENTER, StageAlign.RIGHT:
				extra * 0.5;
			case StageAlign.BOTTOM_LEFT, StageAlign.BOTTOM, StageAlign.BOTTOM_RIGHT:
				extra;
			default:
				0.0;
		};
	}
}
