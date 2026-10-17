package gx.tools.build.internal;

import haxe.Json;
import sys.FileSystem;
import sys.io.File;
import gx.assets.AssetKind;
import gx.build.BuildCondition;
import gx.build.ProjectSpec.AssetCatalogMode;
import gx.build.ProjectSpec.AssetRule;
import gx.tools.build.internal.GeneratedAssetCatalogWriter.AssetPathTools;

@:dox(hide)
class ManifestPipelineBuilder
{
	public static inline final MANIFEST_VERSION:Int = 1;
	public static inline final MANIFEST_RUNTIME_PATH:String = "_graphaxe/graphaxe-manifest.json";

	public static function prepare(resolved:ResolvedProject, ?target:String, ?extraDefineNames:Array<String>):Array<ManifestPipelineOutput>
	{
		var outputs:Array<ManifestPipelineOutput> = [];
		var rootDirectory = PathTools.join(resolved.cwd, ResolvedProject.MANIFEST_BUILD_PATH);
		PathTools.ensureDirectory(rootDirectory);
		var expectedRootNames:Map<String, Bool> = new Map();
		var activeTokens = resolved.buildActiveTokens(target, extraDefineNames);
		var rootIndex = 0;

		for (asset in resolved.assets)
		{
			if (asset == null || asset.catalogMode != AssetCatalogMode.MANIFEST) continue;
			if (!BuildCondition.isActive(asset.condition, activeTokens)) continue;

			var sourceAbsolute = resolveInputSourcePath(resolved, asset);
			if (!FileSystem.exists(sourceAbsolute) || !FileSystem.isDirectory(sourceAbsolute)) continue;

			var rootName = buildRootDirectoryName(rootIndex++, asset);
			var stagedRoot = PathTools.join(rootDirectory, rootName);
			expectedRootNames.set(PathTools.relative(rootDirectory, stagedRoot), true);

			var output = stageAssetRoot(resolved, asset, sourceAbsolute, stagedRoot);
			resolved.processedAssetSources.set(asset, output.exportSource);
			resolved.processedAssetManifestPaths.set(asset, output.manifestPath);
			outputs.push(output);
		}

		pruneUnexpectedRoots(rootDirectory, expectedRootNames);
		return outputs;
	}

	private static function stageAssetRoot(resolved:ResolvedProject, asset:AssetRule, sourceAbsolute:String, stagedRoot:String):ManifestPipelineOutput
	{
		PathTools.ensureDirectory(stagedRoot);

		var output = new ManifestPipelineOutput();
		output.asset = asset;
		output.rootDirectory = stagedRoot;
		output.exportSource = stagedRoot;
		output.manifestPath = PathTools.join(stagedRoot, MANIFEST_RUNTIME_PATH);

		var runtimeRoot = resolveRuntimeBase(asset);
		var logicalRoot = resolveLogicalRoot(asset, runtimeRoot);
		if (logicalRoot.length == 0)
		{
			throw new BuildError("Manifest-backed asset root `" + asset.source
				+ "` resolved to an empty logical catalog path. Set `rename` or `namespace` so the root can be referenced safely.");
		}

		var expectedFiles:Map<String, Bool> = new Map();
		var manifestEntries:Array<Dynamic> = [];
		var nodesByPath:Map<String, ManifestNodeRecord> = new Map();
		var rootNode = new ManifestNodeRecord("", "");
		nodesByPath.set("", rootNode);

		for (filePath in collectFiles(sourceAbsolute))
		{
			var relativePath = PathTools.relative(sourceAbsolute, filePath);
			var normalizedRelative = AssetPathTools.normalize(relativePath);
			if (normalizedRelative == MANIFEST_RUNTIME_PATH) continue;
			if (!shouldInclude(asset, normalizedRelative)) continue;

			var stagedPath = PathTools.join(stagedRoot, normalizedRelative);
			copyFile(filePath, stagedPath);
			expectedFiles.set(normalizedRelative, true);
			output.files.push(normalizedRelative);
			manifestEntries.push({
				logicalPath: normalizedRelative,
				runtimePath: PathTools.join(runtimeRoot, normalizedRelative),
				kind: classifyKind(filePath)
			});
			appendNode(nodesByPath, normalizedRelative);
		}

		for (entry in manifestEntries)
		{
			var logicalPath = Std.string(Reflect.field(entry, "logicalPath"));
			var node = nodesByPath.get(logicalPath);
			if (node != null) node.entryPath = logicalPath;
		}

		output.files.sort(Reflect.compare);
		manifestEntries.sort(function(left:Dynamic, right:Dynamic)
		{
			return Reflect.compare(Std.string(Reflect.field(left, "logicalPath")), Std.string(Reflect.field(right, "logicalPath")));
		});

		var manifestNodes:Array<Dynamic> = [];
		for (node in sortNodes(nodesByPath))
		{
			node.children.sort(Reflect.compare);
			manifestNodes.push({
				path: node.path,
				name: node.name,
				entryPath: node.entryPath,
				children: node.children.copy()
			});
		}

		PathTools.ensureDirectory(haxe.io.Path.directory(output.manifestPath));
		File.saveContent(output.manifestPath, Json.stringify({
			version: MANIFEST_VERSION,
			logicalRoot: logicalRoot,
			runtimeRoot: runtimeRoot,
			files: output.files,
			entries: manifestEntries,
			nodes: manifestNodes
		}, null, "  "));
		expectedFiles.set(MANIFEST_RUNTIME_PATH, true);

		pruneUnexpectedFiles(stagedRoot, expectedFiles);
		return output;
	}

