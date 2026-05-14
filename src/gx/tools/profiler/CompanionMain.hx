package gx.tools.profiler;

import haxe.Json;
import haxe.io.Bytes;
import sys.io.File;
import sys.FileSystem;
import sys.io.FileSeek;
import gx.tools.build.internal.BuildError;
import gx.tools.build.internal.PathTools;
import gx.tools.build.internal.ProcessTools;
import gx.tools.build.internal.StaticFileServer;
import gx.tools.build.internal.StaticFileServer.StaticFileRequest;
import gx.tools.build.internal.StaticFileServer.StaticFileResponse;
import gx.tools.build.internal.ToolEnvironment;
#if crossbyte
import gx.tools.profiler.ingest.ProfilerIngest;
import gx.tools.profiler.ingest.TraceWriter;
#end

@:dox(hide)
class CompanionMain
{
	public static function main():Void
	{
		try
		{
			run(Sys.args());
		}
		catch (error:BuildError)
		{
			Sys.println(error.message);
			Sys.exit(1);
		}
		catch (error:Dynamic)
		{
			Sys.println(Std.string(error));
			Sys.exit(1);
		}
	}

	private static function run(args:Array<String>):Void
	{
		var root:String = null;
		var preferredPort:Int = 17355;
		var openPaths:Array<String> = [];
		var readyFile:String = null;
		var traceFile:String = null;
		var rpcPort:Int = gx.telemetry._internal.link.ProfilerWire.DEFAULT_TCP_PORT;
		var wsPort:Int = gx.telemetry._internal.link.ProfilerWire.DEFAULT_WS_PORT;

		var index = 0;
		while (index < args.length)
		{
			switch (args[index])
			{
				case "--root":
					root = args[index + 1];
					index += 2;
				case "--port":
					preferredPort = Std.parseInt(args[index + 1]);
					index += 2;
				case "--open":
					openPaths.push(args[index + 1]);
					index += 2;
				case "--ready-file":
					readyFile = args[index + 1];
					index += 2;
				case "--trace-file":
					traceFile = args[index + 1];
					index += 2;
				case "--rpc-port":
					rpcPort = Std.parseInt(args[index + 1]);
					index += 2;
				case "--ws-port":
					wsPort = Std.parseInt(args[index + 1]);
					index += 2;
				default:
					throw new BuildError("Unknown profiler companion argument `" + args[index] + "`.");
			}
		}

		if (root == null || root.length == 0)
		{
			throw new BuildError("Profiler companion requires `--root DIR`.");
		}

		var nativeTraceMonitor = traceFile != null && traceFile.length > 0 ? new NativeTraceMonitor(PathTools.normalize(traceFile)) : null;
		var viewerControl = new ViewerControl(openPaths);
		var idleTick:Void->Void = nativeTraceMonitor != null ? nativeTraceMonitor.tick : null;
		var idleTickSeconds = 1.0;
		#if crossbyte
		var ingest:ProfilerIngest = null;
		if (nativeTraceMonitor != null)
		{
			ingest = new ProfilerIngest(new TraceWriter(nativeTraceMonitor.tracePath), rpcPort, wsPort);
			viewerControl.ingest = ingest;
			nativeTraceMonitor.tablesBootstrap = ingest.buildTablesBootstrap;
			Sys.println("Graphaxe profiler link listening on tcp://127.0.0.1:" + ingest.tcpPort + " and ws://127.0.0.1:" + ingest.wsPort);
			// The link needs frequent pumping; the trace monitor re-reads the file on every change, so it runs
			// at most every 250 ms.
			var lastMonitorTick = 0.0;
			idleTickSeconds = 0.01;
			idleTick = function():Void
			{
				ingest.pump();
				var now = haxe.Timer.stamp();
				if (now - lastMonitorTick >= 0.25)
				{
					lastMonitorTick = now;
					nativeTraceMonitor.tick();
				}
			};
		}
		#end
		var server = new StaticFileServer(
			PathTools.normalize(root),
			null,
			preferredPort,
			function(request:StaticFileRequest):StaticFileResponse
			{
				var response = viewerControl.handleRequest(request, nativeTraceMonitor);
				if (response != null) return response;
				return nativeTraceMonitor != null ? nativeTraceMonitor.handleRequest(request) : null;
			},
			idleTick,
			idleTickSeconds
		);
		var rootUrl = server.getRootUrl();
		viewerControl.rootUrl = rootUrl;
		var activeFile = ToolEnvironment.getProfilerActiveInstancePath();
		Sys.println("Graphaxe profiler companion serving " + rootUrl);
		if (nativeTraceMonitor != null)
		{
			Sys.println("Graphaxe profiler companion monitoring " + nativeTraceMonitor.tracePath);
			Sys.println("Waiting for runtime telemetry and viewer activity...");
		}

		for (path in openPaths)
		{
			var relative = path != null ? path : "";
			if (StringTools.startsWith(relative, "/")) relative = relative.substr(1);
			ProcessTools.openPath(server.getUrl(relative));
		}
		if (readyFile != null && readyFile.length > 0)
		{
			PathTools.ensureDirectory(haxe.io.Path.directory(readyFile));
			File.saveContent(readyFile, rootUrl);
		}
		#if crossbyte
		writeActiveInstanceFile(activeFile, rootUrl, server.port, ingest != null ? ingest.tcpPort : -1, ingest != null ? ingest.wsPort : -1);
		#else
		writeActiveInstanceFile(activeFile, rootUrl, server.port, -1, -1);
		#end
		var caughtError:Dynamic = null;
		try
		{
			server.serve();
		}
		catch (error:Dynamic)
		{
			caughtError = error;
		}
		clearActiveInstanceFile(activeFile, rootUrl);
		if (caughtError != null) throw caughtError;
	}

