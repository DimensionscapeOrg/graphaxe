package gx.tools.build.internal;

import haxe.Json;
import StringTools;
import haxe.ds.StringMap;
import sys.FileSystem;
import sys.io.File;
import gx.build.ProjectSpec.AssetRule;

@:dox(hide)
class FontPipelineBuilder
{
	public static inline final DISABLE_EMBEDDED_MSDF_DEFINE:String = "graphaxe_disable_embedded_msdf";
	private static inline final MANIFEST_VERSION:Int = 7;

	private static inline final MSDF_ATLAS_SIZE:Int = 32;
	private static inline final MSDF_PIXEL_RANGE:Int = 4;

	public static function prepare(resolved:ResolvedProject, ?target:String, ?extraDefineNames:Array<String>, ?quietTools:Bool = false):Array<FontPipelineOutput>
	{
		var outputs:Array<FontPipelineOutput> = [];
		var outputsBySource:StringMap<FontPipelineOutput> = new StringMap();
		PathTools.ensureDirectory(PathTools.join(resolved.cwd, ".graphaxe"));
		var rootDirectory = PathTools.join(resolved.cwd, ResolvedProject.FONT_BUILD_PATH);
		var cacheDirectory = PathTools.join(resolved.cwd, ResolvedProject.FONT_CACHE_PATH);
		PathTools.ensureDirectory(rootDirectory);
		PathTools.ensureDirectory(cacheDirectory);
		var expectedRootNames:Map<String, Bool> = [];
		var expectedCacheFiles:Map<String, Bool> = [];

		var activeTokens = resolved.buildActiveTokens(target, extraDefineNames);
		var msdfEnabled:Bool = !activeTokens.exists(DISABLE_EMBEDDED_MSDF_DEFINE)
			&& !isEmbeddedMsdfDisabledByCompileDefine()
			&& !isEmbeddedMsdfDisabledByEnvironment();
		var toolchain = msdfEnabled ? FontToolchain.discover(resolved.cwd) : null;
		var rootIndex = 0;

		for (asset in resolved.assets)
		{
			if (asset == null) continue;
			var sourceAbsolute = PathTools.toAbsolute(resolved.cwd, asset.source);
			if (!FileSystem.exists(sourceAbsolute) || !containsFontSources(sourceAbsolute)) continue;

			var normalizedSourceAbsolute = PathTools.normalize(sourceAbsolute);
			var existingOutput = outputsBySource.get(normalizedSourceAbsolute);
			if (existingOutput != null)
			{
				resolved.processedAssetSources.set(asset, existingOutput.exportSource);
				resolved.processedAssetManifestPaths.set(asset, existingOutput.manifestPath);
				continue;
			}

			var rootName = buildRootDirectoryName(rootIndex++, asset);
			var stagedRoot = PathTools.join(rootDirectory, rootName);
			var cacheManifestPath = PathTools.join(cacheDirectory, rootName + ".json");
			expectedRootNames.set(PathTools.relative(rootDirectory, stagedRoot), true);
			expectedCacheFiles.set(PathTools.relative(cacheDirectory, cacheManifestPath), true);
			var output = stageAssetRoot(resolved, asset, sourceAbsolute, stagedRoot, cacheManifestPath, msdfEnabled, toolchain, quietTools);
			outputsBySource.set(normalizedSourceAbsolute, output);
			resolved.processedAssetSources.set(asset, output.exportSource);
			resolved.processedAssetManifestPaths.set(asset, output.manifestPath);
			outputs.push(output);
		}

		pruneUnexpectedRoots(rootDirectory, expectedRootNames);
		pruneUnexpectedFiles(cacheDirectory, expectedCacheFiles);

		return outputs;
	}