	private static function resolveInputSourcePath(resolved:ResolvedProject, asset:AssetRule):String
	{
		var processed = resolved.processedAssetSources != null ? resolved.processedAssetSources.get(asset) : null;
		if (processed != null && processed.length > 0)
		{
			return PathTools.toAbsolute(resolved.cwd, processed);
		}
		return PathTools.toAbsolute(resolved.cwd, asset.source);
	}

	private static function resolveRuntimeBase(asset:AssetRule):String
	{
		return PathTools.normalize(asset.rename != null && asset.rename.length > 0 ? asset.rename : asset.source);
	}

	private static function resolveLogicalRoot(asset:AssetRule, runtimeBase:String):String
	{
		if (asset.namespace != null && asset.namespace.length > 0) return AssetPathTools.normalize(asset.namespace);
		var logical = AssetPathTools.normalize(runtimeBase);
		if (logical == "assets") return "";
		if (StringTools.startsWith(logical, "assets/")) logical = logical.substr("assets/".length);
		return logical;
	}

	private static function appendNode(nodesByPath:Map<String, ManifestNodeRecord>, logicalPath:String):Void
	{
		var currentPath = "";
		var current = nodesByPath.get("");
		for (segment in logicalPath.split("/"))
		{
			var nextPath = currentPath.length > 0 ? currentPath + "/" + segment : segment;
			var child = nodesByPath.get(nextPath);
			if (child == null)
			{
				child = new ManifestNodeRecord(segment, nextPath);
				nodesByPath.set(nextPath, child);
			}
			if (current.children.indexOf(nextPath) == -1) current.children.push(nextPath);
			current = child;
			currentPath = nextPath;
		}
	}

	private static function sortNodes(nodesByPath:Map<String, ManifestNodeRecord>):Array<ManifestNodeRecord>
	{
		var results:Array<ManifestNodeRecord> = [];
		for (node in nodesByPath) results.push(node);
		results.sort(function(left, right)
		{
			if (left.path == "") return -1;
			if (right.path == "") return 1;
			return Reflect.compare(left.path, right.path);
		});
		return results;
	}

	private static function shouldInclude(asset:AssetRule, relativePath:String):Bool
	{
		if (!matchesInclude(asset.include, relativePath)) return false;
		return !matchesAny(asset.exclude, relativePath);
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
		var regex = "^" + globToRegex(AssetPathTools.normalize(pattern)) + "$";
		return new EReg(regex, "").match(AssetPathTools.normalize(path));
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

	private static function classifyKind(path:String):AssetKind
	{
		return switch (haxe.io.Path.extension(path).toLowerCase())
		{
			case "json": AssetKind.JSON;
			case "xml", "pex", "fnt": AssetKind.XML;
			case "txt", "md", "glsl", "vert", "frag", "svg", "obj", "mtl", "gltf": AssetKind.TEXT;
			case "png", "jpg", "jpeg", "gif", "webp", "dds", "ktx", "ktx2": AssetKind.TEXTURE;
			case "mp3", "ogg", "wav": AssetKind.SOUND;
			default: AssetKind.BYTES;
		};
	}

	private static function copyFile(sourcePath:String, destinationPath:String):Void
	{
		PathTools.ensureDirectory(haxe.io.Path.directory(destinationPath));
		File.copy(sourcePath, destinationPath);
	}

	private static function collectFiles(directory:String):Array<String>
	{
		var results:Array<String> = [];
		for (entry in FileSystem.readDirectory(directory))
		{
			var fullPath = PathTools.join(directory, entry);
			if (FileSystem.isDirectory(fullPath))
			{
				for (child in collectFiles(fullPath)) results.push(child);
			}
			else results.push(PathTools.normalize(fullPath));
		}
		results.sort(Reflect.compare);
		return results;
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
		return text.length > 0 ? text : "root";
	}

	private static function pruneUnexpectedRoots(rootDirectory:String, expectedRootNames:Map<String, Bool>):Void
	{
		if (!FileSystem.exists(rootDirectory)) return;
		for (entry in FileSystem.readDirectory(rootDirectory))
		{
			if (expectedRootNames.exists(entry)) continue;
			deletePath(PathTools.join(rootDirectory, entry));
		}
	}

	private static function pruneUnexpectedFiles(rootDirectory:String, expectedFiles:Map<String, Bool>):Void
	{
		if (!FileSystem.exists(rootDirectory)) return;
		for (filePath in collectFiles(rootDirectory))
		{
			var relativePath = PathTools.relative(rootDirectory, filePath);
			var normalizedRelative = AssetPathTools.normalize(relativePath);
			if (expectedFiles.exists(normalizedRelative)) continue;
			deletePath(filePath);
		}

		pruneEmptyDirectories(rootDirectory);
	}

	private static function pruneEmptyDirectories(directory:String):Void
	{
		if (!FileSystem.exists(directory) || !FileSystem.isDirectory(directory)) return;
		for (entry in FileSystem.readDirectory(directory))
		{
			var child = PathTools.join(directory, entry);
			if (FileSystem.isDirectory(child)) pruneEmptyDirectories(child);
		}

		if (FileSystem.readDirectory(directory).length == 0) FileSystem.deleteDirectory(directory);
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
			if (FileSystem.exists(path)) FileSystem.deleteDirectory(path);
		}
		else FileSystem.deleteFile(path);
	}
}

@:dox(hide)
class ManifestPipelineOutput
{
	public var asset:AssetRule;
	public var exportSource:String;
	public var files:Array<String> = [];
	public var manifestPath:String;
	public var rootDirectory:String;

	public function new() {}
}

private class ManifestNodeRecord
{
	public var children:Array<String> = [];
	public var entryPath:String = null;
	public var name:String;
	public var path:String;

	public function new(name:String, path:String)
	{
		this.name = name;
		this.path = path;
	}
}
