package;

import crossbyte.rpc.RPCSession;
import gx.telemetry._internal.link.CrossbyteHost;
import gx.telemetry._internal.link.ProfilerUplinkCommands;
import gx.telemetry._internal.link.ProfilerWire;
import gx.tools.profiler.ingest.ProfilerIngest;
import gx.tools.profiler.ingest.TraceWriter;
import sys.FileSystem;
import sys.io.File;

/**
 * End-to-end check of the profiler link on the interpreter: a companion-side `ProfilerIngest` and an app-side
 * uplink session in one process, over real TCP. Exits 0 when the trace file holds exactly what it should.
 *
 * Run with `haxe tools/profiler-link-smoke.hxml`.
 */
class ProfilerLinkSmoke
{
	static inline final PORT:Int = 17475;

	static function main():Void
	{
		var tracePath = haxe.io.Path.join([Sys.getCwd(), ".tmp", "profiler-link-smoke.ndjson"]);
		if (FileSystem.exists(tracePath)) FileSystem.deleteFile(tracePath);
		var ingest = new ProfilerIngest(new TraceWriter(tracePath), PORT, PORT + 1);
		if (ingest.tcpPort < 0) fail("could not bind the link port " + PORT);

		var commands = new ProfilerUplinkCommands();
		var session = RPCSession.dial("tcp://127.0.0.1:" + ingest.tcpPort, commands, null);
		session.start();

		var start = '{"v":1,"stream":"runtime","kind":"session_start","tsUs":1.0,"runtimeId":"runtime-1","seq":1,"payload":{"runtimeId":"runtime-1","startedAtMs":1000}}\n';
		var caps = '{"v":1,"stream":"runtime","kind":"capabilities","tsUs":1.0,"runtimeId":"runtime-1","seq":2,"payload":{}}\n';
		var frames = new StringBuf();
		for (index in 1...4)
		{
			frames.add('{"v":1,"stream":"render","kind":"frame","tsUs":' + (index * 10) + '.0,"runtimeId":"runtime-1","seq":' + (index + 2)
				+ ',"frame":' + index + ',"payload":{}}\n');
		}

		var sent = false;
		var deadline = haxe.Timer.stamp() + 5.0;
		while (haxe.Timer.stamp() < deadline)
		{
			CrossbyteHost.advance();
			if (!sent && session.connection != null && session.connection.connected)
			{
				commands.appHello(ProfilerWire.PROTOCOL, "smoke-process", "smoke", "interp", "");
				commands.records(start + caps);
				// A reconnecting app replays its bootstrap; the companion must drop the copies.
				commands.records(start + caps + frames.toString());
				commands.nativeNames(1, 1, ["Main.main", "Game.update"]);
				commands.nativeSamples(1, [2, 1, 2, 3, 0, 4]);
				commands.nativeFrameEnd(1, "runtime-1", 3, 30.0, 1, 250, 5, 0);
				sent = true;
			}
			if (sent && countLines(tracePath) >= 7) break;
			Sys.sleep(0.005);
		}

		var lines = readLines(tracePath);
		check(lines, "\"kind\":\"session_start\"", 1);
		check(lines, "\"kind\":\"capabilities\"", 1);
		check(lines, "\"stream\":\"render\"", 3);
		check(lines, "\"stream\":\"cpu\"", 1);
		check(lines, "\"stream\":\"memory\",\"kind\":\"gc\"", 1, "\"kind\":\"gc\"");
		var tables = ingest.buildTablesBootstrap();
		if (tables.indexOf("Game.update") < 0) fail("runtime/tables does not carry the native names: " + tables);
		Sys.println("profiler link smoke: OK (" + lines.length + " trace lines)");
		Sys.exit(0);
	}

	static function check(lines:Array<String>, pattern:String, expected:Int, ?alternative:String):Void
	{
		var count = 0;
		for (line in lines)
		{
			if (line.indexOf(pattern) >= 0 || (alternative != null && line.indexOf(alternative) >= 0)) count++;
		}
		if (count != expected) fail("expected " + expected + " line(s) matching " + pattern + ", found " + count + ":\n" + lines.join("\n"));
	}

	static function readLines(path:String):Array<String>
	{
		if (!FileSystem.exists(path)) return [];
		return [for (line in File.getContent(path).split("\n")) if (StringTools.trim(line).length > 0) line];
	}

	static function countLines(path:String):Int
	{
		return readLines(path).length;
	}

	static function fail(message:String):Void
	{
		Sys.println("profiler link smoke: FAILED: " + message);
		Sys.exit(1);
	}
}