	private static function stageAssetRoot(resolved:ResolvedProject, asset:AssetRule, sourceAbsolute:String, stagedRoot:String, cacheManifestPath:String,
			msdfEnabled:Bool, toolchain:FontToolchain, quietTools:Bool):FontPipelineOutput
	{
		PathTools.ensureDirectory(stagedRoot);

		var output = new FontPipelineOutput();
		output.asset = asset;
		output.rootDirectory = stagedRoot;
		output.manifestPath = cacheManifestPath;
		output.exportSource = FileSystem.isDirectory(sourceAbsolute) ? stagedRoot : PathTools.join(stagedRoot, haxe.io.Path.withoutDirectory(sourceAbsolute));
		output.msdfEnabled = msdfEnabled;
		var previousManifest:Dynamic = loadPreviousManifest(output.manifestPath);
		var previousEntries = buildPreviousEntryMap(previousManifest);
		var expectedFiles:Map<String, Bool> = [];

		var manifestEntries:Array<Dynamic> = [];
		if (FileSystem.isDirectory(sourceAbsolute))
		{
			for (filePath in collectFiles(sourceAbsolute))
			{
				var relativePath = PathTools.relative(sourceAbsolute, filePath);
				if (!shouldInclude(asset, sourceAbsolute, filePath, true)) continue;
				output.files.push(PathTools.normalize(relativePath));
				manifestEntries.push(buildEntryRecord(filePath, relativePath, stagedRoot, msdfEnabled, toolchain, output, quietTools,
					previousEntries.get(PathTools.normalize(relativePath)), expectedFiles));
			}
		}
		else
		{
			if (shouldInclude(asset, haxe.io.Path.directory(sourceAbsolute), sourceAbsolute, false))
			{
				var relativePath = haxe.io.Path.withoutDirectory(sourceAbsolute);
				output.files.push(PathTools.normalize(relativePath));
				manifestEntries.push(buildEntryRecord(sourceAbsolute, relativePath, stagedRoot, msdfEnabled, toolchain, output, quietTools,
					previousEntries.get(PathTools.normalize(relativePath)), expectedFiles));
			}
		}

		output.files.sort(Reflect.compare);
		manifestEntries.sort(function(left:Dynamic, right:Dynamic) return Reflect.compare(Std.string(Reflect.field(left, "path")), Std.string(Reflect.field(right, "path"))));
		PathTools.ensureDirectory(haxe.io.Path.directory(output.manifestPath));
		File.saveContent(output.manifestPath, Json.stringify({
			version: MANIFEST_VERSION,
			source: asset.source,
			rename: asset.rename,
			msdfEnabled: msdfEnabled,
			files: output.files,
			entries: manifestEntries,
			warnings: output.warnings
		}, null, "  "));
		pruneUnexpectedFiles(stagedRoot, expectedFiles);
		return output;
	}

	private static function loadPreviousManifest(path:String):Dynamic
	{
		var content = PipelineCacheTools.loadJson(path);
		return PipelineCacheTools.hasManifestVersion(content, MANIFEST_VERSION) ? content : null;
	}

