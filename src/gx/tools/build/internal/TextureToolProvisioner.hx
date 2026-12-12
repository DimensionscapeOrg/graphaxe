package gx.tools.build.internal;

import haxe.Http;
import haxe.Json;
import haxe.io.Bytes;
import haxe.zip.Reader;
import sys.FileSystem;
import sys.io.File;

@:dox(hide)
class TextureToolProvisioner
{
	public static function provision(cwd:String, force:Bool = false):TextureToolProvisionReport
	{
		var host = TextureToolHost.detect();
		var report = new TextureToolProvisionReport(host);
		for (tool in toolSpecs())
		{
			report.outcomes.push(provisionTool(cwd, tool, host, force));
		}
		return report;
	}

	private static function provisionTool(cwd:String, tool:TextureToolSpec, host:TextureToolHost, force:Bool):TextureToolProvisionOutcome
	{
		var installRoot = PathTools.join(cwd, tool.installDirectory);
		var installBin = PathTools.join(installRoot, "bin");
		var executablePath = PathTools.join(installBin, tool.expectedExecutableName(host));
		if (!force && FileSystem.exists(executablePath))
		{
			return TextureToolProvisionOutcome.skipped(tool.id, executablePath, "already installed");
		}

		var manifest = loadManifest(cwd, tool);
		var asset = selectAsset(tool, host, manifest);
		if (asset == null)
		{
			return TextureToolProvisionOutcome.warning(tool.id,
				"No supported prebuilt " + tool.id + " package is published for " + host.platform + " " + host.architecture + ".");
		}

		var cacheRoot = PathTools.join(cwd, ".graphaxe/tool-cache/texture-tools/" + tool.id);
		PathTools.ensureDirectory(cacheRoot);
		var archivePath = PathTools.join(cacheRoot, asset.name);
		if (force || !FileSystem.exists(archivePath))
		{
			downloadToFile(asset.downloadUrl, archivePath);
		}

		var extractRoot = PathTools.join(cacheRoot, "extract");
		recreateDirectory(extractRoot);
		extractArchive(archivePath, extractRoot);

		recreateDirectory(installBin);
		switch (tool.id)
		{
			case "astcenc":
				installAstcenc(host, extractRoot, installBin);
			case "compressonator":
				installCompressonator(extractRoot, installBin);
			default:
				throw new BuildError("Unsupported texture tool `" + tool.id + "`.");
		}

		writeStampFile(installRoot, tool, host, manifest, asset);
		return TextureToolProvisionOutcome.installed(tool.id, executablePath, manifest.version, asset.name);
	}

	private static function loadManifest(cwd:String, tool:TextureToolSpec):TextureToolReleaseManifest
	{
		var overrideDirectory = Sys.getEnv("GRAPHAXE_TEXTURE_TOOL_MANIFEST_DIR");
		var raw:String;
		if (overrideDirectory != null && overrideDirectory.length > 0)
		{
			var manifestPath = PathTools.join(PathTools.toAbsolute(cwd, overrideDirectory), tool.id + ".json");
			if (!FileSystem.exists(manifestPath))
			{
				throw new BuildError("Texture tool manifest override missing `" + manifestPath + "`.");
			}
			raw = File.getContent(manifestPath);
		}
		else
		{
			raw = requestString("https://api.github.com/repos/" + tool.repository + "/releases/latest");
		}

		var parsed:Dynamic = Json.parse(raw);
		var assets:Array<TextureToolReleaseAsset> = [];
		var dynamicAssets:Dynamic = Reflect.field(parsed, "assets");
		if (Std.isOfType(dynamicAssets, Array))
		{
			for (entry in cast(dynamicAssets, Array<Dynamic>))
			{
				assets.push(new TextureToolReleaseAsset(
					Std.string(Reflect.field(entry, "name")),
					Std.string(Reflect.field(entry, "browser_download_url"))
				));
			}
		}

		return new TextureToolReleaseManifest(
			Std.string(Reflect.field(parsed, "tag_name")),
			assets
		);
	}

