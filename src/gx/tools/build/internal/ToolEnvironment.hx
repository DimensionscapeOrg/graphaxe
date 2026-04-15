package gx.tools.build.internal;

import sys.FileSystem;

@:dox(hide)
class ToolEnvironment
{
	private static var cachedGraphaxeRoot:String = null;
	private static var cachedGraphaxeStateRoot:String = null;
	private static var cachedToolCacheRoot:String = null;

	public static function getGraphaxeRoot():String
	{
		if (cachedGraphaxeRoot != null) return cachedGraphaxeRoot;

		var cwdRoot = PathTools.normalize(Sys.getCwd());
		if (FileSystem.exists(PathTools.join(cwdRoot, "src/gx")))
		{
			cachedGraphaxeRoot = cwdRoot;
			return cachedGraphaxeRoot;
		}

		var libPath = ProcessTools.capture("haxelib", ["libpath", "graphaxe"]);
		if (libPath.code == 0)
		{
			for (line in libPath.stdout.split("\n"))
			{
				var trimmed = StringTools.trim(line);
				if (trimmed.length == 0) continue;
				cachedGraphaxeRoot = PathTools.normalize(trimmed);
				return cachedGraphaxeRoot;
			}
		}

		throw new BuildError("Unable to locate the Graphaxe library root for the build tool.");
	}

	public static function getGraphaxeStateRoot():String
	{
		if (cachedGraphaxeStateRoot != null) return cachedGraphaxeStateRoot;
		cachedGraphaxeStateRoot = PathTools.join(getGraphaxeRoot(), ".graphaxe");
		PathTools.ensureDirectory(cachedGraphaxeStateRoot);
		return cachedGraphaxeStateRoot;
	}

	public static function getToolCacheRoot():String
	{
		if (cachedToolCacheRoot != null) return cachedToolCacheRoot;
		cachedToolCacheRoot = PathTools.join(getGraphaxeStateRoot(), "tools");
		PathTools.ensureDirectory(cachedToolCacheRoot);
		return cachedToolCacheRoot;
	}

	public static function getProfilerToolRoot():String
	{
		var root = PathTools.join(getToolCacheRoot(), "profiler");
		PathTools.ensureDirectory(root);
		return root;
	}

	public static function getProfilerBundleCacheRoot():String
	{
		var root = PathTools.join(getProfilerToolRoot(), "web");
		PathTools.ensureDirectory(root);
		return root;
	}

	public static function getProfilerRuntimeCacheRoot():String
	{
		var root = PathTools.join(getProfilerToolRoot(), "runtime");
		PathTools.ensureDirectory(root);
		return root;
	}

	public static function getProfilerActiveInstancePath():String
	{
		return PathTools.join(getProfilerRuntimeCacheRoot(), "active-companion.json");
	}
}