	private static function buildEntryRecord(sourcePath:String, relativePath:String, stagedRoot:String, msdfEnabled:Bool, toolchain:FontToolchain,
			output:FontPipelineOutput, quietTools:Bool, previousEntry:Dynamic, expectedFiles:Map<String, Bool>):Dynamic
	{
		var normalizedRelative = PathTools.normalize(relativePath);
		var stagedSourcePath = PathTools.join(stagedRoot, normalizedRelative);
		expectedFiles.set(normalizedRelative, true);

		var sourceState = PipelineCacheTools.getFileState(sourcePath);
		var previousSourceState:Dynamic = previousEntry != null ? Reflect.field(previousEntry, "sourceState") : null;
		var previousSourceHash:String = previousEntry != null ? Std.string(Reflect.field(previousEntry, "sourceHash")) : null;
		if (previousSourceHash == "null") previousSourceHash = null;
		var sourceHash = PipelineCacheTools.resolveFileHash(sourcePath, sourceState, previousSourceState, previousSourceHash);
		var canReuseStagedSource = FileSystem.exists(stagedSourcePath)
			&& previousEntry != null
			&& previousSourceHash == sourceHash;
		if (!canReuseStagedSource)
		{
			copyFile(sourcePath, stagedSourcePath);
		}

		var generatedMsdf:Dynamic = null;
		if (isFontFile(sourcePath))
		{
			if (msdfEnabled)
			{
				var plan = buildMsdfPlan(sourcePath, normalizedRelative, stagedRoot, toolchain);
				expectedFiles.set(plan.imageRelative, true);
				expectedFiles.set(plan.jsonRelative, true);
				var previousMsdf:Dynamic = previousEntry != null ? Reflect.field(previousEntry, "msdf") : null;
				var cacheKey = sourceHash + "|" + plan.toolSignature + "|" + plan.settingsKey;
				var canReuseMsdf = previousMsdf != null
					&& Std.string(Reflect.field(previousMsdf, "cacheKey")) == cacheKey
					&& FileSystem.exists(plan.imageAbsolute)
					&& FileSystem.exists(plan.jsonAbsolute);
				if (canReuseMsdf)
				{
					output.reusedMsdfCount++;
					generatedMsdf = {
						type: "msdf",
						image: plan.imageRelative,
						json: plan.jsonRelative,
						cacheKey: cacheKey
					};
				}
				else if (toolchain != null && toolchain.msdfAtlasGen != null)
				{
					generatedMsdf = generateMsdfCompanion(sourcePath, normalizedRelative, stagedRoot, toolchain, output, cacheKey, quietTools);
				}
				else
				{
					output.warnings.push("MSDF tool unavailable while processing `" + normalizedRelative + "`. Embedded font MSDF companions were skipped.");
				}
			}
		}

		return {
			path: normalizedRelative,
			source: PathTools.normalize(sourcePath),
			sourceState: sourceState.toDynamic(),
			sourceHash: sourceHash,
			msdf: generatedMsdf
		};
	}

	private static function generateMsdfCompanion(sourcePath:String, relativePath:String, stagedRoot:String, toolchain:FontToolchain,
			output:FontPipelineOutput, cacheKey:String, quietTools:Bool):Dynamic
	{
		var plan = buildMsdfPlan(sourcePath, relativePath, stagedRoot, toolchain);
		var exitCode = runTool(plan.executable, plan.args, quietTools);
		if (exitCode != 0 || !FileSystem.exists(plan.imageAbsolute) || !FileSystem.exists(plan.jsonAbsolute))
		{
			output.warnings.push("Failed to generate MSDF companion assets for `" + relativePath + "`.");
			return null;
		}

		output.generatedMsdf.push(new GeneratedFontMsdfAsset(relativePath, plan.imageRelative, plan.jsonRelative));
		return {
			type: "msdf",
			image: plan.imageRelative,
			json: plan.jsonRelative,
			cacheKey: cacheKey
		};
	}

	private static function buildMsdfPlan(sourcePath:String, relativePath:String, stagedRoot:String, toolchain:FontToolchain):FontMsdfBuildPlan
	{
		var baseRelative = haxe.io.Path.withoutExtension(relativePath);
		var imageRelative = PathTools.normalize(baseRelative + ".msdf.png");
		var jsonRelative = PathTools.normalize(baseRelative + ".msdf.json");
		var imageAbsolute = PathTools.join(stagedRoot, imageRelative);
		var jsonAbsolute = PathTools.join(stagedRoot, jsonRelative);
		var charsetAbsolute = ensureMsdfUnicodeCharsetFile();
		var args:Array<String> = [
			"-font", sourcePath,
			"-charset", charsetAbsolute,
			"-and",
			"-font", sourcePath,
			"-allglyphs"
		];
		var settingsKey = "msdf|size=" + MSDF_ATLAS_SIZE + "|pxrange=" + MSDF_PIXEL_RANGE + "|yorigin=bottom|pots=1|unicodeVariant=1|allglyphVariant=1|charset=bmp-visible";
		args = args.concat([
			"-type", "msdf",
			"-size", Std.string(MSDF_ATLAS_SIZE),
			"-pxrange", Std.string(MSDF_PIXEL_RANGE),
			"-yorigin", "bottom",
			"-pots",
			"-imageout", imageAbsolute,
			"-json", jsonAbsolute
		]);
		PathTools.ensureDirectory(haxe.io.Path.directory(imageAbsolute));
		PathTools.ensureDirectory(haxe.io.Path.directory(jsonAbsolute));

		return new FontMsdfBuildPlan(
			imageRelative,
			jsonRelative,
			imageAbsolute,
			jsonAbsolute,
			toolchain != null ? toolchain.msdfAtlasGen : null,
			toolchain != null ? toolchain.msdfAtlasGen : null,
			args,
			settingsKey
		);
	}

