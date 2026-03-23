package gx.tools.build.internal;

import haxe.io.Path;
import sys.FileSystem;

@:dox(hide)
class PathTools
{
	public static function normalize(path:String):String
	{
		if (path == null || path.length == 0) return "";
		var normalized = StringTools.replace(Path.normalize(path), "\\", "/");
		if (~/^[a-z]:/.match(normalized))
		{
			normalized = normalized.charAt(0).toUpperCase() + normalized.substr(1);
		}
		return normalized;
	}

	public static function isAbsolute(path:String):Bool
	{
		if (path == null || path.length == 0) return false;
		if (StringTools.startsWith(path, "/")) return true;
		return ~/^[A-Za-z]:[\\\/]/.match(path);
	}

	public static function join(base:String, child:String):String
	{
		if (child == null || child.length == 0) return normalize(base);
		if (base == null || base.length == 0) return normalize(child);
		return normalize(Path.join([base, child]));
	}

	public static function toAbsolute(base:String, path:String):String
	{
		return isAbsolute(path) ? normalize(path) : join(base, path);
	}

	public static function relative(fromDirectory:String, targetPath:String):String
	{
		var fromNormalized = normalize(fromDirectory);
		var targetNormalized = normalize(targetPath);

		var fromParts = trimEmpty(fromNormalized.split("/"));
		var targetParts = trimEmpty(targetNormalized.split("/"));

		if (fromParts.length > 0 && targetParts.length > 0)
		{
			var fromRoot = fromParts[0].toLowerCase();
			var targetRoot = targetParts[0].toLowerCase();
			if (StringTools.endsWith(fromRoot, ":") && StringTools.endsWith(targetRoot, ":") && fromRoot != targetRoot)
			{
				return targetNormalized;
			}
		}

		var shared = 0;
		while (shared < fromParts.length && shared < targetParts.length && fromParts[shared].toLowerCase() == targetParts[shared].toLowerCase())
		{
			shared++;
		}

		var results:Array<String> = [];
		for (index in shared...fromParts.length) results.push("..");
		for (index in shared...targetParts.length) results.push(targetParts[index]);

		return results.length > 0 ? results.join("/") : ".";
	}

	public static function ensureDirectory(path:String):Void
	{
		var normalized = normalize(path);
		if (normalized.length == 0 || FileSystem.exists(normalized)) return;
		FileSystem.createDirectory(normalized);
	}

	public static function kebabCase(name:String):String
	{
		if (name == null || name.length == 0) return "app";
		var output = new StringBuf();
		for (index in 0...name.length)
		{
			var code = name.charCodeAt(index);
			var isUpper = code >= "A".code && code <= "Z".code;
			if (isUpper && index > 0) output.add("-");
			output.addChar(isUpper ? code + 32 : code);
		}
		return output.toString();
	}

	private static function trimEmpty(parts:Array<String>):Array<String>
	{
		var results:Array<String> = [];
		for (part in parts)
		{
			if (part == null || part.length == 0) continue;
			results.push(part);
		}
		return results;
	}
}