	private static function selectAsset(tool:TextureToolSpec, host:TextureToolHost, manifest:TextureToolReleaseManifest):TextureToolReleaseAsset
	{
		var pattern = tool.assetPattern(host);
		if (pattern == null) return null;
		var matcher = new EReg(pattern, "i");
		for (asset in manifest.assets)
		{
			if (asset != null && matcher.match(asset.name)) return asset;
		}
		return null;
	}

	private static function downloadToFile(url:String, destination:String):Void
	{
		PathTools.ensureDirectory(haxe.io.Path.directory(destination));
		if (StringTools.startsWith(url, "file://"))
		{
			var localPath = localFilePath(url);
			if (!FileSystem.exists(localPath))
			{
				throw new BuildError("Local texture tool archive not found: `" + localPath + "`.");
			}
			File.saveBytes(destination, File.getBytes(localPath));
			return;
		}

		// Under another name until it is whole: what is at `destination` is taken for the archive from then on
		var partial = destination + ".part";
		var curlCommand = resolveCurlCommand();
		if (curlCommand != null)
		{
			var exitCode = ProcessTools.run(curlCommand, ["--fail", "--location", "--silent", "--show-error", "-o", partial, url]);
			if (exitCode != 0)
			{
				if (FileSystem.exists(partial)) FileSystem.deleteFile(partial);
				throw new BuildError("Failed to download `" + url + "` with " + curlCommand + ".");
			}
		}
		else
		{
			File.saveBytes(partial, requestBytes(url));
		}
		if (FileSystem.exists(destination)) FileSystem.deleteFile(destination);
		FileSystem.rename(partial, destination);
	}

	private static function requestString(url:String):String
	{
		var body:String = null;
		var error:String = null;
		var http = new Http(url);
		http.setHeader("User-Agent", "graphaxe-build-tool");
		http.setHeader("Accept", "application/vnd.github+json");
		http.onData = function(data:String):Void body = data;
		http.onError = function(message:String):Void error = message;
		http.request(false);
		if (error != null) throw new BuildError("Failed to fetch `" + url + "`: " + error);
		if (body == null) throw new BuildError("No response body returned for `" + url + "`.");
		return body;
	}

	private static function requestBytes(url:String):Bytes
	{
		var body:Bytes = null;
		var error:String = null;
		var http = new Http(url);
		http.setHeader("User-Agent", "graphaxe-build-tool");
		http.onBytes = function(bytes:Bytes):Void body = bytes;
		http.onError = function(message:String):Void error = message;
		http.request(false);
		if (error != null) throw new BuildError("Failed to download `" + url + "`: " + error);
		if (body == null) throw new BuildError("No archive bytes returned for `" + url + "`.");
		return body;
	}

	private static function extractArchive(archivePath:String, outputRoot:String):Void
	{
		if (StringTools.endsWith(archivePath.toLowerCase(), ".zip"))
		{
			extractZip(archivePath, outputRoot);
			return;
		}

		if (StringTools.endsWith(archivePath.toLowerCase(), ".tar.gz"))
		{
			var exitCode = ProcessTools.run("tar", ["-xzf", archivePath, "-C", outputRoot]);
			if (exitCode != 0)
			{
				throw new BuildError("Failed to extract `" + archivePath + "` with tar.");
			}
			return;
		}

		throw new BuildError("Unsupported texture tool archive type `" + archivePath + "`.");
	}

	private static function extractZip(archivePath:String, outputRoot:String):Void
	{
		var input = File.read(archivePath, true);
		try
		{
			var entries = Reader.readZip(input);
			for (entry in entries)
			{
				var isDirectory = StringTools.endsWith(entry.fileName, "/") || StringTools.endsWith(entry.fileName, "\\");
				var relativePath = sanitizeEntryPath(entry.fileName);
				if (relativePath == null) continue;
				var destination = PathTools.join(outputRoot, relativePath);
				if (isDirectory)
				{
					PathTools.ensureDirectory(destination);
					continue;
				}

				PathTools.ensureDirectory(haxe.io.Path.directory(destination));
				File.saveBytes(destination, Reader.unzip(entry));
			}
		}
		catch (error:Dynamic)
		{
			input.close();
			throw error;
		}
		input.close();
	}

