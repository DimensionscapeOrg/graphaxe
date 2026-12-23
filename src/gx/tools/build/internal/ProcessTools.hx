package gx.tools.build.internal;

#if eval
import eval.NativeString;
import eval.luv.Handle;
import eval.luv.Loop;
import eval.luv.Pipe;
import eval.luv.Process as LuvProcess;
import eval.luv.Stream;
import haxe.io.BytesBuffer;
#end
import gx.tools.build.internal.BuildError;

@:dox(hide)
class ProcessTools
{
	/**
	 * Runs a program to its end and gives what it wrote.
	 *
	 * Its output and its errors are read at the same time: a program that finds one of the two full waits for it to be read,
	 * so reading one to the end first can wait for ever.
	 */
	public static function capture(command:String, args:Array<String>, ?cwd:String):ProcessResult
	{
		#if eval
		// A read of sys.io.Process holds every thread up here
		var loop = Loop.init().resolve();
		var stdout = Pipe.init(loop).resolve();
		var stderr = Pipe.init(loop).resolve();
		var output = new BytesBuffer();
		var errors = new BytesBuffer();
		var code = 0;
		var words:Array<NativeString> = [command];
		if (args != null) for (arg in args) words.push(arg);

		var spawned = LuvProcess.spawn(loop, command, words, {
			workingDirectory: cwd != null ? cwd : Sys.getCwd(),
			redirect: [
				LuvProcess.toParentPipe(LuvProcess.stdout, stdout, false, true, false),
				LuvProcess.toParentPipe(LuvProcess.stderr, stderr, false, true, false)
			],
			windowsHide: true,
			onExit: function(process, status, _)
			{
				code = status.toInt();
				Handle.close(process, () -> {});
			}
		});

		var failure = switch (spawned)
		{
			case Ok(_): null;
			case Error(error): error.toString();
		}
		if (failure == null)
		{
			collect(stdout, output);
			collect(stderr, errors);
		}
		else
		{
			Handle.close(stdout, () -> {});
			Handle.close(stderr, () -> {});
		}
		loop.run(DEFAULT);
		loop.close();
		if (failure != null) throw new BuildError("Failed to run `" + command + "`: " + failure);
		return new ProcessResult(code, output.getBytes().toString(), errors.getBytes().toString());
		#else
		var previousCwd = cwd != null ? Sys.getCwd() : null;
		if (cwd != null) Sys.setCwd(cwd);
		var process = try new sys.io.Process(command, args != null ? args : []) catch (error:Dynamic)
		{
			if (previousCwd != null) Sys.setCwd(previousCwd);
			throw new BuildError("Failed to run `" + command + "`: " + error);
		}
		if (previousCwd != null) Sys.setCwd(previousCwd);

		var errors = "";
		var errorsRead = new sys.thread.Lock();
		sys.thread.Thread.create(function()
		{
			try errors = process.stderr.readAll().toString() catch (_:Dynamic) {}
			errorsRead.release();
		});
		var output = process.stdout.readAll().toString();
		errorsRead.wait();
		var code = process.exitCode();
		process.close();
		return new ProcessResult(code, output, errors);
		#end
	}

	#if eval
	private static function collect(pipe:Pipe, into:BytesBuffer):Void
	{
		Stream.readStart(pipe, function(result)
		{
			switch (result)
			{
				case Ok(buffer): into.add(buffer.toBytes());
				case Error(_): Handle.close(pipe, () -> {}); // its end, as a rule
			}
		});
	}
	#end

	public static function run(command:String, args:Array<String>, ?cwd:String):Int
	{
		var previousCwd = cwd != null ? Sys.getCwd() : null;
		if (cwd != null) Sys.setCwd(cwd);
		try
		{
			var code = Sys.command(command, args != null ? args : []);
			if (previousCwd != null) Sys.setCwd(previousCwd);
			return code;
		}
		catch (error:Dynamic)
		{
			if (previousCwd != null) Sys.setCwd(previousCwd);
			throw error;
		}
	}

	public static function launchDetached(command:String, args:Array<String>, ?cwd:String):Int
	{
		var previousCwd = cwd != null ? Sys.getCwd() : null;
		if (cwd != null) Sys.setCwd(cwd);
		try
		{
			var code = launchDetachedInternal(command, args != null ? args : []);
			if (previousCwd != null) Sys.setCwd(previousCwd);
			return code;
		}
		catch (error:Dynamic)
		{
			if (previousCwd != null) Sys.setCwd(previousCwd);
			throw error;
		}
	}

	public static function openPath(path:String):Int
	{
		return switch (Sys.systemName().toLowerCase())
		{
			case "windows":
				openPathWindows(path);
			case "mac":
				run("open", [path]);
			case "linux":
				run("xdg-open", [path]);
			default:
				throw new BuildError("Automatic file launching is not supported on this host platform.");
		};
	}

