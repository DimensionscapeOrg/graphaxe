package gx.tools.profiler.ingest;

/**
 * Function and type names, with viewer ids that stay stable for the whole trace.
 *
 * hxcpp numbers names per telemetry object (an "epoch"), starting again at 1 whenever telemetry restarts.
 * Names are interned by their text, so the same function keeps one viewer id across epochs.
 */
@:dox(hide)
class NameTable
{
	private var names:Array<String> = [];
	private var idsByName:Map<String, Int> = new Map();
	private var taken:Int = 0;
	// Index = native id of the current epoch; index 0 is unused (native ids start at 1).
	private var nativeToViewer:Array<Int> = [0];
	private var epoch:Int = -1;
	private var warnedGap:Bool = false;

	public function new() {}

	public var count(get, never):Int;

	private function get_count():Int
	{
		return names.length;
	}

	/** @return The viewer id of `name`, adding it if it is new. Ids start at 1. */
	public function intern(name:String):Int
	{
		var existing = idsByName.get(name);
		if (existing != null) return existing;
		names.push(name);
		var id = names.length;
		idsByName.set(name, id);
		return id;
	}

	public function setNativeNames(epoch:Int, firstNativeId:Int, nativeNames:Array<String>):Void
	{
		if (epoch != this.epoch)
		{
			this.epoch = epoch;
			nativeToViewer = [0];
		}
		if (firstNativeId < nativeToViewer.length)
		{
			// A resend after a reconnect: overwrite in place.
			for (index in 0...nativeNames.length) nativeToViewer[firstNativeId + index] = intern(nativeNames[index]);
			return;
		}
		if (firstNativeId > nativeToViewer.length && !warnedGap)
		{
			warnedGap = true;
			Sys.println("Graphaxe profiler warning: native names arrived with a gap; some functions will show as unknown.");
		}
		while (nativeToViewer.length < firstNativeId) nativeToViewer.push(0);
		for (name in nativeNames) nativeToViewer.push(intern(name));
	}

	/** @return The viewer id for a native id of the current epoch, or 0 when it is unknown. */
	public function viewerId(nativeId:Int):Int
	{
		if (nativeId <= 0 || nativeId >= nativeToViewer.length) return 0;
		return nativeToViewer[nativeId];
	}

	public function nameOf(viewerId:Int):String
	{
		return viewerId > 0 && viewerId <= names.length ? names[viewerId - 1] : null;
	}

	/** @return `[id, name]` pairs not returned before. */
	public function takeNew():Array<Array<Dynamic>>
	{
		var result:Array<Array<Dynamic>> = [];
		while (taken < names.length)
		{
			result.push([taken + 1, names[taken]]);
			taken++;
		}
		return result;
	}

	public function snapshot():Array<Array<Dynamic>>
	{
		return [for (index in 0...names.length) ([index + 1, names[index]] : Array<Dynamic>)];
	}
}
