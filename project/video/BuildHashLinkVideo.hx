import haxe.io.Path;
import sys.FileSystem;
import sys.io.Process;

class BuildHashLinkVideo
{
	static function main():Void
	{
		var scriptDir = Path.normalize(Sys.getCwd());
		var repoRoot = Path.normalize(Path.join([scriptDir, "..", ".."]));
		var buildXml = Path.join([scriptDir, "HLBuild.xml"]);
		var platformDir = switch (Sys.systemName())
		{
			case "Windows": "Windows64";
			case "Mac": "Mac64";
			case "Linux": "Linux64";
			default: null;
		};

		if (platformDir == null)
		{
			Sys.println("Skipping HashLink video build on unsupported host platform.");
			return;
		}

		var outputDir = Path.join([repoRoot, "lib", platformDir]);
		var outputHdll = Path.join([outputDir, "graphaxe_video.hdll"]);
		var outputLib = Path.join([outputDir, "graphaxe_video.lib"]);
		var outputExp = Path.join([outputDir, "graphaxe_video.exp"]);

		var sourceFiles = [
			buildXml,
			Path.join([scriptDir, "NativeVideoBackend.h"]),
			Path.join([repoRoot, "src", "graphaxe", "video", "_internal", "NativeVideoBackend.cpp"]),
			Path.join([repoRoot, "src", "graphaxe", "video", "_internal", "NativeVideoBackendWindows.cpp"]),
			Path.join([repoRoot, "src", "graphaxe", "video", "_internal", "NativeVideoBackendApple.mm"]),
			Path.join([repoRoot, "src", "graphaxe", "video", "_internal", "NativeVideoBackendAndroid.cpp"]),
			Path.join([repoRoot, "src", "graphaxe", "video", "_internal", "NativeVideoBackendGStreamer.cpp"]),
			Path.join([repoRoot, "src", "graphaxe", "video", "_internal", "NativeVideoBackendHL.cpp"]),
			Path.join([scriptDir, "BuildHashLinkVideo.hx"])
		];

		var limePath = resolveHaxelibPath("lime");
		var needsBuild = !FileSystem.exists(outputHdll) || (Sys.systemName() == "Windows" && !FileSystem.exists(outputLib));
		if (!needsBuild)
		{
			var targetTime = FileSystem.stat(outputHdll).mtime.getTime();
			for (source in sourceFiles)
			{
				if (FileSystem.exists(source) && FileSystem.stat(source).mtime.getTime() > targetTime)
				{
					needsBuild = true;
					break;
				}
			}
		}

		if (!needsBuild)
		{
			Sys.println("graphaxe_video.hdll is up to date.");
			return;
		}

		if (!FileSystem.exists(outputDir))
		{
			FileSystem.createDirectory(outputDir);
		}

		deleteIfExists(outputHdll);
		deleteIfExists(outputLib);
		deleteIfExists(outputExp);

		var args = [
			"run",
			"hxcpp",
			buildXml,
			"-DLIME_PATH=" + limePath,
			"-DGRAPHAXE_ROOT=" + repoRoot
		];
		var exitCode = Sys.command("haxelib", args);
		if (exitCode != 0)
		{
			Sys.println("Failed to build HashLink video hdll.");
			Sys.exit(exitCode);
		}

		if (Sys.systemName() == "Windows" && !FileSystem.exists(outputLib))
		{
			sys.io.File.saveContent(outputLib, "");
		}
	}

	private static function resolveHaxelibPath(name:String):String
	{
		var process = new Process("haxelib", ["path", name]);
		var output = process.stdout.readAll().toString();
		process.close();

		for (line in output.split("\n"))
		{
			var trimmed = StringTools.trim(line);
			if (trimmed == "" || StringTools.startsWith(trimmed, "-")) continue;
			if (FileSystem.exists(trimmed))
			{
				var normalized = Path.normalize(trimmed);
				if (Path.withoutDirectory(normalized) == "src")
				{
					return Path.directory(normalized);
				}
				return normalized;
			}
		}

		throw "Unable to resolve haxelib path for `" + name + "`.";
	}

	private static function deleteIfExists(path:String):Void
	{
		if (FileSystem.exists(path))
		{
			FileSystem.deleteFile(path);
		}
	}
}
