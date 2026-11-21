package gx.events;

import gx.display.DisplayObject;
import gx.math.Point;

/**
 * Snapshot of one active pointer tracked by Graphaxe.
 */
class Pointer
{
	/** Mouse button index associated with the pointer, or `-1` when not applicable. */
	public var button(default, null):Int;
	/** Whether the pointer ended through cancellation instead of a normal release. */
	public var cancelled(get, set):Bool;
	/** Host device type that produced the pointer. */
	public var deviceType(default, null):PointerDeviceType;
	/** Elapsed time in seconds since the pointer most recently began. */
	public var duration(get, never):Float;
	/** Current x-position in stage coordinates. */
	public var globalX(get, set):Float;
	/** Current y-position in stage coordinates. */
	public var globalY(get, set):Float;
	/** Reported contact height, when available. */
	public var height(default, null):Float;
	/** Stable pointer identifier. */
	public var id(default, null):Int;
	/** Current pointer phase. */
	public var phase(get, set):PointerPhase;
	/** Reported pressure, normalized when available. */
	public var pressure(default, null):Float;
	/** Previous x-position in stage coordinates. */
	public var previousGlobalX(get, never):Float;
	/** Previous y-position in stage coordinates. */
	public var previousGlobalY(get, never):Float;
	/** X-position where the current interaction began. */
	public var startGlobalX(get, never):Float;
	/** Y-position where the current interaction began. */
	public var startGlobalY(get, never):Float;
	/** Current topmost interactive display object targeted by the pointer. */
	public var target(get, set):DisplayObject;
	/** Timestamp in seconds relative to the active pointer processor. */
	public var timestamp(get, set):Float;
	/** Consecutive presses within the pointer processor's multi-tap time and distance. Available on BEGAN. */
	public var tapCount(get, never):Int;
	/** Pen tilt along the stage x-axis in degrees from upright. Null when unavailable. */
	public var tiltX(default, null):Null<Float>;
	/** Pen tilt along the stage y-axis in degrees from upright. Null when unavailable. */
	public var tiltY(default, null):Null<Float>;
	/** Reported contact width, when available. */
	public var width(default, null):Float;

	private var bubbleChain:Array<EventDispatcher>;
	private var cancelledValue:Bool = false;
	private var currentGlobalX:Float = Math.NaN;
	private var currentGlobalY:Float = Math.NaN;
	private var currentPhase:PointerPhase = PointerPhase.HOVER;
	private var currentTarget:DisplayObject = null;
	private var currentTimestamp:Float = -1.0;
	private var previousX:Float = Math.NaN;
	private var previousY:Float = Math.NaN;
	private var startTimestamp:Float = -1.0;
	private var startX:Float = Math.NaN;
	private var startY:Float = Math.NaN;
	private var tapCountValue:Int = 0;

	/**
	 * Creates a pointer snapshot container.
	 *
	 * @param id Stable pointer identifier.
	 * @param deviceType Device type that produced the pointer.
	 */
	public function new(id:Int, deviceType:PointerDeviceType = PointerDeviceType.UNKNOWN)
	{
		this.id = id;
		this.deviceType = deviceType;
		button = -1;
		pressure = 1.0;
		width = 1.0;
		height = 1.0;
		cancelledValue = false;
		bubbleChain = [];
	}

	/**
	 * Creates a detached copy of the pointer snapshot.
	 *
	 * @return Cloned pointer data.
	 */
	public function clone():Pointer
	{
		var clone = new Pointer(id, deviceType);
		clone.button = button;
		clone.cancelledValue = cancelledValue;
		clone.currentGlobalX = currentGlobalX;
		clone.currentGlobalY = currentGlobalY;
		clone.currentPhase = currentPhase;
		clone.currentTimestamp = currentTimestamp;
		clone.height = height;
		clone.pressure = pressure;
		clone.previousX = previousX;
		clone.previousY = previousY;
		clone.startTimestamp = startTimestamp;
		clone.startX = startX;
		clone.startY = startY;
		clone.tapCountValue = tapCountValue;
		clone.tiltX = tiltX;
		clone.tiltY = tiltY;
		clone.target = currentTarget;
		clone.width = width;
		return clone;
	}

	/**
	 * Resolves the current pointer location in a display object's local coordinate space.
	 *
	 * @param space Target coordinate space, or `null` for stage coordinates.
	 * @param out Optional point to reuse.
	 * @return Pointer location in the requested space.
	 */
	public function getLocation(space:DisplayObject, ?out:Point):Point
	{
		if (out == null) out = new Point();
		if (space == null) return out.setTo(currentGlobalX, currentGlobalY);
		return space.globalToLocal(currentGlobalX, currentGlobalY, out);
	}

	/**
	 * Resolves the previous pointer location in a display object's local coordinate space.
	 *
	 * @param space Target coordinate space, or `null` for stage coordinates.
	 * @param out Optional point to reuse.
	 * @return Previous pointer location in the requested space.
	 */
	public function getPreviousLocation(space:DisplayObject, ?out:Point):Point
	{
		if (out == null) out = new Point();
		if (space == null) return out.setTo(previousX, previousY);
		return space.globalToLocal(previousX, previousY, out);
	}

	/**
	 * Resolves the interaction-start location in a display object's local coordinate space.
	 *
	 * @param space Target coordinate space, or `null` for stage coordinates.
	 * @param out Optional point to reuse.
	 * @return Interaction-start location in the requested space.
	 */
	public function getStartLocation(space:DisplayObject, ?out:Point):Point
	{
		if (out == null) out = new Point();
		if (space == null) return out.setTo(startX, startY);
		return space.globalToLocal(startX, startY, out);
	}

