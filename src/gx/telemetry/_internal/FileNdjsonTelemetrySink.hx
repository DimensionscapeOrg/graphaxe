#if (telemetry && sys)
package gx.telemetry._internal;

import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;
import sys.io.FileOutput;

/**
 * Writes telemetry records to a newline-delimited JSON file.
 *
 * The file stays open for the life of the sink. A write error, or a file that reaches
 * `MAX_FILE_CHARS`, disables the sink instead of failing the frame that produced the record.
 */
@:dox(hide)
class FileNdjsonTelemetrySink implements TelemetrySink
{
	private static inline final MAX_FILE_CHARS:Float = 1024.0 * 1024.0 * 1024.0;

	// Paths already truncated by this process, so a second runtime (multiwindow) appends instead of wiping.
	private static var truncatedPaths:Map<String, Bool>;

	/** Destination file path. */
	public var path(default, null):String;

	private var serializer:NdjsonTelemetrySink;
	private var output:FileOutput;
	private var failed:Bool = false;
	private var writtenChars:Float = 0.0;

	/**
	 * Creates a file-backed NDJSON sink.
	 *
	 * @param path Destination file path.
	 * @param append If `true`, appends to an existing file instead of truncating it.
	 */
	public function new(path:String, append:Bool = false)
	{
		this.path = path;
		ensureParentDirectory(path);
		if (truncatedPaths == null) truncatedPaths = new Map();
		if (!append && !truncatedPaths.exists(path))
		{
			File.saveContent(path, "");
			truncatedPaths.set(path, true);
		}
		output = File.append(path, false);
		serializer = new NdjsonTelemetrySink(writeChunk);
	}

	public function accept(record:TelemetryRecord):Void
	{
		if (serializer != null && !failed) serializer.accept(record);
	}

	public function isActive():Bool
	{
		return !failed && output != null;
	}

	public function flush():Void
	{
		// Records are flushed eagerly per chunk so follow readers never depend on sink-level flushing.
	}

	public function close():Void
	{
		if (serializer != null)
		{
			serializer.close();
			serializer = null;
		}
		closeOutput();
	}

	private function writeChunk(chunk:String):Void
	{
		if (failed || output == null || chunk == null || chunk.length == 0) return;
		if (writtenChars + chunk.length > MAX_FILE_CHARS)
		{
			disable("the trace file reached its 1 GiB limit");
			return;
		}
		try
		{
			output.writeString(chunk);
			output.flush();
			writtenChars += chunk.length;
		}
		catch (error:Dynamic)
		{
			disable("a write error: " + Std.string(error));
		}
	}

	private function disable(reason:String):Void
	{
		if (failed) return;
		failed = true;
		closeOutput();
		haxe.Log.trace("Graphaxe telemetry: trace file " + path + " disabled after " + reason, null);
	}

	private function closeOutput():Void
	{
		if (output == null) return;
		try output.close() catch (_:Dynamic) {}
		output = null;
	}

	private static function ensureParentDirectory(path:String):Void
	{
		var directory = Path.directory(path);
		if (directory == null || directory.length == 0 || FileSystem.exists(directory)) return;
		createDirectoryRecursive(directory);
	}

	private static function createDirectoryRecursive(path:String):Void
	{
		if (path == null || path.length == 0 || FileSystem.exists(path)) return;
		var parent = Path.directory(path);
		if (parent != null && parent.length > 0 && parent != path)
		{
			createDirectoryRecursive(parent);
		}
		if (!FileSystem.exists(path)) FileSystem.createDirectory(path);
	}
}
#end