	private static function writeActiveInstanceFile(path:String, rootUrl:String, port:Int, rpcPort:Int, wsPort:Int):Void
	{
		if (path == null || path.length == 0) return;
		PathTools.ensureDirectory(haxe.io.Path.directory(path));
		File.saveContent(path, Json.stringify({
			rootUrl: rootUrl,
			port: port,
			rpcPort: rpcPort,
			wsPort: wsPort,
			startedAtMs: Date.now().getTime()
		}));
	}

	private static function clearActiveInstanceFile(path:String, rootUrl:String):Void
	{
		if (path == null || path.length == 0 || !FileSystem.exists(path)) return;
		try
		{
			var existingRootUrl:String = null;
			try
			{
				var payload:Dynamic = Json.parse(File.getContent(path));
				existingRootUrl = payload != null ? Std.string(Reflect.field(payload, "rootUrl")) : null;
			}
			catch (_:Dynamic) {}
			if (existingRootUrl == null || existingRootUrl == rootUrl)
			{
				FileSystem.deleteFile(path);
			}
		}
		catch (_:Dynamic) {}
	}
}

private class ViewerControl
{
	public var rootUrl:String;
	#if crossbyte
	public var ingest:ProfilerIngest;
	#end

	private var openPaths:Array<String>;

	public function new(openPaths:Array<String>)
	{
		this.openPaths = openPaths != null ? openPaths.copy() : [];
	}

	public function handleRequest(request:StaticFileRequest, nativeTraceMonitor:NativeTraceMonitor):StaticFileResponse
	{
		if (request == null || request.method != "GET") return null;
		return switch (request.path)
		{
			case "/api/viewer/status":
				StaticFileResponse.json(buildViewerStatus(nativeTraceMonitor, false, false));
			case "/api/viewer/ensure":
				handleEnsure(nativeTraceMonitor);
			case "/api/control/status":
				StaticFileResponse.json(buildControlStatus());
			case "/api/control/capture":
				handleCapture(request);
			default:
				null;
		};
	}

	/** Changes capture options in every connected app. Absent parameters keep their current value. */
	private function handleCapture(request:StaticFileRequest):StaticFileResponse
	{
		#if crossbyte
		if (ingest != null)
		{
			ingest.setCaptureOptions(readFlag(request, "detail", ingest.detailEveryFrame), readFlag(request, "cpu", ingest.cpuSampling),
				readFlag(request, "alloc", ingest.allocationTracking));
		}
		#end
		return StaticFileResponse.json(buildControlStatus());
	}

	private function buildControlStatus():Dynamic
	{
		#if crossbyte
		if (ingest != null)
		{
			return {
				ok: true,
				live: true,
				detailEveryFrame: ingest.detailEveryFrame,
				cpuSampling: ingest.cpuSampling,
				allocationTracking: ingest.allocationTracking,
				allocationTrackingAvailable: ProfilerIngest.ALLOCATION_TRACKING_AVAILABLE,
				connectedApps: ingest.connectedApps
			};
		}
		#end
		return {ok: true, live: false};
	}

