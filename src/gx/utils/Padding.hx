package gx.utils;

import gx.events.Event;
import gx.events.EventDispatcher;

/**
 * Mutable padding value object that dispatches `Event.CHANGE` on updates.
 *
 * @event Event.CHANGE Dispatched when any padding edge changes.
 */
class Padding extends EventDispatcher
{
	private var _left:Float;
	private var _right:Float;
	private var _top:Float;
	private var _bottom:Float;

	/** Creates a new padding object. */
	public function new(left:Float = 0.0, right:Float = 0.0, top:Float = 0.0, bottom:Float = 0.0)
	{
		super();
		setTo(left, right, top, bottom);
	}

	/** Sets all four padding values at once. */
	public function setTo(left:Float = 0.0, right:Float = 0.0, top:Float = 0.0, bottom:Float = 0.0):Void
	{
		var changed = _left != left || _right != right || _top != top || _bottom != bottom;
		_left = left;
		_right = right;
		_top = top;
		_bottom = bottom;
		if (changed) dispatchEventWith(Event.CHANGE);
	}

	/** Sets the same value on all four sides. */
	public function setToUniform(value:Float):Void
	{
		setTo(value, value, value, value);
	}

	/** Sets horizontal and vertical pairs together. */
	public function setToSymmetric(horizontal:Float, vertical:Float):Void
	{
		setTo(horizontal, horizontal, vertical, vertical);
	}

	/** Copies values from another padding object. */
	public function copyFrom(padding:Padding):Void
	{
		if (padding == null) setTo();
		else setTo(padding.left, padding.right, padding.top, padding.bottom);
	}

	/** Returns a copy of this padding object. */
	public function clone():Padding
	{
		return new Padding(_left, _right, _top, _bottom);
	}

	/** Left padding. */
	public var left(get, set):Float;
	/** Right padding. */
	public var right(get, set):Float;
	/** Top padding. */
	public var top(get, set):Float;
	/** Bottom padding. */
	public var bottom(get, set):Float;

	private inline function get_left():Float return _left;
	private inline function get_right():Float return _right;
	private inline function get_top():Float return _top;
	private inline function get_bottom():Float return _bottom;

	private function set_left(value:Float):Float
	{
		if (_left != value)
		{
			_left = value;
			dispatchEventWith(Event.CHANGE);
		}
		return value;
	}

	private function set_right(value:Float):Float
	{
		if (_right != value)
		{
			_right = value;
			dispatchEventWith(Event.CHANGE);
		}
		return value;
	}

	private function set_top(value:Float):Float
	{
		if (_top != value)
		{
			_top = value;
			dispatchEventWith(Event.CHANGE);
		}
		return value;
	}

	private function set_bottom(value:Float):Float
	{
		if (_bottom != value)
		{
			_bottom = value;
			dispatchEventWith(Event.CHANGE);
		}
		return value;
	}
}
