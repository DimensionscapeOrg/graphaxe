package support;

#if sys
import sys.FileSystem;

/** A folder of a test's own under the system's temporary one. */
class TemporaryFolder
{
	public static function make(name:String):String
	{
		var root = Sys.getEnv("TEMP");
		if (root == null) root = Sys.getEnv("TMPDIR");
		if (root == null) root = "/tmp";
		var path = haxe.io.Path.removeTrailingSlashes(StringTools.replace(root, "\\", "/")) + "/graphaxe-" + name + "-" + Std.random(0x3fffffff);
		FileSystem.createDirectory(path);
		return path;
	}

	public static function delete(path:String):Void
	{
		if (!FileSystem.exists(path)) return;
		if (!FileSystem.isDirectory(path))
		{
			FileSystem.deleteFile(path);
			return;
		}
		for (entry in FileSystem.readDirectory(path)) delete(path + "/" + entry);
		FileSystem.deleteDirectory(path);
	}
}
#end
