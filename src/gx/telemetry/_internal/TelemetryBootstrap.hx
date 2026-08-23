#if telemetry
package gx.telemetry._internal;

import gx.runtime.GraphaxeRuntime;
import gx.telemetry.RuntimeTelemetryBinding;
#if sys
import Sys;
import haxe.io.Path;
import sys.FileSystem;
#end
#if js
import haxe.ds.ObjectMap;
import js.Browser;
import js.html.PageTransitionEvent;
import js.html.StorageEvent;
#end

/**
 * Attaches profiler telemetry sinks from host-provided configuration.
 *
 * This keeps live profiling setup out of application code while staying fully compiled out when the
 * `telemetry` define is absent.
 */
@:dox(hide)
class TelemetryBootstrap
{
	private static inline final ENV_FILE_PATH:String = "GRAPHAXE_TELEMETRY_FILE";
	private static inline final ENV_FILE_APPEND:String = "GRAPHAXE_TELEMETRY_APPEND";

	#if js
	private static inline final JS_GLOBAL_CHANNEL:String = "__gxTelemetryChannel";
	private static inline final JS_GLOBAL_PROFILER_CHANNEL:String = "__gxProfilerChannel";
	private static inline final JS_QUERY_CHANNEL:String = "gxTelemetryChannel";
	private static inline final JS_QUERY_PROFILER_CHANNEL:String = "gxProfilerChannel";
	private static inline final JS_STORAGE_CHANNEL:String = "gx.telemetry.channel";
	private static inline final JS_STORAGE_PROFILER_CHANNEL:String = "gx.profiler.channel";

	private static var browserSinkByRuntime:ObjectMap<GraphaxeRuntime, RuntimeTelemetryBinding> = new ObjectMap();
	private static var browserChannelByRuntime:ObjectMap<GraphaxeRuntime, String> = new ObjectMap();
	private static var browserStorageListenerByRuntime:ObjectMap<GraphaxeRuntime, Dynamic> = new ObjectMap();
	private static var pageHideListenerByRuntime:ObjectMap<GraphaxeRuntime, Dynamic> = new ObjectMap();
	#end

	/**
	 * Applies host-provided telemetry configuration to a runtime.
	 */
	public static function configureRuntime(runtime:GraphaxeRuntime):Void
	{
		if (runtime == null) return;

		#if crossbyte
		(cast runtime.telemetry : TelemetryRouter).addLinkSink();
		#end

		#if sys
		maybeAttachFileSink(runtime);
		#end

		#if js
		// Node and web workers have no `window`; browser sinks only make sense in a page.
		if (js.Browser.supported)
		{
			maybeAttachBrowserSink(runtime, resolveBrowserChannel());
			attachBrowserStorageListener(runtime);
			attachPageHideListener(runtime);
		}
		#end
	}

	/**
	 * Releases bootstrap-owned browser listeners and sinks for a runtime.
	 */
	public static function releaseRuntime(runtime:GraphaxeRuntime):Void
	{
		if (runtime == null) return;

		#if js
		releaseBrowserRuntime(runtime);
		#end
	}

	#if sys
	private static function maybeAttachFileSink(runtime:GraphaxeRuntime):Void
	{
		try
		{
			var path = trimOrNull(Sys.getEnv(ENV_FILE_PATH));
			#if crossbyte
			// The live link carries the session; a trace file is written only when one is asked for.
			if (path == null) return;
			#else
			if (path == null) path = resolveDefaultFilePath();
			if (path == null) return;
			#end
			runtime.telemetry.addNdjsonFileSink(path, parseBool(Sys.getEnv(ENV_FILE_APPEND)));
		}
		catch (error:Dynamic)
		{
			// Startup must never fail because of telemetry (read-only install folders, Android system paths).
			haxe.Log.trace("Graphaxe telemetry: no trace file: " + Std.string(error), null);
		}
	}

	private static function resolveDefaultFilePath():String
	{
		var programPath = try FileSystem.fullPath(Sys.programPath()) catch (_:Dynamic) Sys.programPath();
		var programDirectory = Path.directory(programPath);
		if (programDirectory == null || programDirectory.length == 0) return null;

		var normalizedDirectory = StringTools.replace(Path.normalize(programDirectory), "\\", "/");
		// A macOS bundle runs from `<App>.app/Contents/MacOS`; resolve from the folder that holds the bundle.
		if (StringTools.endsWith(normalizedDirectory, "/Contents/MacOS"))
		{
			var bundleDirectory = Path.directory(Path.directory(normalizedDirectory));
			if (StringTools.endsWith(bundleDirectory, ".app")) normalizedDirectory = Path.directory(bundleDirectory);
		}
		var programDirName = Path.withoutDirectory(normalizedDirectory);
		var targetDirectory = Path.directory(normalizedDirectory);
		if (programDirName == "bin" && targetDirectory != null && targetDirectory.length > 0)
		{
			var targetName = Path.withoutDirectory(targetDirectory);
			var binRoot = Path.directory(targetDirectory);
			if (binRoot != null && binRoot.length > 0 && Path.withoutDirectory(binRoot) == "bin")
			{
				return StringTools.replace(
					Path.normalize(Path.join([normalizedDirectory, "..", "..", "telemetry", targetName, "trace", "live.ndjson"])),
					"\\",
					"/"
				);
			}
		}

		return StringTools.replace(Path.normalize(Path.join([normalizedDirectory, "telemetry", "live.ndjson"])), "\\", "/");
	}

	private static function parseBool(value:String):Bool
	{
		var normalized = trimOrNull(value);
		if (normalized == null) return false;
		switch (normalized.toLowerCase())
		{
			case "1", "true", "yes", "on":
				return true;
			default:
				return false;
		}
	}
	#end

