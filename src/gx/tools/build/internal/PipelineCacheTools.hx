package gx.tools.build.internal;

import haxe.Json;
import haxe.crypto.Sha1;
import sys.FileSystem;
import sys.io.File;

@:dox(hide)
class PipelineCacheTools
{
	public static function loadJson(path:String):Dynamic
	{
		if (path == null || path.length == 0 || !FileSystem.exists(path)) return null;
		try
		{
			return Json.parse(File.getContent(path));
		}
		catch (_:Dynamic)
		{
			return null;
		}
	}

	public static function hasManifestVersion(content:Dynamic, expectedVersion:Int):Bool
	{
		if (content == null) return false;
		return toInt(Reflect.field(content, "version")) == expectedVersion;
	}

	public static function getFileState(path:String):PipelineFileState
	{
		var stat = FileSystem.stat(path);
		return new PipelineFileState(stat.size, stat.mtime != null ? Std.int(stat.mtime.getTime()) : 0);
	}

	public static function statesMatch(current:PipelineFileState, previous:Dynamic):Bool
	{
		if (current == null || previous == null) return false;
		return current.size == toInt(Reflect.field(previous, "size"))
			&& current.modifiedMs == toInt(Reflect.field(previous, "modifiedMs"));
	}

	public static function resolveFileHash(path:String, currentState:PipelineFileState, previousState:Dynamic, previousHash:String):String
	{
		if (previousHash != null && previousHash.length > 0 && statesMatch(currentState, previousState))
		{
			return previousHash;
		}

		return Sha1.make(File.getBytes(path)).toHex();
	}

	public static function buildToolSignature(executable:String):String
	{
		if (executable == null || executable.length == 0) return "missing";

		var normalized = PathTools.normalize(executable);
		if (!FileSystem.exists(normalized))
		{
			return normalized + "|missing";
		}

		var state = getFileState(normalized);
		return normalized + "|" + state.size + "|" + state.modifiedMs;
	}

	private static function toInt(value:Dynamic):Int
	{
		if (value == null) return 0;
		if (Std.isOfType(value, Int)) return cast value;
		if (Std.isOfType(value, Float)) return Std.int(cast value);
		var parsed = Std.parseInt(Std.string(value));
		return parsed != null ? parsed : 0;
	}
}

@:dox(hide)
class PipelineFileState
{
	public var modifiedMs:Int;
	public var size:Int;

	public function new(size:Int, modifiedMs:Int)
	{
		this.modifiedMs = modifiedMs;
		this.size = size;
	}

	public function toDynamic():Dynamic
	{
		return {
			size: size,
			modifiedMs: modifiedMs
		};
	}
}
