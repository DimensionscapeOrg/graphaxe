package gx.events;

/**
 * Lightweight event dispatcher used throughout Graphaxe.
 */
class EventDispatcher extends EventEmitter
{
	@:allow(gx.events.PointerEvent)
	@:allow(gx.events.TouchEvent)
	private var inputDispatchMark:Int = 0;

	/** Creates an empty event dispatcher. */
	public function new()
	{
		super();
		inputDispatchMark = 0;
	}

	@:allow(gx.runtime.Window)
	private function __initEventDispatcher():Void
	{
		__initEventEmitter();
		inputDispatchMark = 0;
	}

	@:allow(gx.display.DisplayObject)
	@:allow(gx.events.MouseEvent)
	@:allow(gx.events.PointerEvent)
	@:allow(gx.events.TouchEvent)
	private function __invokeEvent(event:Event):Bool
	{
		return __dispatchLocalEvent(event);
	}
}