	#if js
	private static function maybeAttachBrowserSink(runtime:GraphaxeRuntime, channelName:String):Void
	{
		channelName = trimOrNull(channelName);
		if (channelName == null) return;

		var currentChannel = browserChannelByRuntime.get(runtime);
		if (currentChannel == channelName) return;

		var currentSink = browserSinkByRuntime.get(runtime);
		if (currentSink != null)
		{
			currentSink.close();
			browserSinkByRuntime.remove(runtime);
			browserChannelByRuntime.remove(runtime);
		}

		try
		{
			var sink = runtime.telemetry.addBroadcastChannelSink(channelName);
			browserSinkByRuntime.set(runtime, sink);
			browserChannelByRuntime.set(runtime, channelName);
		}
		catch (_:Dynamic)
		{
			// Browsers without BroadcastChannel support simply skip live attach.
		}
	}

	private static function attachBrowserStorageListener(runtime:GraphaxeRuntime):Void
	{
		if (Browser.window == null || browserStorageListenerByRuntime.exists(runtime)) return;

		var listener = function(event:StorageEvent):Void
		{
			var key = event != null ? event.key : null;
			if (key != null && key != JS_STORAGE_CHANNEL && key != JS_STORAGE_PROFILER_CHANNEL) return;
			maybeAttachBrowserSink(runtime, resolveBrowserChannel());
		};

		Browser.window.addEventListener("storage", cast listener);
		browserStorageListenerByRuntime.set(runtime, listener);
	}

	/**
	 * A closed tab never disposes the runtime, so its telemetry session would end without `session_end`. Close the
	 * telemetry when the page unloads instead; a page kept for back-forward navigation (`persisted`) is left alone.
	 */
	private static function attachPageHideListener(runtime:GraphaxeRuntime):Void
	{
		if (Browser.window == null || pageHideListenerByRuntime.exists(runtime)) return;

		var listener = function(event:PageTransitionEvent):Void
		{
			if (event != null && event.persisted) return;
			(cast runtime.telemetry : TelemetryRouter).close();
		};

		Browser.window.addEventListener("pagehide", cast listener);
		pageHideListenerByRuntime.set(runtime, listener);
	}

	private static function releaseBrowserRuntime(runtime:GraphaxeRuntime):Void
	{
		var sink = browserSinkByRuntime.get(runtime);
		if (sink != null)
		{
			sink.close();
			browserSinkByRuntime.remove(runtime);
		}
		browserChannelByRuntime.remove(runtime);

		if (Browser.window != null)
		{
			var listener = browserStorageListenerByRuntime.get(runtime);
			if (listener != null)
			{
				Browser.window.removeEventListener("storage", cast listener);
				browserStorageListenerByRuntime.remove(runtime);
			}
			var pageHide = pageHideListenerByRuntime.get(runtime);
			if (pageHide != null)
			{
				Browser.window.removeEventListener("pagehide", cast pageHide);
				pageHideListenerByRuntime.remove(runtime);
			}
		}
	}

	private static function resolveBrowserChannel():String
	{
		var fromGlobal = trimOrNull(readBrowserGlobal(JS_GLOBAL_CHANNEL));
		if (fromGlobal != null) return fromGlobal;

		var fromLegacyGlobal = trimOrNull(readBrowserGlobal(JS_GLOBAL_PROFILER_CHANNEL));
		if (fromLegacyGlobal != null) return fromLegacyGlobal;

		var fromQuery = trimOrNull(readQueryParameter(JS_QUERY_CHANNEL));
		if (fromQuery != null) return fromQuery;

		var fromLegacyQuery = trimOrNull(readQueryParameter(JS_QUERY_PROFILER_CHANNEL));
		if (fromLegacyQuery != null) return fromLegacyQuery;

		var fromStorage = trimOrNull(readStorageValue(JS_STORAGE_CHANNEL));
		if (fromStorage != null) return fromStorage;

		// No default channel: the profiler viewer streams over the live link, so a BroadcastChannel sink is attached
		// only for pages that ask for one (global, query parameter, or localStorage).
		return trimOrNull(readStorageValue(JS_STORAGE_PROFILER_CHANNEL));
	}

	private static function readBrowserGlobal(name:String):String
	{
		if (Browser.window == null || name == null || name.length == 0) return null;
		var value = Reflect.field(Browser.window, name);
		return value != null ? Std.string(value) : null;
	}

	private static function readQueryParameter(name:String):String
	{
		if (Browser.location == null || name == null || name.length == 0) return null;
		var search = Browser.location.search;
		if (search == null || search.length <= 1) return null;

		for (part in search.substr(1).split("&"))
		{
			if (part == null || part.length == 0) continue;
			var pieces = part.split("=");
			var key = decodeUrlComponent(pieces[0]);
			if (key != name) continue;
			return pieces.length > 1 ? decodeUrlComponent(pieces.slice(1).join("=")) : "";
		}
		return null;
	}

	private static function readStorageValue(name:String):String
	{
		try
		{
			return Browser.window != null && Browser.window.localStorage != null ? Browser.window.localStorage.getItem(name) : null;
		}
		catch (_:Dynamic)
		{
			return null;
		}
	}

	private static function decodeUrlComponent(value:String):String
	{
		if (value == null) return null;
		try
		{
			return StringTools.urlDecode(StringTools.replace(value, "+", " "));
		}
		catch (_:Dynamic)
		{
			return value;
		}
	}
	#end

	private static function trimOrNull(value:String):String
	{
		if (value == null) return null;
		var trimmed = StringTools.trim(value);
		return trimmed.length > 0 ? trimmed : null;
	}
}
#end
