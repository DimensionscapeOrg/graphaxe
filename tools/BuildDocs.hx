import haxe.Json;
import haxe.io.Path;
import sys.FileSystem;
import sys.io.Process;
import sys.io.File;

private typedef BuildDocsOptions = {
	var outputPath:String;
	var keepTemp:Bool;
}

class BuildDocs {
	static function main():Void {
		try {
			var options = parseArgs(Sys.args());
			var repoRoot = findRepoRoot();
			var previousCwd = Sys.getCwd();
			var tempDir = Path.join([repoRoot, ".tmp-docs"]);
			var xmlPath = Path.join([tempDir, "gx.xml"]);
			var noopPath = Path.join([tempDir, "noop.n"]);
			var outputPath = toAbsolutePath(repoRoot, options.outputPath);
			var version = readVersion(repoRoot);
			var doxInstall = resolveDoxInstall(repoRoot);
			var pendingError:Dynamic = null;

			Sys.setCwd(repoRoot);

			try {
				deletePath(tempDir);
				FileSystem.createDirectory(tempDir);

				runStep("Generating Haxe XML description", "haxe", [
					"-cp", "src",
					"-lib", "lime",
					"-lib", "emitter",
					"-lib", "openfl",
					"-D", "doc_gen",
					"-D", "telemetry",
					// Leave out modules that only compile with defines the docs build does not set (js, crossbyte, telemetry_cpu).
					"--macro", "include('gx', true, ['gx.telemetry._internal.BroadcastChannelTelemetrySink', 'gx.telemetry._internal.link.*', "
						+ "'gx.telemetry._internal.native.*', 'gx.tools.profiler.ingest.ProfilerIngest', 'gx.tools.profiler.ingest.ProfilerUplinkHandler'])",
					"-neko", noopPath,
					"--xml", xmlPath,
					"--no-output"
				]);

				runDox(doxInstall, xmlPath, outputPath, version, repoRoot);

				Sys.println("Docs rebuilt at " + outputPath);
				Sys.println("Using " + doxInstall.label + " from " + doxInstall.root);
			}
			catch (error:Dynamic) {
				pendingError = error;
			}

			Sys.setCwd(previousCwd);

			if (!options.keepTemp) {
				deletePath(tempDir);
			}

			if (pendingError != null) {
				throw pendingError;
			}
		}
		catch (error:Dynamic) {
			Sys.println(Std.string(error));
			Sys.exit(1);
		}
	}

	static function parseArgs(args:Array<String>):BuildDocsOptions {
		var options:BuildDocsOptions = {
			outputPath: "docs/api",
			keepTemp: false
		};

		var index = 0;
		while (index < args.length) {
			var arg = args[index];
			switch (arg) {
				case "--output":
					index++;
					if (index >= args.length) {
						throw "--output requires a path value.";
					}
					options.outputPath = args[index];
				case "--keep-temp":
					options.keepTemp = true;
				case "--help", "-h":
					printUsage();
					Sys.exit(0);
				default:
					throw "Unknown argument: " + arg;
			}
			index++;
		}

		return options;
	}

	static function printUsage():Void {
		Sys.println("Usage: neko tools/build-docs.n [--output PATH] [--keep-temp]");
	}

	static function runDox(doxInstall:DoxInstall, xmlPath:String, outputPath:String, version:String, repoRoot:String):Void {
		var previousCwd = Sys.getCwd();
		var pendingError:Dynamic = null;
		Sys.setCwd(doxInstall.root);

		var website = "https://github.com/DimensionscapeOrg/graphaxe";
		var args = [
			doxInstall.runPath,
			"-i", xmlPath,
			"-o", outputPath,
			"--title", "Graphaxe",
			"--toplevel-package", "gx",
			"-D", "version", version,
			"-D", "website", website,
			"-D", "book-path", Path.join([repoRoot, "book"])
		];

		if (doxInstall.label == "graphaxe-dox") {
			args = args.concat([
				"-D", "heroTitle", "Graphaxe API",
				"-D", "heroKicker", "Standalone Haxe framework",
				"-D", "heroDescription", "Rendering, UI, text, audio, windows, and typed assets on top of Lime."
			]);
		}

		try {
			runStep("Building API docs into " + outputPath + " with " + doxInstall.label, "neko", args);
		}
		catch (error:Dynamic) {
			pendingError = error;
		}

		Sys.setCwd(previousCwd);

		if (pendingError != null) {
			throw pendingError;
		}
	}

	static function findRepoRoot():String {
		var candidates = new Array<String>();
		candidates.push(FileSystem.fullPath(Sys.getCwd()));

		var programPath = Sys.programPath();
		if (programPath != null && programPath != "") {
			candidates.push(FileSystem.fullPath(Path.directory(programPath)));
		}

		for (candidate in candidates) {
			var found = searchUp(candidate);
			if (found != null) {
				return found;
			}
		}

		throw "Could not locate the repo root. Run this from the Graphaxe workspace or via neko tools/build-docs.n.";
	}