	private static function readFlag(request:StaticFileRequest, name:String, current:Bool):Bool
	{
		var value = request.query.get(name);
		if (value == null) return current;
		return value == "1" || value == "true";
	}

	private function handleEnsure(nativeTraceMonitor:NativeTraceMonitor):StaticFileResponse
	{
		var viewerCount = nativeTraceMonitor != null ? nativeTraceMonitor.getViewerCount() : 0;
		if (viewerCount > 0)
		{
			return StaticFileResponse.json(buildViewerStatus(nativeTraceMonitor, false, true));
		}

		var relativePath = getViewerOpenPath();
		var opened = false;
		if (rootUrl != null && rootUrl.length > 0 && relativePath != null)
		{
			ProcessTools.openPath(buildViewerUrl(relativePath));
			opened = true;
		}
		return StaticFileResponse.json(buildViewerStatus(nativeTraceMonitor, opened, false));
	}

	private function buildViewerStatus(nativeTraceMonitor:NativeTraceMonitor, launchRequested:Bool, alreadyConnected:Bool):Dynamic
	{
		var viewerCount = nativeTraceMonitor != null ? nativeTraceMonitor.getViewerCount() : 0;
		return {
			ok: true,
			viewerCount: viewerCount,
			viewerConnected: viewerCount > 0,
			launchRequested: launchRequested,
			alreadyConnected: alreadyConnected
		};
	}

	private function getViewerOpenPath():String
	{
		if (openPaths == null || openPaths.length == 0) return "index.html";
		var path = openPaths[0];
		return path != null && path.length > 0 ? path : "index.html";
	}

	private function buildViewerUrl(relativePath:String):String
	{
		var relative = relativePath != null ? relativePath : "";
		if (StringTools.startsWith(relative, "/")) relative = relative.substr(1);
		return rootUrl + relative;
	}
}

private class NativeTraceMonitor
{
	private static inline final RUNTIME_IDLE_TIMEOUT_MS:Float = 30000.0;
	private static inline final VIEWER_IDLE_TIMEOUT_MS:Float = 120000.0;
	private static inline final INITIAL_TAIL_BYTES:Int = 512 * 1024;
	private static inline final MAX_POLL_CHUNK_BYTES:Int = 8 * 1024 * 1024;
	private static inline final MAX_RECORD_SCAN_BYTES:Int = 32 * 1024 * 1024;
	private static inline final SEEK_SCAN_CHUNK_BYTES:Int = 4096;

	public var tracePath(default, null):String;
	/** Extra bootstrap NDJSON (name and node tables) from the live link, when there is one. */
	public var tablesBootstrap:Void->String;

	private var lastKnownTraceSize:Int = 0;
	private var lastKnownTraceMtimeMs:Float = 0.0;
	private var lastRuntimeActivityMs:Float = 0.0;
	private var nextViewerOrdinal:Int = 1;
	private var runtimeConnected:Bool = false;
	private var cachedSnapshot:NativeTraceSnapshot = new NativeTraceSnapshot();
	private var viewers:Map<String, NativeViewerLease> = [];

	public function new(tracePath:String)
	{
		this.tracePath = tracePath;
		var directory = haxe.io.Path.directory(tracePath);
		if (directory != null && directory.length > 0) PathTools.ensureDirectory(directory);
		if (!FileSystem.exists(tracePath)) File.saveContent(tracePath, "");
		refreshRuntimeState(nowMs(), true);
	}

	public function tick():Void
	{
		var now = nowMs();
		refreshRuntimeState(now, false);
		expireViewers(now);
	}

	public function getViewerCount():Int
	{
		var count = 0;
		for (_ in viewers.keys()) count++;
		return count;
	}

	public function handleRequest(request:StaticFileRequest):StaticFileResponse
	{
		if (request == null || request.method != "GET") return null;
		switch (request.path)
		{
			case "/api/native/poll":
				return handlePoll(request);
			case "/api/native/heartbeat":
				return handleHeartbeat(request);
			case "/api/native/status":
				tick();
				return StaticFileResponse.json(buildStatusPayload(nowMs(), null, 0, ""));
			default:
				return null;
		}
	}

