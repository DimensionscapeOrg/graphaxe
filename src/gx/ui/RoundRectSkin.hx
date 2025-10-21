package gx.ui;

import gx.display.Canvas;
import gx.utils.Color;

/**
 * Simple rounded rectangle skin used by the default theme.
 */
class RoundRectSkin extends Canvas implements IControlSkin
{
	/** Alpha applied to the optional border. */
	public var borderAlpha(get, set):Float;
	/** Border color, or `null` to disable the border. */
	public var borderColor(get, set):Null<Color>;
	/** Border thickness in local pixels. */
	public var borderThickness(get, set):Float;
	/** Corner radius in local pixels. */
	public var cornerRadius(get, set):Float;
	/** Alpha applied to the fill. */
	public var fillAlpha(get, set):Float;
	/** Fill color of the rounded rectangle. */
	public var fillColor(get, set):Color;

	private var borderAlphaValue:Float = 1.0;
	private var borderColorValue:Null<Color> = null;
	private var borderThicknessValue:Float = 0.0;
	private var cornerRadiusValue:Float = 8.0;
	private var fillAlphaValue:Float = 1.0;
	private var fillColorValue:Color = Color.WHITE;
	private var heightValue:Float = 32.0;
	private var widthValue:Float = 80.0;

	/**
	 * Creates a new rounded rectangle skin.
	 *
	 * @param width Initial width.
	 * @param height Initial height.
	 * @param fillColor Initial fill color.
	 * @param fillAlpha Initial fill alpha.
	 * @param cornerRadius Initial corner radius in pixels.
	 */
	public function new(width:Float = 80.0, height:Float = 32.0, fillColor:Color = Color.WHITE, fillAlpha:Float = 1.0, cornerRadius:Float = 8.0)
	{
		super();
		widthValue = width;
		heightValue = height;
		fillColorValue = fillColor;
		fillAlphaValue = fillAlpha;
		cornerRadiusValue = cornerRadius;
		interactive = false;
		redraw();
	}

	/** @inheritDoc */
	public function setSize(width:Float, height:Float):Void
	{
		if (widthValue == width && heightValue == height) return;
		widthValue = width;
		heightValue = height;
		redraw();
	}

	private function redraw():Void
	{
		var inset = borderColorValue != null && borderThicknessValue > 0.0 && borderAlphaValue > 0.0 ? borderThicknessValue * 0.5 : 0.0;
		var drawWidth = Math.max(0.0, widthValue - inset * 2.0);
		var drawHeight = Math.max(0.0, heightValue - inset * 2.0);
		var drawRadius = Math.max(0.0, cornerRadiusValue - inset);

		graphics.clear();
		if (borderColorValue != null && borderThicknessValue > 0.0 && borderAlphaValue > 0.0)
		{
			graphics.lineStyle(borderThicknessValue, borderColorValue, borderAlphaValue);
		}
		else
		{
			graphics.clearStroke();
		}
		graphics.beginFill(fillColorValue, fillAlphaValue);
		// Keep the stroke inside the declared frame so atlas captures match the skin's logical size.
		graphics.drawRoundRect(inset, inset, drawWidth, drawHeight, drawRadius * 2.0, drawRadius * 2.0);
		graphics.endFill();
		sync();
	}

	private function get_fillColor():Color
	{
		return fillColorValue;
	}

	private function set_fillColor(value:Color):Color
	{
		if (fillColorValue == value) return value;
		fillColorValue = value;
		redraw();
		return value;
	}

	private function get_fillAlpha():Float
	{
		return fillAlphaValue;
	}

	private function set_fillAlpha(value:Float):Float
	{
		if (fillAlphaValue == value) return value;
		fillAlphaValue = value;
		redraw();
		return value;
	}

	private function get_cornerRadius():Float
	{
		return cornerRadiusValue;
	}

	private function set_cornerRadius(value:Float):Float
	{
		if (cornerRadiusValue == value) return value;
		cornerRadiusValue = value;
		redraw();
		return value;
	}

	private function get_borderThickness():Float
	{
		return borderThicknessValue;
	}

	private function set_borderThickness(value:Float):Float
	{
		if (borderThicknessValue == value) return value;
		borderThicknessValue = value;
		redraw();
		return value;
	}

	private function get_borderColor():Null<Color>
	{
		return borderColorValue;
	}

	private function set_borderColor(value:Null<Color>):Null<Color>
	{
		if (borderColorValue == value) return value;
		borderColorValue = value;
		redraw();
		return value;
	}

	private function get_borderAlpha():Float
	{
		return borderAlphaValue;
	}

	private function set_borderAlpha(value:Float):Float
	{
		if (borderAlphaValue == value) return value;
		borderAlphaValue = value;
		redraw();
		return value;
	}
}
