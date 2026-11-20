package gx.rendering;

/**
	What the app is told when its window has no graphics context the renderer can use (on desktop, a graphics driver
	that couldn't make an OpenGL context and no software renderer to fall back on).

	Graphaxe checks once, as the window first starts, before it makes a render device. With `onUnavailable` set, that
	handler is called with the reason and startup stops there: the app may fetch a fallback renderer, explain, and end or
	restart the process. Without one, startup throws a `gx.errors.RenderError` with the reason.

	Set it before the window starts, for instance in the root display object's constructor (the root is made first).
**/
class RenderAvailability
{
	/** Called instead of starting when the window has no usable graphics context; receives a reason for logs. **/
	public static var onUnavailable:Null<String->Void>;
}
