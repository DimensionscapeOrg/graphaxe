package gx.events;

import gx.display.DisplayObject;

/**
 * Compatibility touch-input facade built on top of the unified pointer processor.
 *
 * Most applications access this through {@link gx.runtime.GraphaxeRuntime.touchProcessor}
 * instead of instantiating it directly.
 */
class TouchProcessor
{
	private var pointerProcessor:PointerProcessor;
	private var touchPointers:Array<Pointer>;
	private var touchesValue:Array<Touch>;

	/** Whether touches that begin inside system gesture margins should be ignored. */
	public var discardSystemGestures(get, set):Bool;

	/** Maximum distance in stage points between taps to count as a multitap. */
	public var multitapDistance(get, set):Float;

	/** Maximum time in seconds between taps to count as a multitap. */
	public var multitapTime(get, set):Float;

	/** Number of touches currently tracked by the processor. */
	public var numCurrentTouches(get, never):Int;

	/** Whether desktop multitouch simulation is enabled. */
	public var simulateMultitouch(get, set):Bool;

	/**
	 * Creates a touch processor wrapper.
	 *
	 * Applications normally use the instance exposed by {@link gx.runtime.GraphaxeRuntime}.
	 *
	 * @param pointerProcessor Backing pointer processor used to track touch pointers.
	 */
	public function new(pointerProcessor:PointerProcessor)
	{
		this.pointerProcessor = pointerProcessor;
		touchPointers = [];
		touchesValue = [];
	}

	/** Cancels all active touches. */
	public function cancel():Void
	{
		if (pointerProcessor != null) pointerProcessor.__cancelTouches();
	}

	/**
	 * Queues a touch sample.
	 *
	 * @param id Stable touch identifier.
	 * @param phase Current touch phase.
	 * @param globalX Touch x-position in stage coordinates.
	 * @param globalY Touch y-position in stage coordinates.
	 * @param pressure Reported pressure, normalized when available.
	 * @param width Reported contact width.
	 * @param height Reported contact height.
	 * @param shiftKey Whether Shift is pressed.
	 * @param ctrlKey Whether Control is pressed.
	 * @param altKey Whether Alt is pressed.
	 * @param commandKey Whether Command or Meta is pressed.
	 * @param cancelled Whether the touch ended through cancellation.
	 */
	public function enqueue(id:Int, phase:TouchPhase, globalX:Float, globalY:Float, pressure:Float = 1.0, width:Float = 1.0, height:Float = 1.0, shiftKey:Bool = false,
			ctrlKey:Bool = false, altKey:Bool = false, commandKey:Bool = false, cancelled:Bool = false):Void
	{
		if (pointerProcessor == null) return;
		pointerProcessor.__enqueueTouch(id, phase, globalX, globalY, pressure, width, height, shiftKey, ctrlKey, altKey, commandKey, cancelled);
	}

	/**
	 * Returns the first touch that matches the supplied filters.
	 *
	 * @param target Target display object to test against. `null` matches all targets.
	 * @param phase Optional phase filter.
	 * @param id Optional specific touch identifier.
	 * @return The first matching touch, or `null`.
	 */
	public function getTouch(target:DisplayObject, ?phase:TouchPhase, id:Int = -1):Touch
	{
		syncTouches();
		for (touch in touchesValue)
		{
			var correctTarget = target == null || touch.targets(target);
			var correctPhase = phase == null || touch.phase == phase;
			if (!correctTarget || !correctPhase) continue;
			if (id < 0 || touch.id == id) return touch;
		}
		return null;
	}

	/**
	 * Collects touches that currently interact with a target.
	 *
	 * @param target Target display object to test against. `null` matches all targets.
	 * @param phase Optional phase filter.
	 * @param out Optional array to append results into.
	 * @return Matching touch snapshots.
	 */
	public function getTouches(target:DisplayObject = null, ?phase:TouchPhase, ?out:Array<Touch>):Array<Touch>
	{
		if (out == null) out = [];
		syncTouches();
		for (touch in touchesValue)
		{
			var correctTarget = target == null || touch.targets(target);
			var correctPhase = phase == null || touch.phase == phase;
			if (correctTarget && correctPhase)
			{
				out.push(touch);
			}
		}
		return out;
	}

	/**
	 * Sets margins used to discard operating-system edge gestures.
	 *
	 * @param topMargin Top gesture exclusion margin in stage points.
	 * @param bottomMargin Bottom gesture exclusion margin in stage points.
	 * @param leftMargin Left gesture exclusion margin in stage points.
	 * @param rightMargin Right gesture exclusion margin in stage points.
	 */
	public function setSystemGestureMargins(topMargin:Float = 10.0, bottomMargin:Float = 10.0, leftMargin:Float = 0.0, rightMargin:Float = 0.0):Void
	{
		if (pointerProcessor != null) pointerProcessor.__setSystemGestureMargins(topMargin, bottomMargin, leftMargin, rightMargin);
	}

	private function syncTouches():Void
	{
		if (pointerProcessor != null) pointerProcessor.__collectTouches(touchPointers);
		else touchPointers.resize(0);
		var nextTouchIndex = 0;

		for (pointer in touchPointers)
		{
			var touch = nextTouchIndex < touchesValue.length ? touchesValue[nextTouchIndex] : new Touch();
			touch.copyFromPointer(pointer);
			if (nextTouchIndex >= touchesValue.length) touchesValue.push(touch);
			else touchesValue[nextTouchIndex] = touch;
			nextTouchIndex++;
		}

		touchesValue.resize(nextTouchIndex);
	}

	private function get_discardSystemGestures():Bool
	{
		return pointerProcessor != null ? pointerProcessor.__getDiscardSystemGestures() : false;
	}

	private function set_discardSystemGestures(value:Bool):Bool
	{
		return pointerProcessor != null ? pointerProcessor.__setDiscardSystemGestures(value) : value;
	}

	private function get_multitapDistance():Float
	{
		return pointerProcessor != null ? pointerProcessor.__getMultitapDistance() : 0.0;
	}

	private function set_multitapDistance(value:Float):Float
	{
		return pointerProcessor != null ? pointerProcessor.__setMultitapDistance(value) : value;
	}

	private function get_multitapTime():Float
	{
		return pointerProcessor != null ? pointerProcessor.__getMultitapTime() : 0.0;
	}

	private function set_multitapTime(value:Float):Float
	{
		return pointerProcessor != null ? pointerProcessor.__setMultitapTime(value) : value;
	}

	private function get_numCurrentTouches():Int
	{
		syncTouches();
		return touchesValue.length;
	}

	private function get_simulateMultitouch():Bool
	{
		return pointerProcessor != null ? pointerProcessor.__getSimulateMultitouch() : false;
	}

	private function set_simulateMultitouch(value:Bool):Bool
	{
		return pointerProcessor != null ? pointerProcessor.__setSimulateMultitouch(value) : value;
	}
}