	private function handlePoll(request:StaticFileRequest):StaticFileResponse
	{
		var now = nowMs();
		refreshRuntimeState(now, false);
		expireViewers(now);

		var viewerTouch = touchViewer(request, now);
		var viewerId = viewerTouch.viewerId;
		var isNewViewer = viewerTouch.isNew;

		var cursor = parseCursor(request.query.get("cursor"));
		if (isNewViewer && parseBool(request.query.get("fresh")))
		{
			// A viewer joining mid-session starts at the end of the trace, so hand it the session start and
			// capabilities it skipped; without them it has no session to attach frames to.
			var sessionActive = runtimeConnected && cachedSnapshot.hasStart && !cachedSnapshot.hasEnd;
			var bootstrap = sessionActive ? cachedSnapshot.bootstrapData : "";
			if (sessionActive && tablesBootstrap != null) bootstrap += tablesBootstrap();
			return StaticFileResponse.json(buildStatusPayload(now, viewerId, getCurrentTraceSize(), bootstrap));
		}
		var chunk = readTraceChunk(cursor);
		return StaticFileResponse.json(buildStatusPayload(now, viewerId, chunk.nextCursor, chunk.data));
	}

	private function handleHeartbeat(request:StaticFileRequest):StaticFileResponse
	{
		var now = nowMs();
		refreshRuntimeState(now, false);
		expireViewers(now);

		var viewerTouch = touchViewer(request, now);
		return StaticFileResponse.json(buildStatusPayload(now, viewerTouch.viewerId, parseCursor(request.query.get("cursor")), ""));
	}

	private function buildStatusPayload(now:Float, viewerId:String, cursor:Int, data:String):Dynamic
	{
		return {
			ok: true,
			viewerId: viewerId,
			cursor: cursor,
			data: data,
			runtimeConnected: runtimeConnected,
			sessionKey: cachedSnapshot.sessionKey,
			sessionRuntimeId: cachedSnapshot.runtimeId,
			sessionStartedAtMs: cachedSnapshot.startedAtMs,
			sessionEndedAtMs: cachedSnapshot.endedAtMs,
			sessionActive: runtimeConnected && cachedSnapshot.hasStart && !cachedSnapshot.hasEnd,
			runtimeLastActivityMs: lastRuntimeActivityMs,
			serverTimeMs: now,
			tracePath: "/trace/live.ndjson"
		};
	}

	private function expireViewers(now:Float):Void
	{
		var expired:Array<String> = [];
		for (viewerId in viewers.keys())
		{
			var viewer = viewers.get(viewerId);
			if (viewer == null) continue;
			if (now - viewer.lastSeenMs >= VIEWER_IDLE_TIMEOUT_MS) expired.push(viewerId);
		}
		for (viewerId in expired)
		{
			viewers.remove(viewerId);
			Sys.println("Graphaxe profiler viewer disconnected: " + viewerId + " (idle 120s)");
		}
	}

	private function refreshRuntimeState(now:Float, initial:Bool):Void
	{
		if (tracePath == null || !FileSystem.exists(tracePath) || FileSystem.isDirectory(tracePath))
		{
			cachedSnapshot = new NativeTraceSnapshot();
			if (!initial && runtimeConnected && now - lastRuntimeActivityMs >= RUNTIME_IDLE_TIMEOUT_MS)
			{
				runtimeConnected = false;
				Sys.println("Graphaxe profiler runtime disconnected: trace unavailable.");
			}
			return;
		}

		var stat = FileSystem.stat(tracePath);
		var size = Std.int(stat.size);
		var mtimeMs = stat.mtime != null ? stat.mtime.getTime() : 0.0;
		var activityMs = mtimeMs > 0.0 ? mtimeMs : now;

		if (initial)
		{
			lastKnownTraceSize = size;
			lastKnownTraceMtimeMs = mtimeMs;
			lastRuntimeActivityMs = activityMs;
			cachedSnapshot = new NativeTraceSnapshot();
			runtimeConnected = false;
			return;
		}

		if (size == 0)
		{
			if (lastKnownTraceSize > 0)
			{
				lastKnownTraceSize = 0;
				lastKnownTraceMtimeMs = mtimeMs;
				cachedSnapshot = new NativeTraceSnapshot();
				if (runtimeConnected)
				{
					runtimeConnected = false;
					Sys.println("Graphaxe profiler runtime disconnected: trace reset.");
				}
			}
			return;
		}

		if (size != lastKnownTraceSize || mtimeMs != lastKnownTraceMtimeMs)
		{
			lastKnownTraceSize = size;
			lastKnownTraceMtimeMs = mtimeMs;
			lastRuntimeActivityMs = activityMs;
			cachedSnapshot = readTraceSnapshot(size);
			if (!runtimeConnected)
			{
				runtimeConnected = true;
				Sys.println("Graphaxe profiler runtime connected: telemetry trace is active.");
			}
			return;
		}

		if (runtimeConnected && now - lastRuntimeActivityMs >= RUNTIME_IDLE_TIMEOUT_MS)
		{
			runtimeConnected = false;
			Sys.println("Graphaxe profiler runtime disconnected: idle 30s.");
		}
	}

