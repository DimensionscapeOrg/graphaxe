package gx.tools.build.internal;

import haxe.Json;
import haxe.ds.StringMap;
import sys.FileSystem;
import sys.io.File;
import sys.thread.Lock;
import sys.thread.Mutex;
import sys.thread.Thread;
import gx.assets.PackedTextureVariantFamily;
import gx.build.ProjectSpec.AssetCatalogMode;
import gx.build.ProjectSpec.AssetPackaging;
import gx.build.ProjectSpec.AssetTextureMode;
import gx.build.ProjectSpec.PackedTextureProfile;
import gx.build.ProjectSpec.AssetRule;
import gx.tools.build.internal.ProcessTools.ProcessResult;

@:dox(hide)
@:allow(gx.tools.build.internal.PicturePipelineBuilder)
@:allow(gx.tools.build.internal.PictureSetBuilder)
class TexturePipelineBuilder
{
	private static inline final MANIFEST_VERSION:Int = 4;

	public static function prepare(resolved:ResolvedProject, ?target:String, ?includePackedVariants:Bool = true, ?quietTools:Bool = false,
			?jobCount:Int = 1):Array<TexturePipelineOutput>
	{
		var outputs:Array<TexturePipelineOutput> = [];
		var rootDirectory = PathTools.join(PathTools.join(resolved.cwd, ResolvedProject.TEXTURE_BUILD_PATH), targetCacheSegment(target));
		var cacheDirectory = resolveCacheDirectory(resolved.cwd, target);
		PathTools.ensureDirectory(PathTools.join(resolved.cwd, ".graphaxe"));
		PathTools.ensureDirectory(rootDirectory);
		PathTools.ensureDirectory(cacheDirectory);
		var toolchain:TextureToolchain = null;
		var expectedRootNames:Map<String, Bool> = [];
		var expectedCacheFiles:Map<String, Bool> = [];

		var rootIndex = 0;
		for (asset in resolved.assets)
		{
			if (asset == null || asset.texturePack == null || asset.texturePack.mode != AssetTextureMode.PACKED) continue;
			var sourceAbsolute = PathTools.toAbsolute(resolved.cwd, asset.source);
			if (!FileSystem.exists(sourceAbsolute)) continue;
			if (asset.texturePack.cook && (asset.catalogMode == AssetCatalogMode.MANIFEST || asset.packaging == AssetPackaging.EXTERNAL))
				throw new BuildError("Cooked texture rule `" + asset.source + "` needs typed catalog entries and COPY or EMBED packaging.");
			validatePackedAssetSource(resolved, asset, sourceAbsolute);
			if (toolchain == null) toolchain = TextureToolchain.discover(resolved.cwd);

			var rootName = buildRootDirectoryName(rootIndex++, asset);
			var stagedRoot = PathTools.join(rootDirectory, rootName);
			var cacheManifestPath = PathTools.join(cacheDirectory, rootName + ".json");
			expectedRootNames.set(PathTools.relative(rootDirectory, stagedRoot), true);
			expectedCacheFiles.set(PathTools.relative(cacheDirectory, cacheManifestPath), true);
			var output = stageAssetRoot(resolved, asset, sourceAbsolute, stagedRoot, cacheManifestPath, toolchain, target, includePackedVariants, quietTools,
				jobCount);
			resolved.processedAssetSources.set(asset, output.exportSource);
			resolved.processedAssetManifestPaths.set(asset, output.manifestPath);
			outputs.push(output);
		}

		pruneUnexpectedRoots(rootDirectory, expectedRootNames);
		pruneUnexpectedFiles(cacheDirectory, expectedCacheFiles);

		return outputs;
	}

