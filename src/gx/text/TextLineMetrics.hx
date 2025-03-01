package gx.text;

/**
 * Line metrics returned by `RichTextField.getLineMetrics`.
 */
class TextLineMetrics
{
	/** Ascent above the baseline. */
	public var ascent(default, null):Float;
	/** Descent below the baseline. */
	public var descent(default, null):Float;
	/** Total line height. */
	public var height(default, null):Float;
	/** Extra leading applied after the line. */
	public var leading(default, null):Float;
	/** Visible line width. */
	public var width(default, null):Float;
	/** Local x-position of the line box. */
	public var x(default, null):Float;

	/**
	 * Creates line metrics.
	 *
	 * @param x Local x-position of the line box.
	 * @param width Visible line width.
	 * @param height Total line height.
	 * @param ascent Ascent above the baseline.
	 * @param descent Descent below the baseline.
	 * @param leading Extra leading applied after the line.
	 */
	public function new(x:Float, width:Float, height:Float, ascent:Float, descent:Float, leading:Float)
	{
		this.x = x;
		this.width = width;
		this.height = height;
		this.ascent = ascent;
		this.descent = descent;
		this.leading = leading;
	}
}
