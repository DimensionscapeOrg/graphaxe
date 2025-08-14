package gx.video._internal;

#if sys
import haxe.crypto.Md5;
import haxe.io.Bytes;
import haxe.io.Path;
import lime.system.System;
import lime.utils.Assets;
import sys.FileSystem;
import sys.io.File;
#end

@:dox(hide)
class NativeVideoSourceResolver
{
	#if sys
	private static var cachedPaths:Map<String, String> = [];
	#end

	public static function resolve(path:String):String
	{
		if (path == null || path == "") return path;

		#if sys
		if (FileSystem.exists(path))
		{
			return path;
		}

		var assetPath:String = null;
		try
		{
			assetPath = Assets.getPath(path);
		}
		catch (_:Dynamic) {}

		if (assetPath != null && assetPath != "" && FileSystem.exists(assetPath))
		{
			return assetPath;
		}

		#if (ios || android)
		var cached = cachedPaths.get(path);
		if (cached != null && FileSystem.exists(cached))
		{
			return cached;
		}

		var bytes:Bytes = null;
		try
		{
			bytes = Assets.getBytes(path);
		}
		catch (_:Dynamic) {}

		if (bytes != null)
		{
			var extension = Path.extension(path);
			if (extension == null || extension == "")
			{
				extension = "bin";
			}

			var cacheDir = Path.join([System.applicationStorageDirectory, "graphaxe-video-cache"]);
			if (!FileSystem.exists(cacheDir))
			{
				FileSystem.createDirectory(cacheDir);
			}

			var cachePath = Path.join([cacheDir, Md5.encode(path) + "." + extension]);
			if (!FileSystem.exists(cachePath) || File.getBytes(cachePath).length != bytes.length)
			{
				File.saveBytes(cachePath, bytes);
			}

			cachedPaths.set(path, cachePath);
			return cachePath;
		}
		#end
		#end

		return path;
	}
}
