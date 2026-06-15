package gx.tools.build.internal;

import haxe.Json;
import sys.FileSystem;
import sys.io.File;

/**
 * Builds the profiler companion once with hxcpp and caches the executable.
 *
 * On the Haxe interpreter the companion is too slow for allocation streams. Native profiling therefore runs a
 * compiled companion; it is rebuilt only when Graphaxe's tool sources, the profiler link, or Crossbyte change.
 * When it cannot be built (no C++ toolchain), callers fall back to the interpreter.
 */
@:dox(hide)
class ProfilerCompanionBuilder
{
	private static inline final CACHE_SCHEMA_VERSION:Int = 1;

	/** @return The cached or freshly built executable, or null when it cannot be built. */
	public static function ensure(force:Bool = false):String
	{
		var graphaxeRoot = ToolEnvironment.getGraphaxeRoot();
		var crossbyteRoot = resolveCrossbyteRoot();
		if (crossbyteRoot == null) return null;
		var root = PathTools.join(ToolEnvironment.getProfilerToolRoot(), "companion");
		var buildRoot = PathTools.join(root, "build");
		var manifestPath = PathTools.join(root, "manifest.json");
		var executable = PathTools.join(buildRoot, "CompanionMain" + (Sys.systemName() == "Windows" ? ".exe" : ""));
		var stamp = newestStamp([
			PathTools.join(graphaxeRoot, "src/gx/tools"),
			PathTools.join(graphaxeRoot, "src/gx/telemetry/_internal/link"),
			crossbyteRoot
		]);

		if (!force && FileSystem.exists(executable) && manifestMatches(manifestPath, stamp, crossbyteRoot)) return executable;

		Sys.println("Building the native profiler companion (first run, or after Graphaxe or Crossbyte changed)...");
		PathTools.ensureDirectory(buildRoot);
		var result = ProcessTools.capture("haxe", [
			"-cp", PathTools.join(graphaxeRoot, "src"),
			"-lib", "crossbyte",
			"-main", "gx.tools.profiler.CompanionMain",
			"-cpp", buildRoot
		], graphaxeRoot);
		if (result.code != 0 || !FileSystem.exists(executable))
		{
			var output = (result.stdout + "\n" + result.stderr).split("\n").filter(line -> StringTools.trim(line).length > 0);
			Sys.println("Could not build the native profiler companion; using the interpreter instead (allocation tracking is unavailable there).");
			for (line in output.slice(Std.int(Math.max(0, output.length - 8)))) Sys.println("  " + line);
			return null;
		}
		File.saveContent(manifestPath, Json.stringify({
			schemaVersion: CACHE_SCHEMA_VERSION,
			stamp: stamp,
			crossbyteRoot: crossbyteRoot,
			builtAt: Date.now().toString()
		}, null, "  "));
		return executable;
	}

	private static function manifestMatches(path:String, stamp:Float, crossbyteRoot:String):Bool
	{
		if (!FileSystem.exists(path)) return false;
		try
		{
			var manifest:Dynamic = Json.parse(File.getContent(path));
			return manifest != null && Reflect.field(manifest, "schemaVersion") == CACHE_SCHEMA_VERSION
				&& Reflect.field(manifest, "stamp") == stamp && Reflect.field(manifest, "crossbyteRoot") == crossbyteRoot;
		}
		catch (_:Dynamic)
		{
			return false;
		}
	}

	private static function resolveCrossbyteRoot():String
	{
		var result = ProcessTools.capture("haxelib", ["libpath", "crossbyte"]);
		if (result.code != 0) return null;
		var path = StringTools.trim(result.stdout);
		return path.length > 0 && FileSystem.exists(path) ? PathTools.normalize(path) : null;
	}

	private static function newestStamp(roots:Array<String>):Float
	{
		var newest = 0.0;
		for (root in roots)
		{
			if (!FileSystem.exists(root)) continue;
			visit(root, value -> if (value > newest) newest = value);
		}
		return newest;
	}

	private static function visit(path:String, onStamp:Float->Void):Void
	{
		if (FileSystem.isDirectory(path))
		{
			var name = haxe.io.Path.withoutDirectory(path);
			if (name.charAt(0) == "." || name == "bin" || name == "samples" || name == "tests" || name == "docs") return;
			for (entry in FileSystem.readDirectory(path)) visit(PathTools.join(path, entry), onStamp);
			return;
		}
		if (!StringTools.endsWith(path, ".hx")) return;
		var stat = FileSystem.stat(path);
		if (stat != null && stat.mtime != null) onStamp(stat.mtime.getTime());
	}
}