	private static function sanitizeEntryPath(path:String):String
	{
		var normalized = PathTools.normalize(path);
		if (normalized.length == 0) return null;
		if (StringTools.startsWith(normalized, "/")) return null;
		if (normalized.indexOf("../") >= 0 || StringTools.endsWith(normalized, "/..") || normalized == "..") return null;
		return normalized;
	}

	private static function installAstcenc(host:TextureToolHost, extractRoot:String, installBin:String):Void
	{
		var candidates = host.astcencExecutableCandidates();
		for (candidate in candidates)
		{
			var source = findFile(extractRoot, candidate);
			if (source == null) continue;
			var destination = PathTools.join(installBin, host.platform == "windows" ? "astcenc.exe" : "astcenc");
			File.saveBytes(destination, File.getBytes(source));
			ensureExecutable(destination);
			return;
		}

		throw new BuildError("Unable to find an astcenc executable in the downloaded archive for " + host.platform + " " + host.architecture + ".");
	}

	private static function installCompressonator(extractRoot:String, installBin:String):Void
	{
		var root = locateCompressonatorRoot(extractRoot);
		if (root == null)
		{
			throw new BuildError("Unable to locate the CompressonatorCLI payload inside the downloaded archive.");
		}

		copyDirectoryContents(root, installBin);
		var lowerWindows = PathTools.join(installBin, "compressonatorcli.exe");
		var lowerUnix = PathTools.join(installBin, "compressonatorcli");
		var destination = null;
		if (FileSystem.exists(lowerWindows))
		{
			destination = PathTools.join(installBin, "CompressonatorCLI.exe");
			if (Sys.systemName() != "Windows" && destination != lowerWindows) renameReplace(lowerWindows, destination);
		}
		else if (FileSystem.exists(lowerUnix))
		{
			destination = PathTools.join(installBin, "CompressonatorCLI");
			if (destination != lowerUnix) renameReplace(lowerUnix, destination);
		}

		if (destination == null || !FileSystem.exists(destination))
		{
			throw new BuildError("Unable to find CompressonatorCLI after extraction.");
		}

		ensureExecutable(destination);
		var companion = PathTools.join(installBin, "compressonatorcli-bin");
		if (FileSystem.exists(companion)) ensureExecutable(companion);
	}

	private static function locateCompressonatorRoot(extractRoot:String):String
	{
		var directWindows = findFile(extractRoot, "compressonatorcli.exe");
		if (directWindows != null) return haxe.io.Path.directory(directWindows);
		var directUnix = findFile(extractRoot, "compressonatorcli");
		if (directUnix != null) return haxe.io.Path.directory(directUnix);
		return null;
	}

	private static function findFile(root:String, fileName:String):String
	{
		if (!FileSystem.exists(root)) return null;
		for (entry in FileSystem.readDirectory(root))
		{
			var fullPath = PathTools.join(root, entry);
			if (FileSystem.isDirectory(fullPath))
			{
				var nested = findFile(fullPath, fileName);
				if (nested != null) return nested;
			}
			else if (entry.toLowerCase() == fileName.toLowerCase())
			{
				return fullPath;
			}
		}
		return null;
	}

	private static function copyDirectoryContents(sourceRoot:String, destinationRoot:String):Void
	{
		PathTools.ensureDirectory(destinationRoot);
		for (entry in FileSystem.readDirectory(sourceRoot))
		{
			var source = PathTools.join(sourceRoot, entry);
			var destination = PathTools.join(destinationRoot, entry);
			if (FileSystem.isDirectory(source))
			{
				copyDirectoryContents(source, destination);
			}
			else
			{
				PathTools.ensureDirectory(haxe.io.Path.directory(destination));
				File.saveBytes(destination, File.getBytes(source));
			}
		}
	}