	private static function ensureMsdfUnicodeCharsetFile():String
	{
		var charsetPath = PathTools.join(PathTools.join(Sys.getCwd(), ".graphaxe"), "msdf-unicode-bmp.charset.txt");
		if (FileSystem.exists(charsetPath)) return charsetPath;

		PathTools.ensureDirectory(haxe.io.Path.directory(charsetPath));
		var output = new StringBuf();
		var first = true;
		for (codePoint in 0x20...0xD800)
		{
			if (!first) output.add(",");
			output.add("0x");
			output.add(StringTools.hex(codePoint));
			first = false;
		}
		for (codePoint in 0xE000...0xFFFE)
		{
			if (!first) output.add(",");
			output.add("0x");
			output.add(StringTools.hex(codePoint));
			first = false;
		}
		File.saveContent(charsetPath, output.toString());
		return charsetPath;
	}

	private static function buildPreviousEntryMap(previousManifest:Dynamic):StringMap<Dynamic>
	{
		var results = new StringMap<Dynamic>();
		if (previousManifest == null) return results;

		var entries:Array<Dynamic> = cast Reflect.field(previousManifest, "entries");
		for (entry in (entries != null ? entries : []))
		{
			if (entry == null) continue;
			var path = Reflect.field(entry, "path");
			if (path == null) continue;
			results.set(PathTools.normalize(Std.string(path)), entry);
		}

		return results;
	}

	private static function containsFontSources(path:String):Bool
	{
		if (!FileSystem.exists(path)) return false;
		if (!FileSystem.isDirectory(path)) return isFontFile(path);

		for (entry in FileSystem.readDirectory(path))
		{
			var fullPath = PathTools.join(path, entry);
			if (FileSystem.isDirectory(fullPath))
			{
				if (containsFontSources(fullPath)) return true;
			}
			else if (isFontFile(fullPath))
			{
				return true;
			}
		}

		return false;
	}

	private static function shouldInclude(asset:AssetRule, rootDirectory:String, filePath:String, directoryRule:Bool):Bool
	{
		var relativePath = PathTools.relative(rootDirectory, filePath);
		var relativeRuntime = directoryRule
			? normalizeLogicalSegment(relativePath)
			: normalizeLogicalSegment(haxe.io.Path.withoutDirectory(filePath));
		if (!matchesInclude(asset.include, relativeRuntime)) return false;
		if (matchesAny(asset.exclude, relativeRuntime)) return false;
		return true;
	}

	private static function collectFiles(root:String):Array<String>
	{
		var results:Array<String> = [];
		var normalizedRoot = PathTools.normalize(root);
		collectFilesInto(normalizedRoot, results);
		results.sort(Reflect.compare);
		return results;
	}

	private static function collectFilesInto(directory:String, results:Array<String>):Void
	{
		for (entry in FileSystem.readDirectory(directory))
		{
			var fullPath = PathTools.join(directory, entry);
			if (FileSystem.isDirectory(fullPath))
			{
				collectFilesInto(fullPath, results);
			}
			else results.push(fullPath);
		}
	}

