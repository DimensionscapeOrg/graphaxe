package gx.tools.build.internal;

import haxe.Http;
import haxe.Json;
import haxe.io.Bytes;
import haxe.zip.Reader;
import sys.FileSystem;
import sys.io.File;

@:dox(hide)
class ShaderToolProvisioner
{
	public static function provision(cwd:String, force:Bool = false):ShaderToolProvisionReport
	{
		var host = ShaderToolHost.detect();
		var report = new ShaderToolProvisionReport(host);
		for (tool in toolSpecs())
		{
			report.outcomes.push(provisionTool(cwd, tool, host, force));
		}
		return report;
	}

	private static function provisionTool(cwd:String, tool:ShaderToolSpec, host:ShaderToolHost, force:Bool):ShaderToolProvisionOutcome
	{
		var installRoot = PathTools.join(cwd, tool.installDirectory);
		var installBin = PathTools.join(installRoot, "bin");
		var executablePath = PathTools.join(installBin, tool.expectedExecutableName(host));
		if (!force && FileSystem.exists(executablePath))
		{
			return ShaderToolProvisionOutcome.skipped(tool.id, executablePath, "already installed");
		}

		var manifest = loadManifest(cwd, tool);
		var asset = selectAsset(tool, host, manifest);
		if (asset == null)
		{
			return ShaderToolProvisionOutcome.warning(tool.id,
				"No supported prebuilt " + tool.id + " package is published for " + host.platform + " " + host.architecture
				+ ". Use GRAPHAXE_SHADER_COMPILER, GRAPHAXE_GLSLANG_VALIDATOR, or GRAPHAXE_GLSLC to point at your own compiler.");
		}

		var cacheRoot = PathTools.join(cwd, ".graphaxe/tool-cache/shader-tools/" + tool.id);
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
			case "glslang":
				installGlslang(host, extractRoot, installBin);
			default:
				throw new BuildError("Unsupported shader tool `" + tool.id + "`.");
		}