	private static function writeStampFile(root:String, tool:TextureToolSpec, host:TextureToolHost, manifest:TextureToolReleaseManifest, asset:TextureToolReleaseAsset):Void
	{
		var stampPath = PathTools.join(root, "graphaxe-tool.json");
		File.saveContent(stampPath, Json.stringify({
			id: tool.id,
			repository: tool.repository,
			version: manifest.version,
			asset: asset.name,
			downloadUrl: asset.downloadUrl,
			host: {
				platform: host.platform,
				architecture: host.architecture
			}
		}, null, "  "));
	}

	private static function localFilePath(url:String):String
	{
		var path = StringTools.urlDecode(url.substr("file://".length));
		if (Sys.systemName() == "Windows" && path.length >= 3 && path.charAt(0) == "/" && path.charAt(2) == ":")
		{
			path = path.substr(1);
		}
		return PathTools.normalize(path);
	}

	private static function ensureExecutable(path:String):Void
	{
		if (Sys.systemName() == "Windows") return;
		ProcessTools.run("chmod", ["+x", path]);
	}

	private static function resolveCurlCommand():String
	{
		var candidates = Sys.systemName() == "Windows" ? ["curl.exe", "curl"] : ["curl"];
		for (candidate in candidates)
		{
			try
			{
				var result = ProcessTools.capture(candidate, ["--version"]);
				if (result.code == 0) return candidate;
			}
			catch (_:Dynamic) {}
		}
		return null;
	}

	private static function recreateDirectory(path:String):Void
	{
		if (FileSystem.exists(path)) deletePath(path);
		PathTools.ensureDirectory(path);
	}

	private static function deletePath(path:String):Void
	{
		if (!FileSystem.exists(path)) return;
		if (FileSystem.isDirectory(path))
		{
			for (entry in FileSystem.readDirectory(path))
			{
				deletePath(PathTools.join(path, entry));
			}
			FileSystem.deleteDirectory(path);
		}
		else FileSystem.deleteFile(path);
	}

	private static function renameReplace(source:String, destination:String):Void
	{
		if (source == destination) return;
		if (FileSystem.exists(destination)) deletePath(destination);
		File.saveBytes(destination, File.getBytes(source));
		if (FileSystem.exists(source)) FileSystem.deleteFile(source);
	}

	private static function toolSpecs():Array<TextureToolSpec>
	{
		return [
			new TextureToolSpec("astcenc", "ARM-software/astc-encoder", "tools/texture-tools/astcenc"),
			new TextureToolSpec("compressonator", "GPUOpen-Tools/compressonator", "tools/texture-tools/compressonator")
		];
	}
}

@:dox(hide)
class TextureToolProvisionReport
{
	public var host:TextureToolHost;
	public var outcomes:Array<TextureToolProvisionOutcome> = [];

	public function new(host:TextureToolHost)
	{
		this.host = host;
	}
}

@:dox(hide)
class TextureToolProvisionOutcome
{
	public var action:String;
	public var archive:String;
	public var executablePath:String;
	public var id:String;
	public var message:String;
	public var version:String;

	public function new(action:String, id:String, executablePath:String, message:String, ?version:String, ?archive:String)
	{
		this.action = action;
		this.archive = archive;
		this.executablePath = executablePath;
		this.id = id;
		this.message = message;
		this.version = version;
	}

	public static function installed(id:String, executablePath:String, version:String, archive:String):TextureToolProvisionOutcome
	{
		return new TextureToolProvisionOutcome("installed", id, executablePath, "installed " + version, version, archive);
	}

	public static function skipped(id:String, executablePath:String, message:String):TextureToolProvisionOutcome
	{
		return new TextureToolProvisionOutcome("skipped", id, executablePath, message);
	}

	public static function warning(id:String, message:String):TextureToolProvisionOutcome
	{
		return new TextureToolProvisionOutcome("warning", id, null, message);
	}
}

@:dox(hide)
class TextureToolHost
{
	public var architecture:String;
	public var platform:String;

	public function new(platform:String, architecture:String)
	{
		this.architecture = architecture;
		this.platform = platform;
	}