	private static function copyFile(sourcePath:String, destinationPath:String):Void
	{
		PathTools.ensureDirectory(haxe.io.Path.directory(destinationPath));
		File.saveBytes(destinationPath, File.getBytes(sourcePath));
	}

	private static function recreateDirectory(path:String):Void
	{
		if (FileSystem.exists(path))
		{
			deletePath(path);
		}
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

	private static function buildRootDirectoryName(index:Int, asset:AssetRule):String
	{
		return index + "-" + sanitizeSegment(asset.rename != null && asset.rename.length > 0 ? asset.rename : asset.source);
	}

	private static function sanitizeSegment(value:String):String
	{
		var normalized = PathTools.normalize(value);
		var output = new StringBuf();
		var pendingDash = false;
		for (index in 0...normalized.length)
		{
			var code = normalized.charCodeAt(index);
			var isLetter = (code >= "A".code && code <= "Z".code) || (code >= "a".code && code <= "z".code);
			var isDigit = code >= "0".code && code <= "9".code;
			if (isLetter || isDigit)
			{
				if (pendingDash && output.length > 0) output.add("-");
				output.add(String.fromCharCode(code >= "A".code && code <= "Z".code ? code + 32 : code));
				pendingDash = false;
			}
			else pendingDash = true;
		}
		var text = output.toString();
		return text.length > 0 ? text : "fonts";
	}

	private static function matchesInclude(patterns:Array<String>, path:String):Bool
	{
		if (patterns == null || patterns.length == 0) return true;
		for (pattern in patterns)
		{
			if (matchesPattern(pattern, path)) return true;
		}
		return false;
	}

	private static function matchesAny(patterns:Array<String>, path:String):Bool
	{
		if (patterns == null || patterns.length == 0) return false;
		for (pattern in patterns)
		{
			if (matchesPattern(pattern, path)) return true;
		}
		return false;
	}

	private static function matchesPattern(pattern:String, path:String):Bool
	{
		if (pattern == null || pattern.length == 0) return false;
		var regex = "^" + globToRegex(normalizeLogicalSegment(pattern)) + "$";
		return new EReg(regex, "").match(normalizeLogicalSegment(path));
	}

	private static function globToRegex(pattern:String):String
	{
		var output = new StringBuf();
		var index = 0;
		while (index < pattern.length)
		{
			var char = pattern.charAt(index);
			if (char == "*")
			{
				var isDouble = index + 1 < pattern.length && pattern.charAt(index + 1) == "*";
				output.add(isDouble ? ".*" : "[^/]*");
				index += isDouble ? 2 : 1;
				continue;
			}

			if ("\\.[]{}()+-^$?|".indexOf(char) >= 0) output.add("\\");
			output.add(char);
			index++;
		}
		return output.toString();
	}

	private static function normalizeLogicalSegment(path:String):String
	{
		var normalized = StringTools.replace(path, "\\", "/");
		while (StringTools.startsWith(normalized, "/")) normalized = normalized.substr(1);
		while (StringTools.endsWith(normalized, "/")) normalized = normalized.substr(0, normalized.length - 1);
		return normalized;
	}

	private static function isFontFile(path:String):Bool
	{
		var ext = haxe.io.Path.extension(path).toLowerCase();
		return ext == "ttf" || ext == "otf" || ext == "ttc" || ext == "otc";
	}

	private static function pruneUnexpectedFiles(rootDirectory:String, expectedFiles:Map<String, Bool>):Void
	{
		if (!FileSystem.exists(rootDirectory) || !FileSystem.isDirectory(rootDirectory)) return;

		for (filePath in collectFiles(rootDirectory))
		{
			var relativePath = PathTools.normalize(PathTools.relative(rootDirectory, filePath));
			if (!expectedFiles.exists(relativePath))
			{
				deletePath(filePath);
			}
		}

		pruneEmptyDirectories(rootDirectory, true);
	}

	private static function pruneUnexpectedRoots(rootDirectory:String, expectedRoots:Map<String, Bool>):Void
	{
		if (!FileSystem.exists(rootDirectory) || !FileSystem.isDirectory(rootDirectory)) return;

		for (entry in FileSystem.readDirectory(rootDirectory))
		{
			var fullPath = PathTools.join(rootDirectory, entry);
			if (!expectedRoots.exists(PathTools.normalize(entry)))
			{
				deletePath(fullPath);
			}
		}
	}

	private static function pruneEmptyDirectories(path:String, keepRoot:Bool = false):Bool
	{
		if (!FileSystem.exists(path) || !FileSystem.isDirectory(path)) return false;

		for (entry in FileSystem.readDirectory(path))
		{
			var fullPath = PathTools.join(path, entry);
			if (FileSystem.isDirectory(fullPath))
			{
				pruneEmptyDirectories(fullPath, false);
			}
		}

		if (keepRoot) return false;
		if (FileSystem.readDirectory(path).length == 0)
		{
			FileSystem.deleteDirectory(path);
			return true;
		}

		return false;
	}

	private static function runTool(executable:String, args:Array<String>, quiet:Bool = false):Int
	{
		var ext = haxe.io.Path.extension(executable).toLowerCase();
		if (ext == "cmd" || ext == "bat")
		{
			var nativeArgs:Array<String> = [];
			for (argument in args)
			{
				if (argument == null) continue;
				if (StringTools.startsWith(argument, "-")) nativeArgs.push(argument);
				else nativeArgs.push(argument.indexOf("/") >= 0 ? StringTools.replace(argument, "/", "\\") : argument);
			}
			if (quiet)
			{
				var result = ProcessTools.capture(StringTools.replace(executable, "/", "\\"), nativeArgs);
				if (result.code != 0)
				{
					if (result.stdout != null && result.stdout.length > 0) Sys.print(result.stdout);
					if (result.stderr != null && result.stderr.length > 0) Sys.print(result.stderr);
				}
				return result.code;
			}
			return ProcessTools.run(StringTools.replace(executable, "/", "\\"), nativeArgs);
		}
		if (quiet)
		{
			var result = ProcessTools.capture(executable, args);
			if (result.code != 0)
			{
				if (result.stdout != null && result.stdout.length > 0) Sys.print(result.stdout);
				if (result.stderr != null && result.stderr.length > 0) Sys.print(result.stderr);
			}
			return result.code;
		}
		return ProcessTools.run(executable, args);
	}

	private static function isEmbeddedMsdfDisabledByEnvironment():Bool
	{
		var value = Sys.getEnv("GRAPHAXE_DISABLE_EMBEDDED_MSDF");
		if (value == null) return false;
		var normalized = StringTools.trim(value).toLowerCase();
		return normalized == "1" || normalized == "true" || normalized == "yes" || normalized == "on";
	}

	private static inline function isEmbeddedMsdfDisabledByCompileDefine():Bool
	{
		return #if graphaxe_disable_embedded_msdf true #else false #end;
	}
}

@:dox(hide)
class FontPipelineOutput
{
	public var asset:AssetRule;
	public var exportSource:String;
	public var files:Array<String> = [];
	public var generatedMsdf:Array<GeneratedFontMsdfAsset> = [];
	public var manifestPath:String;
	public var msdfEnabled:Bool = false;
	public var reusedMsdfCount:Int = 0;
	public var rootDirectory:String;
	public var warnings:Array<String> = [];