	private static function validatePackedAssetSource(resolved:ResolvedProject, asset:AssetRule, sourceAbsolute:String):Void
	{
		var reasons:Array<String> = [];
		if (isInsideGeneratedOutputRoot(resolved.cwd, sourceAbsolute) && !resolved.pictureSets.exists(asset))
		{
			reasons.push("it points inside GraphAxe-generated output (`.graphaxe` or `graphaxe-build`)");
		}

		if (FileSystem.isDirectory(sourceAbsolute))
		{
			if (looksLikeSplitCutManifestRoot(sourceAbsolute))
			{
				reasons.push("it looks like a post-processed split-frame cut tree (`manifest.json` with atlas frame metadata)");
			}
			if (FileSystem.exists(PathTools.join(sourceAbsolute, "graphaxe-textures.json")))
			{
				reasons.push("it already contains a GraphAxe packed texture manifest (`graphaxe-textures.json`)");
			}
			if (FileSystem.exists(PathTools.join(sourceAbsolute, "_graphaxe")))
			{
				reasons.push("it already contains generated packed variants (`_graphaxe/`)");
			}
		}

		if (reasons.length == 0) return;

		var displayPath = describeSourcePath(resolved.cwd, asset, sourceAbsolute);
		throw new BuildError("Packed texture asset root `" + displayPath
			+ "` is not a valid `AssetTextureMode.PACKED` source because " + joinReasons(reasons)
			+ ". Use `AssetTextureMode.RAW` for generated or post-processed asset trees, or point the rule at the original authored textures instead.");
	}

	private static function isInsideGeneratedOutputRoot(cwd:String, sourceAbsolute:String):Bool
	{
		var relative = PathTools.normalize(PathTools.relative(cwd, sourceAbsolute));
		if (relative.length == 0 || relative == "." || StringTools.startsWith(relative, "../")) return false;
		return relative == ".graphaxe"
			|| relative == "graphaxe-build"
			|| StringTools.startsWith(relative, ".graphaxe/")
			|| StringTools.startsWith(relative, "graphaxe-build/");
	}

	private static function looksLikeSplitCutManifestRoot(sourceAbsolute:String):Bool
	{
		var manifestPath = PathTools.join(sourceAbsolute, "manifest.json");
		if (!FileSystem.exists(manifestPath) || FileSystem.isDirectory(manifestPath)) return false;

		try
		{
			var content:Dynamic = Json.parse(File.getContent(manifestPath));
			if (content == null) return false;

			var atlas = Reflect.field(content, "atlas");
			var frames:Array<Dynamic> = cast Reflect.field(content, "frames");
			var animations:Dynamic = Reflect.field(content, "animations");
			if (atlas == null || frames == null || animations == null) return false;
			if (frames.length == 0) return true;

			var first = frames[0];
			return first != null
				&& Reflect.field(first, "file") != null
				&& Reflect.field(first, "sourceRect") != null
				&& Reflect.field(first, "frameRect") != null;
		}
		catch (_:Dynamic)
		{
			return false;
		}
	}

	private static function describeSourcePath(cwd:String, asset:AssetRule, sourceAbsolute:String):String
	{
		var relative = PathTools.normalize(PathTools.relative(cwd, sourceAbsolute));
		if (relative != "." && !StringTools.startsWith(relative, "../") && relative != sourceAbsolute)
		{
			return relative;
		}
		return asset != null && asset.source != null && asset.source.length > 0 ? asset.source : sourceAbsolute;
	}

	private static function joinReasons(reasons:Array<String>):String
	{
		if (reasons == null || reasons.length == 0) return "it is invalid";
		if (reasons.length == 1) return reasons[0];
		if (reasons.length == 2) return reasons[0] + " and " + reasons[1];

		var prefix = reasons.copy();
		var last = prefix.pop();
		return prefix.join(", ") + ", and " + last;
	}

