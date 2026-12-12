package gx.tools.internal;

import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;
import sys.io.Process;
import gx.tools.build.internal.BuildError;
import gx.tools.build.internal.ProfilerToolBuilder;
import gx.tools.build.internal.ToolEnvironment;

@:dox(hide)
class CliSetup
{
	public static inline final CLI_NAME:String = "graphaxe";

	public static function run(args:Array<String>):Int
	{
		var action = normalizeAction(args);
		var directory = resolveInstallDirectory();

		return switch (action)
		{
			case "status":
				printStatus(directory);
				0;
			case "remove":
				remove(directory);
				0;
			default:
				install(directory);
				maybeRegisterCurrentCheckout();
				0;
		};
	}

	public static function install(targetDirectory:String):Void
	{
		ensureDirectoryWritable(targetDirectory);

		for (entry in buildEntries())
		{
			var targetPath = Path.join([targetDirectory, entry.name]);
			if (FileSystem.exists(targetPath) && FileSystem.isDirectory(targetPath))
			{
				throw new BuildError("The Graphaxe command cannot be installed: `" + targetPath + "` is a folder.");
			}
			writeIfChanged(targetPath, entry.content);
			if (entry.executable) ensureExecutable(targetPath);
			Sys.println("Installed " + targetPath);
		}

		Sys.println("");
		var profiler = ProfilerToolBuilder.ensure();
		Sys.println((profiler.rebuilt ? "Built" : "Validated") + " Graphaxe profiler tool cache:");
		Sys.println("  " + profiler.launchPath);
		Sys.println("");
		Sys.println("The Graphaxe CLI is installed in:");
		Sys.println("  " + targetDirectory);
		if (searchPath().indexOf(normalizeDirectory(targetDirectory)) < 0)
		{
			Sys.println("That folder is not on your PATH yet. Add it, for example in your shell's profile:");
			Sys.println("  export PATH=\"" + targetDirectory + ":$PATH\"");
		}
		Sys.println("");
		Sys.println("You can now run:");
		Sys.println("  graphaxe build windows");
		Sys.println("  graphaxe rebuild tools");
	}

	public static function remove(targetDirectory:String):Void
	{
		var removed = false;
		for (entry in buildEntries())
		{
			var targetPath = Path.join([targetDirectory, entry.name]);
			if (!FileSystem.exists(targetPath)) continue;
			FileSystem.deleteFile(targetPath);
			Sys.println("Removed " + targetPath);
			removed = true;
		}

		if (!removed)
		{
			Sys.println("No Graphaxe CLI shims were installed in " + targetDirectory + ".");
		}
	}

	public static function printStatus(targetDirectory:String):Void
	{
		Sys.println("Graphaxe CLI target directory: " + targetDirectory);
		for (entry in buildEntries())
		{
			var targetPath = Path.join([targetDirectory, entry.name]);
			Sys.println("  " + entry.name + ": " + (FileSystem.exists(targetPath) ? "installed" : "missing"));
		}
		var profilerLaunchPath = Path.join([ToolEnvironment.getProfilerBundleCacheRoot(), "index.html"]);
		Sys.println("Profiler tool cache: " + (FileSystem.exists(profilerLaunchPath) ? profilerLaunchPath : "missing"));
	}

	public static function buildEntries():Array<CliSetupEntry>
	{
		var entries:Array<CliSetupEntry> = [
			{
				name: CLI_NAME,
				content: "#!/bin/sh\n"
					+ "GRAPHAXE_PATH=$(haxelib path " + CLI_NAME + " | sed -n '/^[^-]/ {p;q;}')\n"
					+ "if [ -z \"$GRAPHAXE_PATH\" ]; then\n"
					+ "  echo \"Unable to resolve the graphaxe haxelib path.\" >&2\n"
					+ "  exit 1\n"
					+ "fi\n"
					+ "exec haxe -cp \"$GRAPHAXE_PATH\" --run gx.tools.Run \"$@\"\n",
				executable: !isWindowsHost()
			}
		];

		if (isWindowsHost())
		{
			var windowsScript = "@echo off\r\n"
				+ "setlocal\r\n"
				+ "set \"GRAPHAXE_PATH=\"\r\n"
				+ "for /f \"usebackq delims=\" %%i in (`haxelib path " + CLI_NAME + " ^| findstr /R /V /B /C:\"-\"`) do (\r\n"
				+ "  if not defined GRAPHAXE_PATH set \"GRAPHAXE_PATH=%%i\"\r\n"
				+ ")\r\n"
				+ "if not defined GRAPHAXE_PATH (\r\n"
				+ "  echo Unable to resolve the graphaxe haxelib path.\r\n"
				+ "  exit /b 1\r\n"
				+ ")\r\n"
				+ "haxe -cp \"%GRAPHAXE_PATH%\" --run gx.tools.Run %*\r\n";
			entries.push({
				name: CLI_NAME + ".cmd",
				content: windowsScript,
				executable: false
			});
			entries.push({
				name: CLI_NAME + ".bat",
				content: windowsScript,
				executable: false
			});
		}

		return entries;
	}