	private function readTraceSnapshot(size:Int):NativeTraceSnapshot
	{
		var snapshot = new NativeTraceSnapshot();
		if (tracePath == null || !FileSystem.exists(tracePath) || FileSystem.isDirectory(tracePath)) return snapshot;
		try
		{
			if (size <= 0) return snapshot;

			var input = File.read(tracePath, true);
			var caughtError:Dynamic = null;
			try
			{
				var readLength = size;
				if (readLength > 64 * 1024) readLength = 64 * 1024;
				var bytes = readBytes(input, 0, readLength);
				var safeLength = findSafeChunkLength(bytes);
				if (safeLength <= 0) return snapshot;

				var lines = bytes.sub(0, safeLength).toString().split("\n");
				var bootstrapLines:Array<String> = [];
				for (line in lines)
				{
					var trimmed = StringTools.trim(line);
					if (trimmed.length == 0) continue;
					var record:Dynamic = null;
					try
					{
						record = haxe.Json.parse(trimmed);
					}
					catch (_:Dynamic)
					{
						record = null;
					}
					if (record == null) continue;

					var stream = Reflect.field(record, "stream");
					var kind = Reflect.field(record, "kind");
					if (stream == "runtime" && (kind == "session_start" || kind == "capabilities"))
					{
						bootstrapLines.push(trimmed);
					}
					if (stream == "runtime" && kind == "session_start" && !snapshot.hasStart)
					{
						snapshot.hasStart = true;
						snapshot.runtimeId = stringifyField(record, "runtimeId");
						var payload:Dynamic = Reflect.field(record, "payload");
						snapshot.startedAtMs = numericField(payload, "startedAtMs");
						snapshot.sessionKey = buildSessionKey(snapshot.runtimeId, snapshot.startedAtMs, numericField(record, "tsUs"));
					}
					if (bootstrapLines.length >= 2) break;
				}
				snapshot.bootstrapData = bootstrapLines.length > 0 ? bootstrapLines.join("\n") + "\n" : "";

				var tailReadLength = size;
				if (tailReadLength > 64 * 1024) tailReadLength = 64 * 1024;
				var tailStart = size - tailReadLength;
				var tailAlignedStart = tailStart > 0 ? scanToNextLineBoundary(input, size, tailStart, tailReadLength) : 0;
				if (tailAlignedStart < 0 || tailAlignedStart > size) tailAlignedStart = tailStart;
				var tailBytes = readBytes(input, tailAlignedStart, size - tailAlignedStart);
				var tailSafeLength = findSafeChunkLength(tailBytes);
				if (tailSafeLength > 0)
				{
					var tailLines = tailBytes.sub(0, tailSafeLength).toString().split("\n");
					for (tailLine in tailLines)
					{
						var tailTrimmed = StringTools.trim(tailLine);
						if (tailTrimmed.length == 0) continue;
						var tailRecord:Dynamic = null;
						try
						{
							tailRecord = haxe.Json.parse(tailTrimmed);
						}
						catch (_:Dynamic)
						{
							tailRecord = null;
						}
						if (tailRecord == null) continue;
						var tailStream = Reflect.field(tailRecord, "stream");
						var tailKind = Reflect.field(tailRecord, "kind");
						if (tailStream == "runtime" && tailKind == "session_end")
						{
							snapshot.hasEnd = true;
							var tailPayload:Dynamic = Reflect.field(tailRecord, "payload");
							snapshot.endedAtMs = numericField(tailPayload, "endedAtMs");
						}
					}
				}
			}
			catch (error:Dynamic)
			{
				caughtError = error;
			}
			input.close();
			if (caughtError != null) throw caughtError;
			return snapshot;
		}
		catch (error:Dynamic)
		{
			Sys.println("Graphaxe profiler bootstrap read warning: " + Std.string(error));
			return snapshot;
		}
	}

