package gx.events;

import gx.display.DisplayObject;
import gx.math.Point;

/**
 * Compatibility touch snapshot derived from the unified pointer system.
 */
class Touch
{
	/** Whether the touch ended through cancellation instead of a normal release. */
	public var cancelled(default, null):Bool = false;

	/** Elapsed time in seconds since the touch began. */
	public var duration(default, null):Float = -1.0;

	/** Current x-position in stage coordinates. */
	public var globalX(default, null):Float = Math.NaN;

	/** Current y-position in stage coordinates. */
	public var globalY(default, null):Float = Math.NaN;

	/** Reported contact height, when available. */
	public var height(default, null):Float = 1.0;

	/** Stable touch identifier. */
	public var id(default, null):Int = -1;

	/** Current touch phase. */
	public var phase(default, null):TouchPhase = TouchPhase.HOVER;

	/** Reported pressure, normalized when available. */
	public var pressure(default, null):Float = 1.0;

	/** Previous x-position in stage coordinates. */
	public var previousGlobalX(default, null):Float = Math.NaN;

	/** Previous y-position in stage coordinates. */
	public var previousGlobalY(default, null):Float = Math.NaN;

	/** X-position where the touch began. */
	public var startGlobalX(default, null):Float = Math.NaN;

	/** Y-position where the touch began. */
	public var startGlobalY(default, null):Float = Math.NaN;

	/** Multitap count resolved by the pointer processor. */
	public var tapCount(default, null):Int = 0;

	/** Current topmost interactive display object targeted by the touch. */
	public var target(default, null):DisplayObject = null;

	/** Timestamp in seconds relative to the active pointer processor. */
	public var timestamp(default, null):Float = -1.0;

	/** Reported contact width, when available. */
	public var width(default, null):Float = 1.0;

	/** Creates an empty touch snapshot container. */
	public function new() {}

	/**
	 * Creates a detached copy of the touch snapshot.
	 *
	 * @return Cloned touch data.
	 */
	public function clone():Touch
	{
		var clone = new Touch();
		clone.cancelled = cancelled;
		clone.duration = duration;
		clone.globalX = globalX;
		clone.globalY = globalY;
		clone.height = height;
		clone.id = id;
		clone.phase = phase;
		clone.pressure = pressure;
		clone.previousGlobalX = previousGlobalX;
		clone.previousGlobalY = previousGlobalY;
		clone.startGlobalX = startGlobalX;
		clone.startGlobalY = startGlobalY;
		clone.tapCount = tapCount;
		clone.target = target;
		clone.timestamp = timestamp;
		clone.width = width;
		return clone;
	}

	/**
	 * Resolves the current touch location in a display object's local coordinate space.
	 *
	 * @param space Target coordinate space, or `null` for stage coordinates.
	 * @param out Optional point to reuse.
	 * @return Touch location in the requested space.
	 */
	public function getLocation(space:DisplayObject, ?out:Point):Point
	{
		if (out == null) out = new Point();
		if (space == null) return out.setTo(globalX, globalY);
		return space.globalToLocal(globalX, globalY, out);
	}

	/**
	 * Resolves the previous touch location in a display object's local coordinate space.
	 *
	 * @param space Target coordinate space, or `null` for stage coordinates.
	 * @param out Optional point to reuse.
	 * @return Previous touch location in the requested space.
	 */
	public function getPreviousLocation(space:DisplayObject, ?out:Point):Point
	{
		if (out == null) out = new Point();
		if (space == null) return out.setTo(previousGlobalX, previousGlobalY);
		return space.globalToLocal(previousGlobalX, previousGlobalY, out);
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
		if (space == null) return out.setTo(startGlobalX, startGlobalY);
		return space.globalToLocal(startGlobalX, startGlobalY, out);
	}

	/**
	 * Measures movement since the previous touch sample.
	 *
	 * @param space Target coordinate space, or `null` for stage coordinates.
	 * @param out Optional point to reuse.
	 * @return Movement delta since the previous sample.
	 */
	public function getMovement(space:DisplayObject, ?out:Point):Point
	{
		return getMovementBetween(previousGlobalX, previousGlobalY, globalX, globalY, space, out);
	}

	/**
	 * Measures movement since the current touch began.
	 *
	 * @param space Target coordinate space, or `null` for stage coordinates.
	 * @param out Optional point to reuse.
	 * @return Movement delta since the current begin point.
	 */
	public function getMovementSinceStart(space:DisplayObject, ?out:Point):Point
	{
		return getMovementBetween(startGlobalX, startGlobalY, globalX, globalY, space, out);
	}

	/**
	 * Checks whether the touch target is a candidate or one of its descendants.
	 *
	 * @param candidate Candidate display object.
	 * @return `true` when the touch currently targets the candidate's branch.
	 */
	public function targets(candidate:DisplayObject):Bool
	{
		if (candidate == null) return false;
		var current = target;
		while (current != null)
		{
			if (current == candidate) return true;
			current = current.parent;
		}
		return false;
	}

	/**
	 * Checks whether an active touch currently interacts with a display object.
	 *
	 * @param candidate Candidate display object.
	 * @return `true` when the touch is active and targets the candidate's branch.
	 */
	public inline function isTouching(candidate:DisplayObject):Bool
	{
		return phase != TouchPhase.ENDED && phase != TouchPhase.CANCELLED && targets(candidate);
	}

	@:allow(gx.events.TouchEvent)
	@:allow(gx.events.TouchProcessor)
	private function copyFromPointer(pointer:Pointer):Touch
	{
		if (pointer == null)
		{
			reset();
			return this;
		}

		cancelled = pointer.cancelled;
		duration = pointer.duration;
		globalX = pointer.globalX;
		globalY = pointer.globalY;
		height = pointer.height;
		id = pointer.id;
		phase = TouchPhase.fromPointer(pointer.phase, pointer.cancelled);
		pressure = pointer.pressure;
		previousGlobalX = pointer.previousGlobalX;
		previousGlobalY = pointer.previousGlobalY;
		startGlobalX = pointer.startGlobalX;
		startGlobalY = pointer.startGlobalY;
		tapCount = pointer.__getTapCount();
		target = pointer.target;
		timestamp = pointer.timestamp;
		width = pointer.width;
		return this;
	}

	private function reset():Void
	{
		cancelled = false;
		duration = -1.0;
		globalX = Math.NaN;
		globalY = Math.NaN;
		height = 1.0;
		id = -1;
		phase = TouchPhase.HOVER;
		pressure = 1.0;
		previousGlobalX = Math.NaN;
		previousGlobalY = Math.NaN;
		startGlobalX = Math.NaN;
		startGlobalY = Math.NaN;
		tapCount = 0;
		target = null;
		timestamp = -1.0;
		width = 1.0;
	}

	private function getMovementBetween(startX:Float, startY:Float, endX:Float, endY:Float, space:DisplayObject, ?out:Point):Point
	{
		if (out == null) out = new Point();
		if (space == null) return out.setTo(endX - startX, endY - startY);

		var startPoint = space.globalToLocal(startX, startY);
		var endPoint = space.globalToLocal(endX, endY);
		return out.setTo(endPoint.x - startPoint.x, endPoint.y - startPoint.y);
	}
}
