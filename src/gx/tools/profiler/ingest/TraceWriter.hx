package gx.tools.profiler.ingest;

import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;
import sys.io.FileOutput;

/**
 * Appends NDJSON to the trace file the companion serves to viewers. Keeps the file open, flushes every write,
 * and never throws: a failing write prints one warning and the writer stops.
 */
@:dox(hide)
class TraceWriter
{
	public var path(default, null):String;

	private var output:FileOutput;
	private var warned:Bool = false;

	public function new(path:String)
	{
		this.path = path;
		try
		{
			var directory = Path.directory(path);
			if (directory != null && directory.length > 0 && !FileSystem.exists(directory)) FileSystem.createDirectory(directory);
			output = File.append(path, false);
		}
		catch (error:Dynamic)
		{
			warn(error);
		}
	}

	public function append(text:String):Void
	{
		if (output == null || text == null || text.length == 0) return;
		try
		{
			output.writeString(text);
			output.flush();
		}
		catch (error:Dynamic)
		{
			warn(error);
			close();
		}
	}

	/** Truncates the trace and starts it again: a new app process means a new viewer session. */
	public function reset():Void
	{
		close();
		try
		{
			File.saveContent(path, "");
			output = File.append(path, false);
			warned = false;
		}
		catch (error:Dynamic)
		{
			warn(error);
		}
	}

	public function close():Void
	{
		if (output == null) return;
		try output.close() catch (_:Dynamic) {}
		output = null;
	}

	private function warn(error:Dynamic):Void
	{
		if (warned) return;
		warned = true;
		Sys.println("Graphaxe profiler trace write warning (" + path + "): " + Std.string(error));
	}
}
