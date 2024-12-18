package gx.motion.scheduler._internal;

class ScheduleUtil
{
	public static inline function invokeCallback(callback:Dynamic, args:Array<Dynamic>):Void
	{
		if (callback == null) return;

		switch (args != null ? args.length : 0)
		{
			case 0:
				callback();
			case 1:
				callback(args[0]);
			case 2:
				callback(args[0], args[1]);
			case 3:
				callback(args[0], args[1], args[2]);
			default:
				Reflect.callMethod(callback, callback, args);
		}
	}
}
