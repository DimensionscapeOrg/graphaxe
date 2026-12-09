package gx.rendering._internal;

import gx.display.DisplayObject;
import gx.math.Matrix;

/** A clip rectangle or a mask that something drawn over the scene at the screen's own resolution is under in the scene. */
@:dox(hide)
final class NativeCut
{
	/** The next one out, or null, and how many there are with this one. */
	public var under:NativeCut;
	public var depth:Int = 0;
	/** What is cut: by its clip rectangle, unless there is a mask. */
	public var object:DisplayObject;
	public var mask:DisplayObject;
	/** Where the object and its parent are, in the scene's target and on the screen. */
	public final world:Matrix = new Matrix();
	public final parent:Matrix = new Matrix();
	public final hostWorld:Matrix = new Matrix();
	public final hostParent:Matrix = new Matrix();
	public var skipOwnTransform:Bool = false;
	/** While it is open on the screen: whether the rectangle cuts anything there, and the view it is in. */
	public var cuts:Bool = false;
	public var outerView:Int = 0;

	public function new() {}

	public function release():Void
	{
		under = null;
		object = null;
		mask = null;
	}
}