		writeStampFile(installRoot, tool, host, manifest, asset);
		return ShaderToolProvisionOutcome.installed(tool.id, executablePath, manifest.version, asset.name);
	}

	private static function loadManifest(cwd:String, tool:ShaderToolSpec):ShaderToolReleaseManifest
	{
		var overrideDirectory = Sys.getEnv("GRAPHAXE_SHADER_TOOL_MANIFEST_DIR");
		var raw:String;
		if (overrideDirectory != null && overrideDirectory.length > 0)
		{
			var manifestPath = PathTools.join(PathTools.toAbsolute(cwd, overrideDirectory), tool.id + ".json");
			if (!FileSystem.exists(manifestPath))
			{
				throw new BuildError("Shader tool manifest override missing `" + manifestPath + "`.");
			}
			raw = File.getContent(manifestPath);
		}
		else
		{
			raw = requestString("https://api.github.com/repos/" + tool.repository + "/releases/tags/" + tool.releaseTag);
		}

		var parsed:Dynamic = Json.parse(raw);
		var assets:Array<ShaderToolReleaseAsset> = [];
		var dynamicAssets:Dynamic = Reflect.field(parsed, "assets");
		if (Std.isOfType(dynamicAssets, Array))
		{
			for (entry in cast(dynamicAssets, Array<Dynamic>))
			{
				assets.push(new ShaderToolReleaseAsset(
					Std.string(Reflect.field(entry, "name")),
					Std.string(Reflect.field(entry, "browser_download_url"))
				));
			}
		}

		return new ShaderToolReleaseManifest(
			Std.string(Reflect.field(parsed, "tag_name")),
			assets
		);
	}

	private static function selectAsset(tool:ShaderToolSpec, host:ShaderToolHost, manifest:ShaderToolReleaseManifest):ShaderToolReleaseAsset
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
				throw new BuildError("Local shader tool archive not found: `" + localPath + "`.");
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
		throw new BuildError("Unsupported shader tool archive type `" + archivePath + "`.");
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

	private static function installGlslang(host:ShaderToolHost, extractRoot:String, installBin:String):Void
	{
		// `glslangValidator` is the old name of `glslang`, and only a link to it in the archives for Linux and macOS
		var source = findFile(extractRoot, host.platform == "windows" ? "glslang.exe" : "glslang");
		if (source == null) source = findFile(extractRoot, host.platform == "windows" ? "glslangValidator.exe" : "glslangValidator");
		if (source == null)
		{
			throw new BuildError("Unable to find glslangValidator or glslang in the downloaded archive.");
		}

		var destination = PathTools.join(installBin, host.platform == "windows" ? "glslangValidator.exe" : "glslangValidator");
		File.saveBytes(destination, File.getBytes(source));
		ensureExecutable(destination);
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

	private static function writeStampFile(root:String, tool:ShaderToolSpec, host:ShaderToolHost, manifest:ShaderToolReleaseManifest,
			asset:ShaderToolReleaseAsset):Void
	{
		var stampPath = PathTools.join(root, "graphaxe-tool.json");
		File.saveContent(stampPath, Json.stringify({
			id: tool.id,
			repository: tool.repository,
			releaseTag: tool.releaseTag,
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

	private static function toolSpecs():Array<ShaderToolSpec>
	{
		return [
			new ShaderToolSpec("glslang", "KhronosGroup/glslang", "main-tot", "tools/shader-tools/glslang")
		];
	}
}

@:dox(hide)
class ShaderToolProvisionReport
{
	public var host:ShaderToolHost;
	public var outcomes:Array<ShaderToolProvisionOutcome> = [];

	public function new(host:ShaderToolHost)
	{
		this.host = host;
	}
}

@:dox(hide)
class ShaderToolProvisionOutcome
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

	public static function installed(id:String, executablePath:String, version:String, archive:String):ShaderToolProvisionOutcome
	{
		return new ShaderToolProvisionOutcome("installed", id, executablePath, "installed " + version, version, archive);
	}

	public static function skipped(id:String, executablePath:String, message:String):ShaderToolProvisionOutcome
	{
		return new ShaderToolProvisionOutcome("skipped", id, executablePath, message);
	}

	public static function warning(id:String, message:String):ShaderToolProvisionOutcome
	{
		return new ShaderToolProvisionOutcome("warning", id, null, message);
	}
}

@:dox(hide)
class ShaderToolHost
{
	public var architecture:String;
	public var platform:String;

	public function new(platform:String, architecture:String)
	{
		this.architecture = architecture;
		this.platform = platform;
	}

	public static function detect():ShaderToolHost
	{
		var system = Sys.systemName();
		var platform = switch (system)
		{
			case "Windows": "windows";
			case "Mac": "mac";
			case "Linux": "linux";
			default: system.toLowerCase();
		}
		return new ShaderToolHost(platform, detectArchitecture(system));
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
			case "x86", "i386", "i686": "x86";
			case "x86_64", "amd64", "x64": "x64";
			case "arm64", "aarch64": "arm64";
			default: normalized.length > 0 ? normalized : "x64";
		}
	}
}

private class ShaderToolSpec
{
	public var id:String;
	public var installDirectory:String;
	public var releaseTag:String;
	public var repository:String;

	public function new(id:String, repository:String, releaseTag:String, installDirectory:String)
	{
		this.id = id;
		this.installDirectory = installDirectory;
		this.releaseTag = releaseTag;
		this.repository = repository;
	}

	public function assetPattern(host:ShaderToolHost):String
	{
		return switch (id)
		{
			case "glslang":
				// The names had no processor in them before, and "osx" for "macos-universal"
				switch (host.platform)
				{
					case "windows": host.architecture == "arm64" ? "glslang-(main|master)-windows-aarch64-Release\\.zip" : "glslang-(main|master)-windows-(x86_64-)?Release\\.zip";
					case "linux": host.architecture == "x64" ? "glslang-(main|master)-linux-(x86_64-)?Release\\.zip" : null;
					case "mac": "glslang-(main|master)-(macos-universal|osx)-Release\\.zip";
					default: null;
				}
			default:
				null;
		}
	}

	public function expectedExecutableName(host:ShaderToolHost):String
	{
		return host.platform == "windows" ? "glslangValidator.exe" : "glslangValidator";
	}
}

private class ShaderToolReleaseManifest
{
	public var assets:Array<ShaderToolReleaseAsset>;
	public var version:String;

	public function new(version:String, assets:Array<ShaderToolReleaseAsset>)
	{
		this.assets = assets != null ? assets : [];
		this.version = version;
	}
}

private class ShaderToolReleaseAsset
{
	public var downloadUrl:String;
	public var name:String;

	public function new(name:String, downloadUrl:String)
	{
		this.downloadUrl = downloadUrl;
		this.name = name;
	}
}