	/** The Graphaxe fork of dox beside this repository, else beside the installed dox; else the stock dox, which has no book. */
	static function resolveDoxInstall(repoRoot:String):DoxInstall {
		var siblingRoot = normalizeDirectory(Path.join([Path.directory(Path.removeTrailingSlashes(repoRoot)), "graphaxe-dox"]));
		if (FileSystem.exists(siblingRoot) && FileSystem.exists(Path.join([siblingRoot, "run.n"]))) {
			return {
				label: "graphaxe-dox",
				root: siblingRoot,
				runPath: normalizeDirectory(Path.join([siblingRoot, "run.n"]))
			};
		}

		var pathOutput = runAndCapture("haxelib", ["path", "dox"]);
		var lines = pathOutput.stdout.split("\n");
		var sourcePath:String = null;

		for (line in lines) {
			var trimmed = StringTools.trim(StringTools.replace(line, "\\", "/"));
			if (trimmed == "" || StringTools.startsWith(trimmed, "-D ")) {
				continue;
			}
			sourcePath = trimmed;
			break;
		}

		if (sourcePath == null) {
			throw "Could not resolve the installed dox haxelib path.";
		}

		while (StringTools.endsWith(sourcePath, "/")) {
			sourcePath = sourcePath.substr(0, sourcePath.length - 1);
		}

		var packageRoot = sourcePath;
		if (StringTools.endsWith(packageRoot, "/src")) {
			packageRoot = Path.directory(packageRoot);
		}

		packageRoot = normalizeDirectory(packageRoot);

		var doxParent = normalizeDirectory(Path.directory(packageRoot));
		var graphaxeDoxRoot = normalizeDirectory(Path.join([doxParent, "graphaxe-dox"]));
		if (FileSystem.exists(graphaxeDoxRoot) && FileSystem.exists(Path.join([graphaxeDoxRoot, "run.n"]))) {
			return {
				label: "graphaxe-dox",
				root: graphaxeDoxRoot,
				runPath: normalizeDirectory(Path.join([graphaxeDoxRoot, "run.n"]))
			};
		}

		var stockRunPath = normalizeDirectory(Path.join([packageRoot, "run.n"]));
		if (FileSystem.exists(stockRunPath)) {
			return {
				label: "dox",
				root: packageRoot,
				runPath: stockRunPath
			};
		}

		throw "Could not find a runnable dox install.";
	}

	static function searchUp(start:String):Null<String> {
		var current = normalizeDirectory(start);

		while (true) {
			if (isRepoRoot(current)) {
				return current;
			}

			var parent = normalizeDirectory(Path.directory(current));
			if (parent == current) {
				return null;
			}
			current = parent;
		}
	}

	static function isRepoRoot(path:String):Bool {
		return FileSystem.exists(Path.join([path, "haxelib.json"]))
			&& FileSystem.exists(Path.join([path, "src", "gx"]));
	}

	static function normalizeDirectory(path:String):String {
		return StringTools.replace(FileSystem.fullPath(path), "\\", "/");
	}

	static function runAndCapture(command:String, args:Array<String>):{stdout:String, stderr:String, exitCode:Int} {
		var process = new Process(command, args);
		var stdout = process.stdout.readAll().toString();
		var stderr = process.stderr.readAll().toString();
		var exitCode = process.exitCode();
		process.close();
		if (exitCode != 0) {
			throw command + " failed with exit code " + exitCode + ": " + StringTools.trim(stderr);
		}
		return {
			stdout: stdout,
			stderr: stderr,
			exitCode: exitCode
		};
	}

	static function toAbsolutePath(repoRoot:String, path:String):String {
		if (Path.isAbsolute(path)) {
			return normalizeDirectory(path);
		}
		return normalizeDirectory(Path.join([repoRoot, path]));
	}

	static function readVersion(repoRoot:String):String {
		var haxelibJsonPath = Path.join([repoRoot, "haxelib.json"]);
		if (!FileSystem.exists(haxelibJsonPath)) {
			return "dev";
		}

		try {
			var raw = File.getContent(haxelibJsonPath);
			var parsed:Dynamic = Json.parse(raw);
			var version:Dynamic = Reflect.field(parsed, "version");
			if (version == null) {
				return "dev";
			}
			var stringVersion = Std.string(version);
			return stringVersion == "" ? "dev" : stringVersion;
		}
		catch (_:Dynamic) {
			return "dev";
		}
	}

	static function runStep(description:String, command:String, args:Array<String>):Void {
		Sys.println("==> " + description);
		var exitCode = Sys.command(command, args);
		if (exitCode != 0) {
			throw command + " failed with exit code " + exitCode + ".";
		}
	}

	static function deletePath(path:String):Void {
		if (!FileSystem.exists(path)) {
			return;
		}

		if (FileSystem.isDirectory(path)) {
			for (entry in FileSystem.readDirectory(path)) {
				deletePath(Path.join([path, entry]));
			}
			FileSystem.deleteDirectory(path);
			return;
		}

		FileSystem.deleteFile(path);
	}
}

private typedef DoxInstall = {
	var label:String;
	var root:String;
	var runPath:String;
}
