package gx.tools.build.internal;

import haxe.Json;
import sys.FileSystem;
import sys.io.File;

@:dox(hide)
class ProfilerToolBuilder
{
	private static inline final CACHE_SCHEMA_VERSION:Int = 1;

	public static function ensure(force:Bool = false):ProfilerToolBuildReport
	{
		var graphaxeRoot = ToolEnvironment.getGraphaxeRoot();
		var sourceRoot = PathTools.join(PathTools.join(graphaxeRoot, "tools"), "profiler/web");
		var bundleRoot = ToolEnvironment.getProfilerBundleCacheRoot();
		var launchPath = PathTools.join(bundleRoot, "index.html");
		var manifestPath = PathTools.join(ToolEnvironment.getProfilerToolRoot(), "manifest.json");
		var sourceStampMs = computeNewestSourceStampMs(sourceRoot);
		var shouldRebuild = force || !isCacheCurrent(bundleRoot, launchPath, manifestPath, sourceStampMs);

		if (shouldRebuild)
		{
			// Build into a temp sibling directory first, then atomically swap it into place so the
			// served bundle is never observed in a deleted or half-populated state.
			var stagingRoot = bundleRoot + ".tmp-" + Std.string(Std.int(Date.now().getTime()));
			recreateDirectory(stagingRoot);
			copyDirectoryContents(sourceRoot, stagingRoot);
			if (FileSystem.exists(bundleRoot)) deletePath(bundleRoot);
			PathTools.ensureDirectory(haxe.io.Path.directory(bundleRoot));
			FileSystem.rename(stagingRoot, bundleRoot);
			File.saveContent(manifestPath, Json.stringify({
				schemaVersion: CACHE_SCHEMA_VERSION,
				sourceStampMs: sourceStampMs,
				sourceRoot: sourceRoot,
				builtAt: Date.now().toString()
			}, null, "  "));
		}

		return new ProfilerToolBuildReport(bundleRoot, launchPath, manifestPath, sourceStampMs, shouldRebuild);
	}

	private static function isCacheCurrent(bundleRoot:String, launchPath:String, manifestPath:String, sourceStampMs:Float):Bool
	{
		if (!FileSystem.exists(bundleRoot) || !FileSystem.exists(launchPath) || !FileSystem.exists(manifestPath)) return false;
		try
		{
			var manifest:Dynamic = Json.parse(File.getContent(manifestPath));
			if (manifest == null) return false;
			var schemaVersion = Reflect.field(manifest, "schemaVersion");
			if (schemaVersion == null || Std.int(schemaVersion) != CACHE_SCHEMA_VERSION) return false;
			var cachedStamp = Reflect.field(manifest, "sourceStampMs");
			return cachedStamp != null && cachedStamp == sourceStampMs;
		}
		catch (_:Dynamic)
		{
			return false;
		}
	}

	private static function computeNewestSourceStampMs(root:String):Float
	{
		if (!FileSystem.exists(root)) throw new BuildError("Profiler viewer source root is missing: `" + root + "`.");
		var newest:Float = 0.0;
		visitNewestStamp(root, function(value)
		{
			if (value > newest) newest = value;
		});
		return newest;
	}

	private static function visitNewestStamp(path:String, onStamp:Float->Void):Void
	{
		var stat = FileSystem.stat(path);
		if (stat != null && stat.mtime != null) onStamp(stat.mtime.getTime());
		if (!FileSystem.isDirectory(path)) return;
		for (entry in FileSystem.readDirectory(path))
		{
			visitNewestStamp(PathTools.join(path, entry), onStamp);
		}
	}

	private static function copyDirectoryContents(sourceRoot:String, destinationRoot:String):Void
	{
		PathTools.ensureDirectory(destinationRoot);
		for (entry in FileSystem.readDirectory(sourceRoot))
		{
			var source = PathTools.join(sourceRoot, entry);
			var destination = PathTools.join(destinationRoot, entry);
			if (FileSystem.isDirectory(source))
			{
				copyDirectoryContents(source, destination);
			}
			else
			{
				PathTools.ensureDirectory(haxe.io.Path.directory(destination));
				File.copy(source, destination);
			}
		}
	}

	private static function recreateDirectory(path:String):Void
	{
		if (FileSystem.exists(path)) deletePath(path);
		PathTools.ensureDirectory(path);
	}

	private static function deletePath(path:String):Void
	{
		if (!FileSystem.exists(path)) return;
		if (FileSystem.isDirectory(path))
		{
			for (entry in FileSystem.readDirectory(path))
			{
				deletePath(PathTools.join(path, entry));
			}
			FileSystem.deleteDirectory(path);
		}
		else
		{
			FileSystem.deleteFile(path);
		}
	}
}

@:dox(hide)
class ProfilerToolBuildReport
{
	public var bundleRoot(default, null):String;
	public var launchPath(default, null):String;
	public var manifestPath(default, null):String;
	public var sourceStampMs(default, null):Float;
	public var rebuilt(default, null):Bool;

	public function new(bundleRoot:String, launchPath:String, manifestPath:String, sourceStampMs:Float, rebuilt:Bool)
	{
		this.bundleRoot = bundleRoot;
		this.launchPath = launchPath;
		this.manifestPath = manifestPath;
		this.sourceStampMs = sourceStampMs;
		this.rebuilt = rebuilt;
	}
}
