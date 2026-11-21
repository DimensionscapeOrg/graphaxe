package gx.events._internal;

import lime.utils.ObjectPool;
import gx.events.PointerDeviceType;
import gx.events.PointerPhase;

@:dox(hide)
class PointerData
{
	private static var pool:ObjectPool<PointerData> = new ObjectPool(createPointerData, resetPointerData);

	public var altKey:Bool;
	public var button:Int;
	public var cancelled:Bool;
	public var commandKey:Bool;
	public var ctrlKey:Bool;
	public var deviceType:PointerDeviceType;
	public var globalX:Float;
	public var globalY:Float;
	public var height:Float;
	public var id:Int;
	public var phase:PointerPhase;
	public var pressure:Float;
	public var shiftKey:Bool;
	public var tiltX:Null<Float>;
	public var tiltY:Null<Float>;
	public var width:Float;

	public function new() {}

	public static function fromPool(id:Int, phase:PointerPhase, globalX:Float, globalY:Float, deviceType:PointerDeviceType = PointerDeviceType.UNKNOWN, pressure:Float = 1.0,
			width:Float = 1.0, height:Float = 1.0, button:Int = -1, shiftKey:Bool = false, ctrlKey:Bool = false, altKey:Bool = false, commandKey:Bool = false,
			cancelled:Bool = false, ?tiltX:Float, ?tiltY:Float):PointerData
	{
		var value = pool.get();
		value.id = id;
		value.phase = phase;
		value.globalX = globalX;
		value.globalY = globalY;
		value.deviceType = deviceType;
		value.pressure = pressure;
		value.width = width;
		value.height = height;
		value.button = button;
		value.shiftKey = shiftKey;
		value.ctrlKey = ctrlKey;
		value.altKey = altKey;
		value.commandKey = commandKey;
		value.cancelled = cancelled;
		value.tiltX = tiltX;
		value.tiltY = tiltY;
		return value;
	}

	public static function toPool(value:PointerData):Void
	{
		pool.release(value);
	}

	private static inline function createPointerData():PointerData
	{
		return new PointerData();
	}

	private static function resetPointerData(value:PointerData):Void
	{
		value.id = 0;
		value.phase = PointerPhase.HOVER;
		value.globalX = 0.0;
		value.globalY = 0.0;
		value.deviceType = PointerDeviceType.UNKNOWN;
		value.pressure = 1.0;
		value.width = 1.0;
		value.height = 1.0;
		value.button = -1;
		value.shiftKey = false;
		value.ctrlKey = false;
		value.altKey = false;
		value.commandKey = false;
		value.cancelled = false;
		value.tiltX = null;
		value.tiltY = null;
	}
}