	public static function detect():TextureToolHost
	{
		var system = Sys.systemName();
		var platform = switch (system)
		{
			case "Windows": "windows";
			case "Mac": "mac";
			case "Linux": "linux";
			default: system.toLowerCase();
		}
		return new TextureToolHost(platform, detectArchitecture(system));
	}

	public function astcencExecutableCandidates():Array<String>
	{
		return switch (platform)
		{
			case "windows":
				switch (architecture)
				{
					case "arm64": ["astcenc-neon.exe", "astcenc.exe"];
					case _: ["astcenc-avx2.exe", "astcenc-sse4.1.exe", "astcenc-sse2.exe", "astcenc.exe"];
				}
			case "linux":
				switch (architecture)
				{
					case "arm64": ["astcenc-sve_256", "astcenc-sve_128", "astcenc-neon", "astcenc"];
					case _: ["astcenc-avx2", "astcenc-sse4.1", "astcenc-sse2", "astcenc"];
				}
			case "mac":
				["astcenc"];
			default:
				["astcenc"];
		}
	}

	private static function detectArchitecture(system:String):String
	{
		if (system == "Windows")
		{
			var arch = Sys.getEnv("PROCESSOR_ARCHITEW6432");
			if (arch == null || arch.length == 0) arch = Sys.getEnv("PROCESSOR_ARCHITECTURE");
			return normalizeArchitecture(arch);
		}

		try
		{
			var result = ProcessTools.capture("uname", ["-m"]);
			if (result.code == 0)
			{
				return normalizeArchitecture(StringTools.trim(result.stdout));
			}
		}
		catch (_:Dynamic) {}
		return "x64";
	}

	private static function normalizeArchitecture(value:String):String
	{
		var normalized = value != null ? value.toLowerCase() : "";
		return switch (normalized)
		{
			case "arm64", "aarch64": "arm64";
			case "x86_64", "amd64", "x64": "x64";
			default: normalized.length > 0 ? normalized : "x64";
		}
	}
}

private class TextureToolSpec
{
	public var id:String;
	public var installDirectory:String;
	public var repository:String;

	public function new(id:String, repository:String, installDirectory:String)
	{
		this.id = id;
		this.installDirectory = installDirectory;
		this.repository = repository;
	}

	public function assetPattern(host:TextureToolHost):String
	{
		return switch (id)
		{
			case "astcenc":
				switch (host.platform)
				{
					case "windows": host.architecture == "arm64" ? "astcenc-.*-windows-arm64\\.zip" : "astcenc-.*-windows-x64\\.zip";
					case "linux": host.architecture == "arm64" ? "astcenc-.*-linux-arm64\\.zip" : "astcenc-.*-linux-x64\\.zip";
					case "mac": "astcenc-.*-macos-universal\\.zip";
					default: null;
				}
			case "compressonator":
				switch (host.platform)
				{
					case "windows": host.architecture == "x64" ? "compressonatorcli-.*-win64\\.zip" : null;
					case "linux": host.architecture == "x64" ? "compressonatorcli(-.*-Linux|_linux_x86_64_.*)\\.tar\\.gz" : null;
					default: null;
				}
			default:
				null;
		}
	}

	public function expectedExecutableName(host:TextureToolHost):String
	{
		return switch (id)
		{
			case "astcenc": host.platform == "windows" ? "astcenc.exe" : "astcenc";
			case "compressonator": host.platform == "windows" ? "CompressonatorCLI.exe" : "CompressonatorCLI";
			default: id;
		}
	}
}

private class TextureToolReleaseManifest
{
	public var assets:Array<TextureToolReleaseAsset>;
	public var version:String;

	public function new(version:String, assets:Array<TextureToolReleaseAsset>)
	{
		this.assets = assets != null ? assets : [];
		this.version = version;
	}
}

private class TextureToolReleaseAsset
{
	public var downloadUrl:String;
	public var name:String;

	public function new(name:String, downloadUrl:String)
	{
		this.downloadUrl = downloadUrl;
		this.name = name;
	}
}