	public function new() {}
}

@:dox(hide)
class GeneratedFontMsdfAsset
{
	public var fontRelativePath:String;
	public var imageRelativePath:String;
	public var jsonRelativePath:String;

	public function new(fontRelativePath:String, imageRelativePath:String, jsonRelativePath:String)
	{
		this.fontRelativePath = PathTools.normalize(fontRelativePath);
		this.imageRelativePath = PathTools.normalize(imageRelativePath);
		this.jsonRelativePath = PathTools.normalize(jsonRelativePath);
	}
}

private class FontMsdfBuildPlan
{
	public var args:Array<String>;
	public var executable:String;
	public var imageAbsolute:String;
	public var imageRelative:String;
	public var jsonAbsolute:String;
	public var jsonRelative:String;
	public var settingsKey:String;
	public var toolId:String;
	public var toolSignature:String;

	public function new(imageRelative:String, jsonRelative:String, imageAbsolute:String, jsonAbsolute:String, executable:String, toolId:String, args:Array<String>,
			settingsKey:String)
	{
		this.args = args != null ? args : [];
		this.executable = executable;
		this.imageAbsolute = PathTools.normalize(imageAbsolute);
		this.imageRelative = PathTools.normalize(imageRelative);
		this.jsonAbsolute = PathTools.normalize(jsonAbsolute);
		this.jsonRelative = PathTools.normalize(jsonRelative);
		this.settingsKey = settingsKey;
		this.toolId = toolId;
		this.toolSignature = PipelineCacheTools.buildToolSignature(executable);
	}
}

private class FontToolchain
{
	public var msdfAtlasGen:String;

