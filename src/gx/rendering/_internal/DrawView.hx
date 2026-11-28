package gx.rendering._internal;

/** What of the target being drawn into can be drawn on, in its pixels: all of it, or what a clip rectangle leaves. */
@:dox(hide)
final class DrawView
{
	public var left:Float = 0.0;
	public var top:Float = 0.0;
	public var right:Float = 0.0;
	public var bottom:Float = 0.0;
	/** What is being drawn is all in view, so nothing in it has to be looked at to find out. */
	public var allIn:Bool = false;

	public function new() {}

	public inline function setTo(left:Float, top:Float, right:Float, bottom:Float):Void
	{
		this.left = left;
		this.top = top;
		this.right = right;
		this.bottom = bottom;
		allIn = false;
	}
}