	/**
	 * Measures movement since the previous pointer sample.
	 *
	 * @param space Target coordinate space, or `null` for stage coordinates.
	 * @param out Optional point to reuse.
	 * @return Movement delta since the previous sample.
	 */
	public function getMovement(space:DisplayObject, ?out:Point):Point
	{
		return getMovementBetween(previousX, previousY, currentGlobalX, currentGlobalY, space, out);
	}

	/**
	 * Measures movement since the current interaction began.
	 *
	 * @param space Target coordinate space, or `null` for stage coordinates.
	 * @param out Optional point to reuse.
	 * @return Movement delta since the current begin point.
	 */
	public function getMovementSinceStart(space:DisplayObject, ?out:Point):Point
	{
		return getMovementBetween(startX, startY, currentGlobalX, currentGlobalY, space, out);
	}

	/**
	 * Checks whether the pointer target is a candidate or one of its descendants.
	 *
	 * @param target Candidate display object.
	 * @return `true` when the pointer currently targets the candidate's branch.
	 */
	public function targets(target:DisplayObject):Bool
	{
		if (target == null) return false;
		if (currentTarget == target) return true;

		var index = bubbleChain.length - 1;
		while (index >= 0)
		{
			if (bubbleChain[index] == target) return true;
			index--;
		}

		return false;
	}

	@:allow(gx.events.PointerProcessor)
	private function update(timestamp:Float, phase:PointerPhase, globalX:Float, globalY:Float, pressure:Float = 1.0, width:Float = 1.0, height:Float = 1.0,
			button:Int = -1, deviceType:PointerDeviceType = PointerDeviceType.UNKNOWN, ?tiltX:Float, ?tiltY:Float):Void
	{
		this.pressure = pressure;
		this.width = width;
		this.height = height;
		this.button = button;
		this.tiltX = tiltX;
		this.tiltY = tiltY;
		if (deviceType != PointerDeviceType.UNKNOWN) this.deviceType = deviceType;
		this.timestamp = timestamp;
		this.globalX = globalX;
		this.globalY = globalY;
		this.phase = phase;
	}

	@:allow(gx.events.PointerProcessor)
	private function dispatchEvent(event:PointerEvent):Void
	{
		if (currentTarget != null) event.dispatch(bubbleChain);
	}

	@:allow(gx.events.PointerProcessor)
	private function copyBubbleChainTo(out:Array<EventDispatcher>):Array<EventDispatcher>
	{
		out.resize(bubbleChain.length);
		for (index in 0...bubbleChain.length)
		{
			out[index] = bubbleChain[index];
		}
		return out;
	}

	private function getMovementBetween(startX:Float, startY:Float, endX:Float, endY:Float, space:DisplayObject, ?out:Point):Point
	{
		if (out == null) out = new Point();
		if (space == null) return out.setTo(endX - startX, endY - startY);

		var startPoint = space.globalToLocal(startX, startY);
		var endPoint = space.globalToLocal(endX, endY);
		return out.setTo(endPoint.x - startPoint.x, endPoint.y - startPoint.y);
	}

	private function updateBubbleChain():Void
	{
		bubbleChain.resize(0);
		if (currentTarget == null) return;

		var element:DisplayObject = currentTarget;
		while (element != null)
		{
			bubbleChain.push(element);
			element = element.parent;
		}
	}

	private function get_duration():Float
	{
		if (currentTimestamp < 0.0 || startTimestamp < 0.0 || startTimestamp > currentTimestamp) return -1.0;
		return currentTimestamp - startTimestamp;
	}

	private function get_globalX():Float
	{
		return currentGlobalX;
	}

	private function set_globalX(value:Float):Float
	{
		if (currentGlobalX != currentGlobalX) previousX = startX = value;
		else previousX = currentGlobalX;
		currentGlobalX = value;
		return value;
	}

	private function get_globalY():Float
	{
		return currentGlobalY;
	}

	private function set_globalY(value:Float):Float
	{
		if (currentGlobalY != currentGlobalY) previousY = startY = value;
		else previousY = currentGlobalY;
		currentGlobalY = value;
		return value;
	}

	private function get_phase():PointerPhase
	{
		return currentPhase;
	}

	private function set_phase(value:PointerPhase):PointerPhase
	{
		currentPhase = value;
		if (value == PointerPhase.BEGAN)
		{
			startX = currentGlobalX;
			startY = currentGlobalY;
			startTimestamp = currentTimestamp;
			cancelledValue = false;
		}
		return value;
	}

	private function get_previousGlobalX():Float
	{
		return previousX;
	}

	private function get_previousGlobalY():Float
	{
		return previousY;
	}

	private function get_startGlobalX():Float
	{
		return startX;
	}

	private function get_startGlobalY():Float
	{
		return startY;
	}

	@:allow(gx.events.PointerProcessor)
	@:allow(gx.events.Touch)
	private inline function __getTapCount():Int
	{
		return tapCountValue;
	}
	private inline function get_tapCount():Int return tapCountValue;

	@:allow(gx.events.PointerProcessor)
	private inline function __setTapCount(value:Int):Int
	{
		tapCountValue = value;
		return value;
	}

	private function get_target():DisplayObject
	{
		return currentTarget;
	}

	private function set_target(value:DisplayObject):DisplayObject
	{
		if (currentTarget != value)
		{
			currentTarget = value;
			updateBubbleChain();
		}
		return value;
	}

	private function get_timestamp():Float
	{
		return currentTimestamp;
	}

	private function set_timestamp(value:Float):Float
	{
		if (startTimestamp < 0.0) startTimestamp = value;
		currentTimestamp = value;
		return value;
	}

	private function set_cancelled(value:Bool):Bool
	{
		cancelledValue = value;
		return value;
	}

	private function get_cancelled():Bool
	{
		return cancelledValue;
	}
}