	private static function buildSessionKey(runtimeId:String, startedAtMs:Float, tsUs:Float):String
	{
		if (startedAtMs > 0) return "session:" + Std.string(Std.int(startedAtMs));
		if (runtimeId != null && runtimeId.length > 0 && tsUs > 0) return runtimeId + ":" + Std.string(tsUs);
		if (runtimeId != null && runtimeId.length > 0) return runtimeId;
		return null;
	}

	private static function stringifyField(value:Dynamic, field:String):String
	{
		if (value == null || field == null) return null;
		var fieldValue = Reflect.field(value, field);
		if (fieldValue == null) return null;
		var text = StringTools.trim(Std.string(fieldValue));
		return text.length > 0 ? text : null;
	}

	private static function numericField(value:Dynamic, field:String):Float
	{
		if (value == null || field == null) return 0.0;
		var fieldValue = Reflect.field(value, field);
		if (fieldValue == null) return 0.0;
		var parsed = Std.parseFloat(Std.string(fieldValue));
		return Math.isNaN(parsed) ? 0.0 : parsed;
	}

	private function touchViewer(request:StaticFileRequest, now:Float):{ viewerId:String, isNew:Bool }
	{
		var viewerId = sanitizeViewerId(request.query.get("viewerId"));
		var viewer = viewerId != null ? viewers.get(viewerId) : null;
		var isNewViewer = viewer == null;
		if (viewer == null)
		{
			viewerId = viewerId != null ? viewerId : "viewer-" + nextViewerOrdinal++;
			viewer = new NativeViewerLease(viewerId, now);
			viewers.set(viewerId, viewer);
			Sys.println("Graphaxe profiler viewer connected: " + viewerId);
		}
		viewer.lastSeenMs = now;
		return { viewerId: viewerId, isNew: isNewViewer };
	}

	private function readTraceChunk(cursor:Int):{data:String, nextCursor:Int}
	{
		if (tracePath == null || !FileSystem.exists(tracePath) || FileSystem.isDirectory(tracePath))
		{
			return {
				data: "",
				nextCursor: 0
			};
		}

		try
		{
			var size = Std.int(FileSystem.stat(tracePath).size);
			if (size <= 0)
			{
				return {
					data: "",
					nextCursor: 0
				};
			}

			var nextCursor = normalizeCursor(cursor, size);
			var input = File.read(tracePath, true);
			var result:{data:String, nextCursor:Int} = null;
			var caughtError:Dynamic = null;
			try
			{
				if (nextCursor >= size)
				{
					result = {
						data: "",
						nextCursor: size
					};
				}
				else
				{
					var scanLength = size - nextCursor;
					if (scanLength > MAX_RECORD_SCAN_BYTES) scanLength = MAX_RECORD_SCAN_BYTES;
					var scannedBytes = readBytes(input, nextCursor, scanLength);
					var safeLength = findSafeChunkLength(scannedBytes);
					if (safeLength <= 0 && scanLength < MAX_RECORD_SCAN_BYTES)
					{
						// The record at the cursor is still being written; wait for its newline.
						result = {
							data: "",
							nextCursor: nextCursor
						};
					}
					else if (safeLength <= 0)
					{
						var skipCursor = scanToNextLineBoundary(input, size, nextCursor, MAX_RECORD_SCAN_BYTES);
						result = {
							data: "",
							nextCursor: skipCursor
						};
					}
					else
					{
						var safeText = scannedBytes.sub(0, safeLength).toString();
						result = {
							data: safeText,
							nextCursor: nextCursor + safeLength
						};
					}
				}
			}
			catch (error:Dynamic)
			{
				caughtError = error;
			}
			input.close();
			if (caughtError != null) throw caughtError;
			return result;
		}
		catch (error:Dynamic)
		{
			Sys.println("Graphaxe profiler trace read warning: " + Std.string(error));
			return {
				data: "",
				nextCursor: cursor
			};
		}
	}