	private static function stageAssetRoot(resolved:ResolvedProject, asset:AssetRule, sourceAbsolute:String, stagedRoot:String, cacheManifestPath:String,
			toolchain:TextureToolchain, target:String, includePackedVariants:Bool, quietTools:Bool, jobCount:Int):TexturePipelineOutput
	{
		PathTools.ensureDirectory(stagedRoot);

		var output = new TexturePipelineOutput();
		output.asset = asset;
		output.rootDirectory = stagedRoot;
		output.manifestPath = cacheManifestPath;
		output.exportSource = FileSystem.isDirectory(sourceAbsolute) ? stagedRoot : PathTools.join(stagedRoot, haxe.io.Path.withoutDirectory(sourceAbsolute));
		var previousManifest:Dynamic = loadPreviousManifest(output.manifestPath);
		var previousEntries = buildPreviousEntryMap(previousManifest);
		var expectedFiles:Map<String, Bool> = [];
		var pendingJobs:Array<PendingTextureVariantJob> = [];

		var files:Array<String> = [];
		var entryRecords:Array<Dynamic> = [];
		var targetFamilies = resolveFamilies(asset, target);
		if (!includePackedVariants) targetFamilies = [];
		if (asset.texturePack.cook)
		{
			targetFamilies.push(PackedTextureVariantFamily.RGBA8_KTX2);
		}
		if (FileSystem.isDirectory(sourceAbsolute))
		{
			for (filePath in collectFiles(sourceAbsolute))
			{
				var relativePath = PathTools.relative(sourceAbsolute, filePath);
				if (!shouldInclude(asset, sourceAbsolute, filePath, true)) continue;
				files.push(PathTools.normalize(relativePath));
				entryRecords.push(buildEntryRecord(asset, filePath, relativePath, stagedRoot, targetFamilies, toolchain, output, includePackedVariants, quietTools,
					previousEntries.get(PathTools.normalize(relativePath)), expectedFiles, pendingJobs));
			}
		}
		else
		{
			if (shouldInclude(asset, haxe.io.Path.directory(sourceAbsolute), sourceAbsolute, false))
			{
				var relativePath = haxe.io.Path.withoutDirectory(sourceAbsolute);
				files.push(PathTools.normalize(relativePath));
				entryRecords.push(buildEntryRecord(asset, sourceAbsolute, relativePath, stagedRoot, targetFamilies, toolchain, output, includePackedVariants, quietTools,
					previousEntries.get(PathTools.normalize(relativePath)), expectedFiles, pendingJobs));
			}
		}

		runPendingJobs(pendingJobs, quietTools, jobCount);
		compactVariantArrays(entryRecords);

		files.sort(Reflect.compare);
		entryRecords.sort(function(left:Dynamic, right:Dynamic) return Reflect.compare(Std.string(Reflect.field(left, "path")), Std.string(Reflect.field(right, "path"))));
		PathTools.ensureDirectory(haxe.io.Path.directory(output.manifestPath));
		File.saveContent(output.manifestPath, Json.stringify({
			version: MANIFEST_VERSION,
			source: asset.source,
			rename: asset.rename,
			mode: asset.texturePack.mode,
			profile: asset.texturePack.profile,
			keepRawFallback: asset.texturePack.keepRawFallback,
			target: target,
			files: files,
			entries: entryRecords,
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

	private static function resolveCacheDirectory(cwd:String, target:String):String
	{
		return PathTools.join(PathTools.join(cwd, ResolvedProject.TEXTURE_CACHE_PATH), targetCacheSegment(target));
	}

	private static function targetCacheSegment(target:String):String
	{
		return target != null && target.length > 0 ? sanitizeSegment(target) : "all";
	}

	private static function buildEntryRecord(asset:AssetRule, sourcePath:String, relativePath:String, stagedRoot:String, targetFamilies:Array<PackedTextureVariantFamily>,
			toolchain:TextureToolchain, output:TexturePipelineOutput, includePackedVariants:Bool, quietTools:Bool, previousEntry:Dynamic,
			expectedFiles:Map<String, Bool>, pendingJobs:Array<PendingTextureVariantJob>):Dynamic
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

		var variants:Array<Dynamic> = [];
		var cookPng = haxe.io.Path.extension(sourcePath).toLowerCase() == "png" && asset.texturePack.cook;

		if (isTextureSource(sourcePath))
		{
			for (family in targetFamilies)
			{
				if (family == PackedTextureVariantFamily.RGBA8_KTX2 && haxe.io.Path.extension(sourcePath).toLowerCase() != "png") continue;
				var plan = buildVariantPlan(sourcePath, normalizedRelative, stagedRoot, family, toolchain, asset.texturePack.mipmaps);
				if (plan == null)
				{
					continue;
				}

				expectedFiles.set(plan.relativeOutput, true);
				var previousVariant:Dynamic = findPreviousVariant(previousEntry, family);
				var variantCacheKey = sourceHash + "|" + family + "|" + plan.toolSignature + "|" + plan.settingsKey;
				var canReuseVariant = previousVariant != null
					&& Std.string(Reflect.field(previousVariant, "cacheKey")) == variantCacheKey
					&& FileSystem.exists(plan.absoluteOutput);
				if (canReuseVariant)
				{
					output.reusedVariantCount++;
					variants.push({
						family: family,
						path: plan.relativeOutput,
						generated: true,
						tool: plan.toolId,
						cacheKey: variantCacheKey
					});
				}
				else if (plan.executable != null)
				{
					var variantIndex = variants.length;
					variants.push(null);
					pendingJobs.push(new PendingTextureVariantJob(pendingJobs.length, output, normalizedRelative, family, plan, variantCacheKey, variants, variantIndex));
				}
				else
				{
					output.warnings.push("Missing encoder for " + family + " while processing `" + normalizedRelative + "`.");
				}
			}
		}

		if (!cookPng || asset.texturePack.keepRawFallback)
		{
			variants.push({
				family: PackedTextureVariantFamily.RAW,
				path: normalizedRelative,
				generated: false
			});
		}

		return {
			path: normalizedRelative,
			source: PathTools.normalize(sourcePath),
			sourceState: sourceState.toDynamic(),
			sourceHash: sourceHash,
			variants: variants
		};
	}

	private static function buildVariantPlan(sourcePath:String, relativePath:String, stagedRoot:String, family:PackedTextureVariantFamily,
			toolchain:TextureToolchain, mipmaps:Bool):TextureVariantBuildPlan
	{
		return switch (family)
		{
			case PackedTextureVariantFamily.RGBA8_KTX2:
				if (toolchain.ktx == null)
					throw new BuildError("Cooking `" + sourcePath + "` requires Khronos KTX-Software. Put its native `ktx` executable on PATH or set GRAPHAXE_KTX.");
				// Assign, do not convert: preserve the byte values and sampling semantics of today's PNG path.
				// A future explicit color-managed profile must be distinct from this byte-preserving cook.
				var relativeOutput = PathTools.join("_graphaxe/variants/rgba8", relativePath + ".ktx2");
				var absoluteOutput = PathTools.join(stagedRoot, relativeOutput);
				PathTools.ensureDirectory(haxe.io.Path.directory(absoluteOutput));
				var args = ["create", "--format", "R8G8B8A8_UNORM", "--assign-tf", "linear", "--assign-primaries", "none",
					"--assign-texcoord-origin", "top-left"];
				if (mipmaps) args.push("--generate-mipmap");
				args.push(sourcePath); args.push(absoluteOutput);
				new TextureVariantBuildPlan(family, relativeOutput, absoluteOutput, toolchain.ktx, toolchain.ktx, args,
					"rgba8-byte-preserving-ktx2-v1-mips-" + mipmaps);
			case PackedTextureVariantFamily.ASTC:
				var executable = toolchain.astcenc;
				var relativeOutput = PathTools.join("_graphaxe/variants/astc", swapExtension(relativePath, "ktx"));
				var absoluteOutput = PathTools.join(stagedRoot, relativeOutput);
				PathTools.ensureDirectory(haxe.io.Path.directory(absoluteOutput));
				if (executable == null) new TextureVariantBuildPlan(family, relativeOutput, absoluteOutput, null, null, [], "astc-6x6-medium");
				else
				{
					new TextureVariantBuildPlan(family, relativeOutput, absoluteOutput, executable, executable,
						["-cl", sourcePath, absoluteOutput, "6x6", "-medium"], "astc-6x6-medium");
				}
			case PackedTextureVariantFamily.BC7:
				var executable = toolchain.compressonator;
				var relativeOutput = PathTools.join("_graphaxe/variants/bc7", swapExtension(relativePath, "dds"));
				var absoluteOutput = PathTools.join(stagedRoot, relativeOutput);
				PathTools.ensureDirectory(haxe.io.Path.directory(absoluteOutput));
				if (executable == null) new TextureVariantBuildPlan(family, relativeOutput, absoluteOutput, null, null, [], "bc7");
				else
				{
					new TextureVariantBuildPlan(family, relativeOutput, absoluteOutput, executable, executable,
						["-fd", "BC7", sourcePath, absoluteOutput], "bc7");
				}
			case PackedTextureVariantFamily.RAW:
				null;
			case _:
				null;
		}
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

	private static function findPreviousVariant(previousEntry:Dynamic, family:PackedTextureVariantFamily):Dynamic
	{
		if (previousEntry == null) return null;
		var rawVariants:Array<Dynamic> = cast Reflect.field(previousEntry, "variants");
		if (rawVariants == null) return null;

		var familyName = Std.string(family);
		for (variant in rawVariants)
		{
			if (variant == null) continue;
			if (Std.string(Reflect.field(variant, "family")) == familyName && Reflect.field(variant, "generated") == true)
			{
				return variant;
			}
		}

		return null;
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
		return text.length > 0 ? text : "textures";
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

	private static function isTextureSource(path:String):Bool
	{
		var ext = haxe.io.Path.extension(path).toLowerCase();
		return ext == "png" || ext == "jpg" || ext == "jpeg";
	}

	private static function swapExtension(path:String, extension:String):String
	{
		return haxe.io.Path.withoutExtension(path) + "." + extension;
	}

	private static function runTool(executable:String, args:Array<String>, quiet:Bool = false):Int
	{
		rejectBatchExecutable(executable);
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

	private static function captureTool(executable:String, args:Array<String>):ProcessResult
	{
		rejectBatchExecutable(executable);
		return ProcessTools.capture(executable, args);
	}

	private static function rejectBatchExecutable(executable:String):Void
	{
		if (executable == null) return;
		var ext = haxe.io.Path.extension(executable).toLowerCase();
		if (ext == "cmd" || ext == "bat")
		{
			throw new BuildError("Refusing to invoke batch script `" + executable
				+ "` as a texture tool. Point GRAPHAXE_ASTCENC/GRAPHAXE_COMPRESSONATOR/GRAPHAXE_KTX at a native executable instead of a `.cmd`/`.bat` wrapper (batch wrappers are an argument-injection risk).");
		}
	}

	private static function runPendingJobs(jobs:Array<PendingTextureVariantJob>, quietTools:Bool, requestedJobCount:Int):Void
	{
		if (jobs == null || jobs.length == 0) return;

		var workerCount = resolveWorkerCount(requestedJobCount, jobs.length);
		var results:Array<PendingTextureVariantJobResult> = [];

		if (workerCount <= 1)
		{
			for (job in jobs)
			{
				results.push(executePendingJob(job));
			}
		}
		else
		{
			var nextIndex = 0;
			var queueMutex = new Mutex();
			var resultMutex = new Mutex();
			var completion = new Lock();

			for (_ in 0...workerCount)
			{
				Thread.create(function()
				{
					while (true)
					{
						var job:PendingTextureVariantJob = null;
						queueMutex.acquire();
						if (nextIndex < jobs.length)
						{
							job = jobs[nextIndex];
							nextIndex++;
						}
						queueMutex.release();

						if (job == null) break;

						var result = executePendingJob(job);
						resultMutex.acquire();
						results.push(result);
						resultMutex.release();
					}

					completion.release();
				});
			}

			for (_ in 0...workerCount) completion.wait();
		}

		results.sort(function(left:PendingTextureVariantJobResult, right:PendingTextureVariantJobResult)
		{
			return left.job.order - right.job.order;
		});

		for (result in results)
		{
			applyPendingJobResult(result, quietTools);
		}
	}

	private static function resolveWorkerCount(requestedJobCount:Int, jobCount:Int):Int
	{
		var requested = requestedJobCount > 0 ? requestedJobCount : 1;
		return jobCount < requested ? jobCount : requested;
	}

	private static function executePendingJob(job:PendingTextureVariantJob):PendingTextureVariantJobResult
	{
		try
		{
			var result = job.family == PackedTextureVariantFamily.RGBA8_KTX2 ? executeCook(job.plan) : captureTool(job.plan.executable, job.plan.args);
			return new PendingTextureVariantJobResult(job, result.code, result.stdout, result.stderr, FileSystem.exists(job.plan.absoluteOutput));
		}
		catch (error:Dynamic)
		{
			return new PendingTextureVariantJobResult(job, -1, null, Std.string(error) + "\n", false);
		}
	}

	private static function executeCook(plan:TextureVariantBuildPlan):ProcessResult
	{
		// Validate before replacing an artifact that an earlier successful build may still reference.
		var temporaryPath = plan.absoluteOutput + ".pending.ktx2";
		if (FileSystem.exists(temporaryPath)) FileSystem.deleteFile(temporaryPath);
		var args = plan.args.copy();
		args[args.length - 1] = temporaryPath;
		try
		{
			var result = captureTool(plan.executable, args);
			if (result.code == 0)
			{
				var input = new gx.assets._internal.FileAssetSource(temporaryPath);
				try
				{
					var reader = new gx.textures.Ktx2Reader(input);
					if (reader.family != PackedTextureVariantFamily.RAW || reader.supercompressed)
						throw new BuildError("Expected uncompressed RGBA8 KTX2 for `" + plan.relativeOutput + "`.");
				}
				catch (error:Dynamic) { input.close(); throw error; }
				input.close();
				FileSystem.rename(temporaryPath, plan.absoluteOutput);
			}
			else if (FileSystem.exists(temporaryPath)) FileSystem.deleteFile(temporaryPath);
			return result;
		}
		catch (error:Dynamic)
		{
			if (FileSystem.exists(temporaryPath)) FileSystem.deleteFile(temporaryPath);
			throw error;
		}
	}

	private static function applyPendingJobResult(result:PendingTextureVariantJobResult, quietTools:Bool):Void
	{
		var job = result.job;
		if (result.exitCode == 0 && result.outputExists)
		{
			var variant = new GeneratedTextureVariant(job.family, job.plan.relativeOutput, job.plan.toolId);
			job.variants[job.variantIndex] = {
				family: variant.family,
				path: variant.relativePath,
				generated: true,
				tool: variant.toolId,
				cacheKey: job.cacheKey
			};
			job.output.generatedVariants.push(variant);
			return;
		}

		if (result.stdout != null && result.stdout.length > 0) Sys.print(result.stdout);
		if (result.stderr != null && result.stderr.length > 0) Sys.print(result.stderr);
		job.output.warnings.push("Failed to generate " + job.family + " variant for `" + job.relativePath + "`.");
		if (job.family == PackedTextureVariantFamily.RGBA8_KTX2)
			throw new BuildError("Failed to cook `" + job.relativePath + "` with Khronos KTX-Software.");
	}

	private static function compactVariantArrays(entryRecords:Array<Dynamic>):Void
	{
		for (entry in entryRecords)
		{
			if (entry == null) continue;
			var variants:Array<Dynamic> = cast Reflect.field(entry, "variants");
			if (variants == null) continue;

			var compact:Array<Dynamic> = [];
			for (variant in variants)
			{
				if (variant != null) compact.push(variant);
			}
			Reflect.setField(entry, "variants", compact);
		}
	}

	private static function resolveFamilies(asset:AssetRule, target:String):Array<PackedTextureVariantFamily>
	{
		var profile = asset != null && asset.texturePack != null ? asset.texturePack.profile : PackedTextureProfile.SMART;
		return switch (profile)
		{
			case PackedTextureProfile.MOBILE: [PackedTextureVariantFamily.ASTC];
			case PackedTextureProfile.DESKTOP: [PackedTextureVariantFamily.BC7];
			case PackedTextureProfile.MOBILE_AND_DESKTOP: resolveFamiliesForTarget(target, [PackedTextureVariantFamily.ASTC, PackedTextureVariantFamily.BC7]);
			case PackedTextureProfile.SMART, _:
				if (target == null || target.length == 0) [PackedTextureVariantFamily.ASTC, PackedTextureVariantFamily.BC7];
				else if (isMobileTarget(target) || isWebTarget(target)) [PackedTextureVariantFamily.ASTC];
				else if (isDesktopTarget(target)) [PackedTextureVariantFamily.BC7];
				else [];
		}
	}

	private static function resolveFamiliesForTarget(target:String, all:Array<PackedTextureVariantFamily>):Array<PackedTextureVariantFamily>
	{
		if (target == null || target.length == 0) return all.copy();
		if (isMobileTarget(target) || isWebTarget(target))
		{
			var mobile:Array<PackedTextureVariantFamily> = [];
			for (family in all) if (family == PackedTextureVariantFamily.ASTC && mobile.indexOf(family) == -1) mobile.push(family);
			return mobile;
		}
		if (isDesktopTarget(target))
		{
			var desktop:Array<PackedTextureVariantFamily> = [];
			for (family in all) if (family == PackedTextureVariantFamily.BC7 && desktop.indexOf(family) == -1) desktop.push(family);
			return desktop;
		}
		return [];
	}

	private static function isMobileTarget(target:String):Bool
	{
		return target == "android" || target == "ios";
	}

	private static function isWebTarget(target:String):Bool
	{
		return target == "html5";
	}

	private static function isDesktopTarget(target:String):Bool
	{
		return target == "windows" || target == "mac" || target == "linux";
	}
}

@:dox(hide)
class TexturePipelineOutput
{
	public var asset:AssetRule;
	public var exportSource:String;
	public var generatedVariants:Array<GeneratedTextureVariant> = [];
	public var manifestPath:String;
	public var reusedVariantCount:Int = 0;
	public var rootDirectory:String;
	public var warnings:Array<String> = [];

	public function new() {}
}

private class PendingTextureVariantJob
{
	public var order:Int;
	public var output:TexturePipelineOutput;
	public var relativePath:String;
	public var family:PackedTextureVariantFamily;
	public var plan:TextureVariantBuildPlan;
	public var cacheKey:String;
	public var variants:Array<Dynamic>;
	public var variantIndex:Int;

	public function new(order:Int, output:TexturePipelineOutput, relativePath:String, family:PackedTextureVariantFamily, plan:TextureVariantBuildPlan,
			cacheKey:String, variants:Array<Dynamic>, variantIndex:Int)
	{
		this.order = order;
		this.output = output;
		this.relativePath = relativePath;
		this.family = family;
		this.plan = plan;
		this.cacheKey = cacheKey;
		this.variants = variants;
		this.variantIndex = variantIndex;
	}
}

private class PendingTextureVariantJobResult
{
	public var job:PendingTextureVariantJob;
	public var exitCode:Int;
	public var stdout:String;
	public var stderr:String;
	public var outputExists:Bool;

	public function new(job:PendingTextureVariantJob, exitCode:Int, stdout:String, stderr:String, outputExists:Bool)
	{
		this.job = job;
		this.exitCode = exitCode;
		this.stdout = stdout;
		this.stderr = stderr;
		this.outputExists = outputExists;
	}
}

private class TextureToolchain
{
	public var ktx:String;
	public var astcenc:String;
	public var compressonator:String;

	public function new() {}

	public static function discover(cwd:String):TextureToolchain
	{
		var toolchain = new TextureToolchain();
		var searchRoots = resolveSearchRoots(cwd);
		toolchain.ktx = resolveTool(searchRoots, "GRAPHAXE_KTX", [
			"tools/texture-tools/ktx-software/bin/ktx.exe", "tools/texture-tools/ktx-software/bin/ktx"
		], ["ktx.exe", "ktx"]);
		toolchain.astcenc = resolveTool(searchRoots, "GRAPHAXE_ASTCENC", [
			"tools/texture-tools/astcenc/bin/astcenc.exe",
			"tools/texture-tools/astcenc/bin/astcenc",
			"tools/texture-tools/astcenc/astcenc.exe",
			"tools/texture-tools/astcenc/astcenc"
		], ["astcenc.exe", "astcenc"]);
		toolchain.compressonator = resolveTool(searchRoots, "GRAPHAXE_COMPRESSONATOR", [
			"tools/texture-tools/compressonator/bin/CompressonatorCLI.exe",
			"tools/texture-tools/compressonator/bin/compressonatorcli.exe",
			"tools/texture-tools/compressonator/bin/CompressonatorCLI",
			"tools/texture-tools/compressonator/bin/compressonatorcli",
			"tools/texture-tools/compressonator/CompressonatorCLI.exe",
			"tools/texture-tools/compressonator/compressonatorcli.exe",
			"tools/texture-tools/compressonator/CompressonatorCLI",
			"tools/texture-tools/compressonator/compressonatorcli"
		], ["CompressonatorCLI.exe", "compressonatorcli.exe", "CompressonatorCLI", "compressonatorcli"]);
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

@:dox(hide)
class GeneratedTextureVariant
{
	public var family:PackedTextureVariantFamily;
	public var relativePath:String;
	public var toolId:String;

	public function new(family:PackedTextureVariantFamily, relativePath:String, toolId:String)
	{
		this.family = family;
		this.relativePath = PathTools.normalize(relativePath);
		this.toolId = toolId;
	}
}

private class TextureVariantBuildPlan
{
	public var absoluteOutput:String;
	public var args:Array<String>;
	public var executable:String;
	public var family:PackedTextureVariantFamily;
	public var relativeOutput:String;
	public var settingsKey:String;
	public var toolId:String;
	public var toolSignature:String;

	public function new(family:PackedTextureVariantFamily, relativeOutput:String, absoluteOutput:String, executable:String, toolId:String, args:Array<String>, settingsKey:String)
	{
		this.absoluteOutput = PathTools.normalize(absoluteOutput);
		this.args = args != null ? args : [];
		this.executable = executable;
		this.family = family;
		this.relativeOutput = PathTools.normalize(relativeOutput);
		this.settingsKey = settingsKey;
		this.toolId = toolId;
		this.toolSignature = PipelineCacheTools.buildToolSignature(executable);
	}
}
