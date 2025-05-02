package gx.text.extensions;

/**
 * A rectangular decoration command emitted by a `TextDecorationContext`.
 */
class TextDecorationRect {
	/** Left edge in field-local coordinates. */
	public var x:Float;
	/** Top edge in field-local coordinates. */
	public var y:Float;
	/** Rectangle width in pixels. */
	public var width:Float;
	/** Rectangle height in pixels. */
	public var height:Float;
	/** ARGB-free RGB color value. */
	public var color:Int;
	/** Alpha multiplier applied when the rectangle is rendered. */
	public var alpha:Float;
	/** Draw layer for the rectangle. */
	public var layer:TextDecorationLayer;

	/** Creates a new rectangle decoration command. */
	public function new(x:Float, y:Float, width:Float, height:Float, color:Int, alpha:Float, layer:TextDecorationLayer) {
		this.x = x;
		this.y = y;
		this.width = width;
		this.height = height;
		this.color = color;
		this.alpha = alpha;
		this.layer = layer;
	}
}