	public function new() {}

	public static function discover(cwd:String):FontToolchain
	{
		var toolchain = new FontToolchain();
		var searchRoots = resolveSearchRoots(cwd);
		toolchain.msdfAtlasGen = resolveTool(searchRoots, "GRAPHAXE_MSDF_ATLAS_GEN", [
			"tools/font-tools/msdf-atlas-gen/bin/msdf-atlas-gen.exe",
			"tools/font-tools/msdf-atlas-gen/bin/msdf-atlas-gen",
			"tools/font-tools/msdf-atlas-gen/msdf-atlas-gen.exe",
			"tools/font-tools/msdf-atlas-gen/msdf-atlas-gen"
		], ["msdf-atlas-gen.exe", "msdf-atlas-gen"]);
		return toolchain;
	}

	private static function resolveTool(searchRoots:Array<String>, envName:String, localCandidates:Array<String>, pathCandidates:Array<String>):String
	{
		var fromEnv = Sys.getEnv(envName);
		if (fromEnv != null && fromEnv.length > 0 && FileSystem.exists(fromEnv)) return PathTools.normalize(fromEnv);

		for (root in searchRoots)
		{
			for (candidate in localCandidates)
			{
				var absolute = PathTools.toAbsolute(root, candidate);
				if (FileSystem.exists(absolute)) return absolute;
			}
		}

		for (candidate in pathCandidates)
		{
			var resolved = resolveFromPath(candidate);
			if (resolved != null) return resolved;
		}

		return null;
	}

	private static function resolveSearchRoots(cwd:String):Array<String>
	{
		var results:Array<String> = [];
		var normalizedCwd = cwd != null && cwd.length > 0 ? PathTools.normalize(cwd) : null;
		if (normalizedCwd != null && normalizedCwd.length > 0)
		{
			results.push(normalizedCwd);
		}

		try
		{
			var graphaxeRoot = PathTools.normalize(ToolEnvironment.getGraphaxeRoot());
			if (graphaxeRoot.length > 0 && results.indexOf(graphaxeRoot) == -1)
			{
				results.push(graphaxeRoot);
			}
		}
		catch (_:Dynamic) {}

		return results;
	}

	private static function resolveFromPath(command:String):String
	{
		var finder = Sys.systemName() == "Windows" ? "where" : "which";
		try
		{
			var result = ProcessTools.capture(finder, [command]);
			if (result.code != 0) return null;
			for (line in result.stdout.split("\n"))
			{
				var trimmed = StringTools.trim(line);
				if (trimmed.length == 0) continue;
				if (FileSystem.exists(trimmed)) return PathTools.normalize(trimmed);
			}
		}
		catch (_:Dynamic) {}
		return null;
	}
}