	private static function normalizeCursor(cursor:Int, size:Int):Int
	{
		var normalized = cursor;
		if (normalized < 0) normalized = 0;
		if (normalized > size) normalized = 0;
		return normalized;
	}

	private static function alignTailCursor(input:sys.io.FileInput, size:Int, cursor:Int):Int
	{
		var aligned = scanToNextLineBoundary(input, size, cursor, INITIAL_TAIL_BYTES);
		return aligned > 0 && aligned < size ? aligned : size;
	}

	private static function scanToNextLineBoundary(input:sys.io.FileInput, size:Int, cursor:Int, maxScanBytes:Int):Int
	{
		if (cursor <= 0) return 0;
		if (cursor >= size) return size;

		input.seek(cursor, FileSeek.SeekBegin);
		var remaining = size - cursor;
		var scanned = 0;
		while (remaining > 0 && scanned < maxScanBytes)
		{
			var chunkLength = remaining;
			if (chunkLength > SEEK_SCAN_CHUNK_BYTES) chunkLength = SEEK_SCAN_CHUNK_BYTES;
			if (scanned + chunkLength > maxScanBytes) chunkLength = maxScanBytes - scanned;
			if (chunkLength <= 0) break;

			var bytes = input.read(chunkLength);
			for (index in 0...bytes.length)
			{
				if (bytes.get(index) == 10) return cursor + scanned + index + 1;
			}

			scanned += bytes.length;
			remaining -= bytes.length;
		}

		return size;
	}

	private static function readBytes(input:sys.io.FileInput, cursor:Int, length:Int):Bytes
	{
		input.seek(cursor, FileSeek.SeekBegin);
		return input.read(length);
	}

	private static function findSafeChunkLength(bytes:Bytes):Int
	{
		if (bytes == null || bytes.length == 0) return 0;
		var preferredLength = bytes.length > MAX_POLL_CHUNK_BYTES ? MAX_POLL_CHUNK_BYTES : bytes.length;
		var safeLength = findLastNewline(bytes, preferredLength);
		if (safeLength > 0) return safeLength;
		// Without a newline the last record is incomplete; returning 0 keeps it unread until it is finished.
		return findLastNewline(bytes, bytes.length);
	}

	private static function findLastNewline(bytes:Bytes, limit:Int):Int
	{
		var index = limit - 1;
		while (index >= 0)
		{
			if (bytes.get(index) == 10) return index + 1;
			index--;
		}
		return 0;
	}

	private static function parseCursor(value:String):Int
	{
		if (value == null || value.length == 0) return 0;
		var parsed = Std.parseInt(value);
		return parsed != null && parsed > 0 ? parsed : 0;
	}

	private static function sanitizeViewerId(value:String):String
	{
		if (value == null) return null;
		var trimmed = StringTools.trim(value);
		return trimmed.length > 0 ? trimmed : null;
	}

	private function getCurrentTraceSize():Int
	{
		if (tracePath == null || !FileSystem.exists(tracePath) || FileSystem.isDirectory(tracePath)) return 0;
		try
		{
			return Std.int(FileSystem.stat(tracePath).size);
		}
		catch (_:Dynamic)
		{
			return 0;
		}
	}

	private static function parseBool(value:String):Bool
	{
		if (value == null) return false;
		switch (StringTools.trim(value).toLowerCase())
		{
			case "1", "true", "yes", "on":
				return true;
			default:
				return false;
		}
	}

	private static inline function nowMs():Float
	{
		return haxe.Timer.stamp() * 1000.0;
	}

}

private class NativeTraceSnapshot
{
	public var bootstrapData:String = "";
	public var sessionKey:String = null;
	public var runtimeId:String = null;
	public var startedAtMs:Float = 0.0;
	public var endedAtMs:Float = 0.0;
	public var hasStart:Bool = false;
	public var hasEnd:Bool = false;

	public function new() {}
}

private class NativeViewerLease
{
	public var id(default, null):String;
	public var lastSeenMs:Float;

	public function new(id:String, lastSeenMs:Float)
	{
		this.id = id;
		this.lastSeenMs = lastSeenMs;
	}
}
