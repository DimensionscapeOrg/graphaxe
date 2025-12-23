package showcase;

/**
 * Tiny shared log bus used by the showcase and its optional secondary window.
 */
class ConsoleBus
{
	private static var listeners:Array<Void->Void> = [];
	private static var lines:Array<String> = ["[Graphaxe] Showcase console ready."];

	public static var snapshot(get, never):String;

	public static function clear():Void
	{
		lines = [];
		notify();
	}

	public static function getLines():Array<String>
	{
		return lines.copy();
	}

	public static function log(message:String):Void
	{
		var stamp = Date.now().toString().substr(11, 8);
		lines.push("[" + stamp + "] " + message);
		if (lines.length > 64)
		{
			lines.splice(0, lines.length - 64);
		}
		notify();
	}

	public static function subscribe(listener:Void->Void):Void
	{
		if (listener == null || listeners.indexOf(listener) >= 0) return;
		listeners.push(listener);
	}

	public static function unsubscribe(listener:Void->Void):Void
	{
		var index = listeners.indexOf(listener);
		if (index >= 0) listeners.splice(index, 1);
	}

	private static function get_snapshot():String
	{
		return lines.join("\n");
	}

	private static function notify():Void
	{
		for (listener in listeners.copy())
		{
			if (listener != null) listener();
		}
	}
}
