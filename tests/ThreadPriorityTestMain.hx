import gx.system.ThreadPriority;
import gx.system._internal.ThreadPriorityNative;

/** Sets the main thread's priority and reads it back, on Windows, where Graphaxe can set it: `haxe test-thread-priority.hxml`. **/
class ThreadPriorityTestMain
{
	static function main():Void
	{
		var failed = 0;
		function check(ok:Bool, what:String):Void
		{
			if (!ok) failed++;
			Sys.println((ok ? "ok " : "FAILED ") + what);
		}
		for (priority in [HIGHEST, ABOVE_NORMAL, BELOW_NORMAL, NORMAL])
		{
			check(ThreadPriorityNative.set(priority), 'Windows takes $priority');
			check(ThreadPriorityNative.get() == priority, 'and it reads back as $priority');
		}
		Sys.exit(failed == 0 ? 0 : 1);
	}
}
