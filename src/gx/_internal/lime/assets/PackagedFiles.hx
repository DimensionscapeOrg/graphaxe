package gx._internal.lime.assets;

#if sys
import gx.errors.AssetError;
import haxe.io.Bytes;
import haxe.io.Path;

/**
 * Files a native build ships inside its package rather than beside its program.
 *
 * On Android the assets Lime packs are inside the APK: `sys.FileSystem` and `sys.io.File`
 * do not see them, and only Lime's own reads (`Image.fromFile`, `Bytes.fromFile`, through
 * SDL's Android asset reader) do. There a relative path that is not a file on disk names a
 * packaged file. Every other native target has its assets on disk, and nothing is packaged.
 */
@:dox(hide)
class PackagedFiles
{
	/** Whether `path` names a file inside the package, which only Lime can read. */
	public static function isPackaged(path:String):Bool
	{
		#if android
		return path != null && path.length > 0 && !Path.isAbsolute(path) && !sys.FileSystem.exists(path);
		#else
		return false;
		#end
	}

	/** The whole file at `path`, from disk or from the package. */
	public static function getBytes(path:String):Bytes
	{
		if (!isPackaged(path)) return sys.io.File.getBytes(path);
		var bytes = readPackaged(path);
		if (bytes == null) throw new AssetError("No file `" + path + "` on disk or in the application package.");
		return bytes;
	}

	/** The whole file at `path` as UTF-8 text, from disk or from the package. */
	public static inline function getContent(path:String):String
	{
		return isPackaged(path) ? getBytes(path).toString() : sys.io.File.getContent(path);
	}

	private static function readPackaged(path:String):Bytes
	{
		#if (lime && !macro)
		var bytes:lime.utils.Bytes = lime.utils.Bytes.fromFile(path);
		return bytes;
		#else
		return null;
		#end
	}
}
#end
