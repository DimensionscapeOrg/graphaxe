package gx.system._internal;

import gx.system.ThreadPriority;

/** Reads and sets the calling thread's priority, where the platform has one Graphaxe can set (Windows). **/
#if (cpp && windows)
@:cppFileCode('
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
')
#end
class ThreadPriorityNative
{
	/** The calling thread's priority now: `NORMAL` where the platform doesn't say, or has one Graphaxe doesn't name. **/
	public static function get():ThreadPriority
	{
		#if (cpp && windows)
		var value:Int = untyped __cpp__('GetThreadPriority(GetCurrentThread())');
		return switch (value)
		{
			case 1: ABOVE_NORMAL;
			case 2: HIGHEST;
			case -1: BELOW_NORMAL;
			case _: NORMAL;
		}
		#else
		return NORMAL;
		#end
	}

	/** Sets it for the calling thread, and says whether the platform took it. **/
	public static function set(priority:ThreadPriority):Bool
	{
		#if (cpp && windows)
		var level:Int = switch (priority)
		{
			case ABOVE_NORMAL: 1;
			case HIGHEST: 2;
			case BELOW_NORMAL: -1;
			case _: 0;
		}
		return untyped __cpp__('SetThreadPriority(GetCurrentThread(), {0}) != 0', level);
		#else
		return false;
		#end
	}
}
