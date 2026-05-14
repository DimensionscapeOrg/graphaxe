package gx.tools.profiler.ingest;

/**
 * Drops the bootstrap records an app replays after it reconnects.
 *
 * The viewer opens a new session for every `session_start` it reads, so a replayed one would split a session
 * in two. A session is recognized by `runtimeId` plus `startedAtMs`, which the app keeps stable across replays.
 */
@:dox(hide)
class RecordFilter
{
	private var sessionKeys:Map<String, Bool> = new Map();
	private var capabilitiesWritten:Map<String, Bool> = new Map();

	public function new() {}

	public function reset():Void
	{
		sessionKeys = new Map();
		capabilitiesWritten = new Map();
	}

	/** @return The lines of `ndjson` to keep, each ending with "\n". */
	public function filter(ndjson:String):String
	{
		if (ndjson == null || ndjson.length == 0) return "";
		var out = new StringBuf();
		for (line in ndjson.split("\n"))
		{
			if (line.length == 0) continue;
			if (line.indexOf("\"stream\":\"runtime\"") >= 0 && !keepRuntimeLine(line)) continue;
			out.add(line);
			out.add("\n");
		}
		return out.toString();
	}

	private function keepRuntimeLine(line:String):Bool
	{
		var record:Dynamic = try haxe.Json.parse(line) catch (_:Dynamic) null;
		if (record == null) return false;
		var kind = Std.string(Reflect.field(record, "kind"));
		var runtimeId = Std.string(Reflect.field(record, "runtimeId"));
		if (kind == "session_start")
		{
			var payload:Dynamic = Reflect.field(record, "payload");
			var key = runtimeId + ":" + (payload != null ? Std.string(Reflect.field(payload, "startedAtMs")) : "");
			if (sessionKeys.exists(key)) return false;
			sessionKeys.set(key, true);
			capabilitiesWritten.remove(runtimeId);
			return true;
		}
		if (kind == "capabilities")
		{
			if (capabilitiesWritten.exists(runtimeId)) return false;
			capabilitiesWritten.set(runtimeId, true);
			return true;
		}
		return true;
	}
}