	private static function launchDetachedInternal(command:String, args:Array<String>):Int
	{
		return switch (Sys.systemName().toLowerCase())
		{
			case "windows":
				var resolvedCommand = resolveExecutablePath(command);
				launchDetachedWindows(resolvedCommand, args);
			case "mac", "linux":
				var resolvedCommand = resolveExecutablePath(command);
				var tokens = [quotePosixCommandToken(resolvedCommand)];
				for (argument in args) tokens.push(quotePosixCommandToken(argument));
				run("sh", ["-lc", "nohup " + tokens.join(" ") + " >/dev/null 2>&1 &"]);
			default:
				throw new BuildError("Detached process launching is not supported on this host platform.");
		};
	}

	private static function launchDetachedWindows(command:String, args:Array<String>):Int
	{
		var script = new StringBuf();
		script.add("Start-Process -FilePath ");
		script.add(quotePowerShellToken(command));
		if (args != null && args.length > 0)
		{
			script.add(" -ArgumentList @(");
			for (index in 0...args.length)
			{
				if (index > 0) script.add(", ");
				script.add(quotePowerShellArgumentListToken(args[index]));
			}
			script.add(")");
		}
		return run("powershell", ["-NoProfile", "-ExecutionPolicy", "Bypass", "-WindowStyle", "Hidden", "-Command", script.toString()]);
	}

	private static function openPathWindows(path:String):Int
	{
		var script = new StringBuf();
		script.add("Start-Process ");
		script.add(quotePowerShellToken(path));
		return run("powershell", ["-NoProfile", "-ExecutionPolicy", "Bypass", "-Command", script.toString()]);
	}

	private static function resolveExecutablePath(command:String):String
	{
		if (command == null || command.length == 0) return command;
		if (isExistingExecutablePath(command)) return command;

		var lower = command.toLowerCase();
		if (lower == "haxe")
		{
			var haxePath = Sys.getEnv("HAXEPATH");
			if (haxePath != null && haxePath.length > 0)
			{
				var candidate = haxe.io.Path.join([haxePath, isWindowsHost() ? "haxe.exe" : "haxe"]);
				if (isExistingExecutablePath(candidate)) return candidate;
			}
		}

		var resolved = tryResolveFromSystem(command);
		return resolved != null ? resolved : command;
	}

	private static function tryResolveFromSystem(command:String):String
	{
		try
		{
			var result = isWindowsHost()
				? capture("cmd", ["/c", "where", command])
				: capture("sh", ["-lc", "command -v " + quotePosixCommandToken(command)]);
			if (result.code != 0) return null;
			for (line in result.stdout.split("\n"))
			{
				var trimmed = StringTools.trim(line);
				if (trimmed.length > 0) return trimmed;
			}
		}
		catch (_:Dynamic) {}
		return null;
	}

	private static function isExistingExecutablePath(path:String):Bool
	{
		if (path == null || path.length == 0) return false;
		if (sys.FileSystem.exists(path) && !sys.FileSystem.isDirectory(path)) return true;
		if (isWindowsHost() && path.indexOf(".") < 0)
		{
			var exe = path + ".exe";
			if (sys.FileSystem.exists(exe) && !sys.FileSystem.isDirectory(exe)) return true;
		}
		return false;
	}

	private static inline function isWindowsHost():Bool
	{
		return Sys.systemName().toLowerCase() == "windows";
	}

	private static function quoteWindowsCommandToken(value:String):String
	{
		if (value == null) return "\"\"";
		return "\"" + StringTools.replace(value, "\"", "\\\"") + "\"";
	}

	private static function quotePowerShellToken(value:String):String
	{
		if (value == null) return "''";
		return "'" + StringTools.replace(value, "'", "''") + "'";
	}

	// Start-Process re-tokenizes -ArgumentList on whitespace, so each element must carry its own
	// embedded double quotes to keep arguments containing spaces intact. We emit a PowerShell
	// single-quoted literal whose value is the double-quoted argument (e.g. '"C:\path with spaces\app"').
	private static function quotePowerShellArgumentListToken(value:String):String
	{
		if (value == null) return "'\"\"'";
		var escaped = StringTools.replace(value, "\"", "\\\"");
		escaped = StringTools.replace(escaped, "'", "''");
		return "'\"" + escaped + "\"'";
	}

	private static function quotePosixCommandToken(value:String):String
	{
		if (value == null) return "''";
		return "'" + StringTools.replace(value, "'", "'\\''") + "'";
	}
}

@:dox(hide)
class ProcessResult
{
	public var code:Int;
	public var stdout:String;
	public var stderr:String;

	public function new(code:Int, stdout:String, stderr:String)
	{
		this.code = code;
		this.stdout = stdout;
		this.stderr = stderr;
	}
}
