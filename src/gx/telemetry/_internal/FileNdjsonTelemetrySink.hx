#if (telemetry && sys)
package gx.telemetry._internal;

import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;

/**
 * Writes telemetry records to a newline-delimited JSON file.
 */
@:dox(hide)
class FileNdjsonTelemetrySink implements TelemetrySink
{
	/** Destination file path. */
	public var path(default, null):String;

	private var serializer:NdjsonTelemetrySink;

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
		if (!append) File.saveContent(path, "");
		serializer = new NdjsonTelemetrySink(writeChunk);
	}

	public function accept(record:TelemetryRecord):Void
	{
		if (serializer != null) serializer.accept(record);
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
	}

	private inline function writeChunk(chunk:String):Void
	{
		if (path == null || chunk == null || chunk.length == 0) return;
		var output = File.append(path, false);
		try
		{
			output.writeString(chunk);
			output.flush();
		}
		catch (error:Dynamic)
		{
			output.close();
			throw error;
		}
		output.close();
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