	private static function normalizeAction(args:Array<String>):String
	{
		if (args == null || args.length == 0) return "install";
		var value = StringTools.trim(args[0]).toLowerCase();
		return switch (value)
		{
			case "remove", "uninstall", "--remove", "--uninstall":
				"remove";
			case "status", "--status":
				"status";
			default:
				"install";
		};
	}

	private static function resolveInstallDirectory():String
	{
		var home = Sys.getEnv("HOME");
		var directory = chooseInstallDirectory(searchPath(), isWindowsHost(), home != null ? normalizeDirectory(home) : null, FileSystem.exists, isWritableDirectory);
		if (directory == null) throw new BuildError("Unable to find a folder for the Graphaxe command: `haxe` is not on your PATH.");
		if (!FileSystem.exists(directory)) FileSystem.createDirectory(directory);
		return directory;
	}

	/**
	 * Where the command goes: where it is already, else next to the `haxe` that the PATH finds. Haxe's folder is the
	 * system's on Linux and macOS as a rule, `/usr/bin`, and then it is the user's own `~/.local/bin`.
	 */
	private static function chooseInstallDirectory(path:Array<String>, windows:Bool, home:Null<String>, exists:String->Bool, writable:String->Bool):Null<String>
	{
		var suffix = windows ? ".exe" : "";
		var command = windows ? CLI_NAME + ".cmd" : CLI_NAME;
		var own = !windows && home != null ? home + "/.local/bin" : null;
		for (directory in (own != null ? path.concat([own]) : path))
		{
			if (exists(directory + "/" + command) && writable(directory)) return directory;
		}
		for (directory in path)
		{
			if (!exists(directory + "/haxe" + suffix)) continue;
			if (windows || writable(directory)) return directory;
			break;
		}
		return own;
	}

	private static function searchPath():Array<String>
	{
		var value = Sys.getEnv("PATH");
		if (value == null) return [];
		return [for (entry in value.split(isWindowsHost() ? ";" : ":")) if (StringTools.trim(entry).length > 0) normalizeDirectory(entry)];
	}

	private static function normalizeDirectory(path:String):String
	{
		return Path.removeTrailingSlashes(StringTools.replace(StringTools.trim(path), "\\", "/"));
	}

	private static function isWritableDirectory(path:String):Bool
	{
		if (!FileSystem.exists(path) || !FileSystem.isDirectory(path)) return false;
		var probe = Path.join([path, ".graphaxe-setup-" + Std.random(0x3fffffff)]);
		try
		{
			File.saveContent(probe, "");
			FileSystem.deleteFile(probe);
			return true;
		}
		catch (_:Dynamic)
		{
			return false;
		}
	}

	private static function isWindowsHost():Bool
	{
		return Sys.systemName().toLowerCase() == "windows";
	}

	private static function ensureDirectoryWritable(path:String):Void
	{
		if (!FileSystem.exists(path) || !FileSystem.isDirectory(path))
		{
			throw new BuildError("Graphaxe setup expected a writable Haxe tool directory, but found `" + path + "`.");
		}
	}

	private static function writeIfChanged(path:String, content:String):Void
	{
		var previous = try File.getContent(path) catch (_:Dynamic) null;
		if (previous == content) return;
		File.saveContent(path, content);
	}

	private static function ensureExecutable(path:String):Void
	{
		if (isWindowsHost()) return;
		try
		{
			Sys.command("chmod", ["+x", path]);
		}
		catch (_:Dynamic) {}
	}

	private static function maybeRegisterCurrentCheckout():Void
	{
		var checkoutRoot = detectCurrentCheckoutRoot();
		if (checkoutRoot == null) return;

		var process = new Process("haxelib", ["dev", CLI_NAME, checkoutRoot]);
		try
		{
			var stdout = StringTools.trim(process.stdout.readAll().toString());
			var stderr = StringTools.trim(process.stderr.readAll().toString());
			var exitCode = process.exitCode();
			process.close();
			if (exitCode != 0)
			{
				Sys.println("Warning: failed to register the current Graphaxe checkout with haxelib.");
				if (stderr.length > 0) Sys.println(stderr);
				return;
			}

			if (stdout.length > 0) Sys.println(stdout);
			Sys.println("Registered current checkout for `haxelib run graphaxe`.");
		}
		catch (error:Dynamic)
		{
			try process.close() catch (_:Dynamic) {}
			Sys.println("Warning: unable to register the current checkout with haxelib: " + Std.string(error));
		}
	}

	private static function detectCurrentCheckoutRoot():String
	{
		var cwd = FileSystem.fullPath(Sys.getCwd());
		var haxelibJsonPath = Path.join([cwd, "haxelib.json"]);
		var runPath = Path.join([cwd, "src", "gx", "tools", "Run.hx"]);
		if (!FileSystem.exists(haxelibJsonPath) || !FileSystem.exists(runPath)) return null;

		try
		{
			var data:Dynamic = haxe.Json.parse(File.getContent(haxelibJsonPath));
			return data != null && Reflect.field(data, "name") == CLI_NAME ? cwd : null;
		}
		catch (_:Dynamic)
		{
			return null;
		}
	}
}

private typedef CliSetupEntry =
{
	var name:String;
	var content:String;
	var executable:Bool;
}
