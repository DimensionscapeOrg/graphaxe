package gx.tools.build.internal;

import gx.assets._internal.AssetPackIndex;
import gx.build.BuildCondition;
import gx.build.ProjectSpec.AssetCatalogMode;
import gx.build.ProjectSpec.AssetPackaging;
import gx.build.ProjectSpec.AssetRule;
import gx.tools.build.internal.GeneratedAssetCatalogWriter.PackedTextureManifest;
import haxe.io.Bytes;
import haxe.io.Path;
import haxe.crypto.Sha256;
import sys.FileSystem;
import sys.io.File;

@:dox(hide)
class AssetPackBuilder
{
	public static inline final DEFINE = "asset_packs";
	private static inline final PACK_DIRECTORY = "_graphaxe/packs";

	public static function prepare(project:ResolvedProject, target:String, tokens:Map<String, Bool>):Void
	{
		project.assetPacks = [];
		project.packedAssetRules.clear();
		project.packedAssetOutput = usesPackedOutput(target, tokens);
		if (target == null || !tokens.exists(DEFINE)) return;

		var groups:Map<String, AssetPackGroup> = new Map();
		var claimed:Map<String, String> = new Map();
		for (rule in project.assets)
		{
			if (rule.packName == null || !BuildCondition.isActive(rule.condition, tokens)) continue;
			if (!project.packedAssetOutput)
				throw new BuildError("Graphaxe asset packs currently require a desktop target.");
			validateRule(rule);
			var files = collectRuleFiles(project, rule);
			if (files.length == 0) continue;
			var archive = archiveName(rule);
			var group = groups.get(archive);
			if (group == null)
			{
				group = new AssetPackGroup(rule.condition);
				groups.set(archive, group);
			}
			for (file in files)
			{
				validatePackFile(file);
				var path = collisionKey(target, file.runtimePath);
				if (claimed.exists(path))
					throw new BuildError("Multiple rules pack asset path `" + file.runtimePath + "`.");
				claimed.set(path, rule.packName);
				group.files.push(file);
			}
			project.packedAssetRules.set(rule, true);
		}

		if (claimed.keys().hasNext())
		{
			for (rule in project.assets)
			{
				if (project.packedAssetRules.exists(rule) || rule.packaging == AssetPackaging.EXTERNAL
					|| !BuildCondition.isActive(rule.condition, tokens)) continue;
				for (file in collectRuleFiles(project, rule))
				{
					if (claimed.exists(collisionKey(target, file.runtimePath))
						|| StringTools.startsWith(file.runtimePath.toLowerCase(), PACK_DIRECTORY + "/"))
						throw new BuildError("Loose asset rule `" + rule.source + "` overlaps shipping pack output at `" + file.runtimePath + "`.");
				}
			}
		}

		var names = [for (name in groups.keys()) name];
		names.sort(Reflect.compare);
		for (name in names)
		{
			var group = groups.get(name);
			var files = group.files;
			var runtimePath = PACK_DIRECTORY + "/" + name + ".gxpack";
			var sourcePath = PathTools.join(project.cwd, "graphaxe-build/asset-packs/" + target + "/" + name + ".gxpack");
			writePack(sourcePath, files);
			project.assetPacks.push(new AssetPackOutput(sourcePath, runtimePath, [for (file in files) file.runtimePath], group.condition));
		}
	}

	// Keep guarded assets in separate physical archives so Lime can apply the original
	// guard even if its project defines are changed by an include or a downstream build.
	private static function archiveName(rule:AssetRule):String
	{
		var condition = BuildCondition.clone(rule.condition);
		if (condition == null || (condition.ifTokens.length == 0 && condition.unlessTokens.length == 0)) return rule.packName;
		condition.ifTokens.sort(Reflect.compare);
		condition.unlessTokens.sort(Reflect.compare);
		var signature = condition.ifTokens.join(" ") + "|" + condition.unlessTokens.join(" ");
		return rule.packName + "/" + Sha256.encode(signature).substr(0, 16);
	}

	public static function usesPackedOutput(target:String, tokens:Map<String, Bool>):Bool
	{
		return (target == "windows" || target == "linux" || target == "mac") && tokens.exists(DEFINE);
	}

	private static function validateRule(rule:AssetRule):Void
	{
		if (!~/^[a-z0-9][a-z0-9_-]{0,63}$/.match(rule.packName))
			throw new BuildError("Invalid asset pack name `" + rule.packName + "`. Use lowercase letters, digits, hyphens or underscores.");
		if (~/^(con|prn|aux|nul|com[0-9]|lpt[0-9])$/.match(rule.packName))
			throw new BuildError("Asset pack name `" + rule.packName + "` is reserved on Windows.");
		if (rule.packaging != AssetPackaging.COPY || rule.catalogMode != AssetCatalogMode.TYPED)
			throw new BuildError("Asset pack rule `" + rule.source + "` requires COPY packaging and a typed catalog.");
	}

	private static function collisionKey(target:String, path:String):String
	{
		return target == "linux" ? path : path.toLowerCase();
	}

	private static function validatePackFile(file:AssetPackFile):Void
	{
		var path = file.runtimePath;
		if (PathTools.isAbsolute(path) || StringTools.startsWith(path.toLowerCase(), PACK_DIRECTORY + "/"))
			throw new BuildError("Invalid shipping pack asset path `" + path + "`.");
		for (segment in path.split("/"))
		{
			if (segment == "" || StringTools.startsWith(segment, "."))
				throw new BuildError("Cannot pack hidden or invalid asset path `" + path + "`. Exclude it from the rule.");
		}
		if (needsLooseFile(file.sourcePath) || needsLooseFile(path))
			throw new BuildError("Asset `" + path + "` needs loose font or media packaging. Use a separate asset rule.");
	}

	private static function needsLooseFile(path:String):Bool
	{
		return switch (Path.extension(path).toLowerCase())
		{
			case "ttf", "otf", "ttc", "woff", "woff2", "mp3", "ogg", "wav", "flac", "aac", "m4a", "opus", "mp4", "webm", "mov", "mkv", "ogv", "avi":
				true;
			default: false;
		};
	}

	private static function collectRuleFiles(project:ResolvedProject, rule:AssetRule):Array<AssetPackFile>
	{
		var files:Array<AssetPackFile> = [];
		var source = GeneratedAssetCatalogWriter.resolveProcessedSourcePath(project, rule);
		if (!FileSystem.exists(source)) return files;
		var directory = FileSystem.isDirectory(source);
		var root = directory ? source : Path.directory(source);
		var runtimeBase = GeneratedAssetCatalogWriter.resolveRuntimeBase(rule);
		var manifestPath = project.processedAssetManifestPaths.get(rule);
		if (rule.texturePack != null && rule.texturePack.mode == "packed" && manifestPath != null)
		{
			var manifest = PackedTextureManifest.parse(manifestPath);
			for (entry in manifest.entries)
			{
				for (variant in entry.variants)
					files.push(new AssetPackFile(PathTools.join(root, variant.path), PackedTextureManifest.runtimePath(variant, runtimeBase, directory)));
			}
		}
		else
		{
			for (path in (directory ? GeneratedAssetCatalogWriter.collectFiles(source) : [source]))
			{
				var relative = PathTools.relative(root, path);
				if (!GeneratedAssetCatalogWriter.matchesInclude(rule.include, relative) || GeneratedAssetCatalogWriter.matchesAny(rule.exclude, relative))
					continue;
				files.push(new AssetPackFile(path, directory ? PathTools.join(runtimeBase, relative) : runtimeBase));
			}
		}
		return files;
	}

	private static function writePack(path:String, files:Array<AssetPackFile>):Void
	{
		if (files.length == 0 || files.length > AssetPackIndex.MAX_ENTRIES) throw new BuildError("Invalid Graphaxe asset pack entry count.");
		files.sort(function(a, b) return Reflect.compare(a.runtimePath, b.runtimePath));
		var offset:Float = AssetPackIndex.HEADER_SIZE + files.length * AssetPackIndex.RECORD_SIZE;
		var keys:Map<String, Bool> = new Map();
		for (file in files)
		{
			offset = Math.ceil(offset / 16) * 16.0;
			var size:Float = FileSystem.stat(file.sourcePath).size;
			if (size < 0 || offset + size > AssetPackIndex.MAX_SIZE)
				throw new BuildError("Asset pack exceeds the 2 GiB limit. Split it into smaller packs.");
			if (keys.exists(file.key)) throw new BuildError("Asset pack ID collision for `" + file.runtimePath + "`.");
			keys.set(file.key, true);
			file.offset = Std.int(offset);
			file.length = Std.int(size);
			offset += size;
		}
		PathTools.ensureDirectory(Path.directory(path));
		var temporary = path + ".tmp";
		var output = File.write(temporary, true);
		try
		{
			output.writeString(AssetPackIndex.MAGIC);
			output.writeInt32(files.length);
			output.writeInt32(Std.int(offset));
			for (file in files)
			{
				output.write(Bytes.ofHex(file.key));
				output.writeInt32(file.offset);
				output.writeInt32(file.length);
			}
			var buffer = Bytes.alloc(65536);
			for (file in files)
			{
				while (output.tell() < file.offset) output.writeByte(0);
				var input = File.read(file.sourcePath, true);
				try
				{
					var remaining = file.length;
					while (remaining > 0)
					{
						var count = remaining < buffer.length ? remaining : buffer.length;
						input.readFullBytes(buffer, 0, count);
						output.writeFullBytes(buffer, 0, count);
						remaining -= count;
					}
					var hasExtraBytes = true;
					try input.readByte() catch (_:haxe.io.Eof) hasExtraBytes = false;
					if (hasExtraBytes)
						throw new BuildError("Asset size changed or exceeds the pack limit: `" + file.sourcePath + "`.");
				}
				catch (error:Dynamic) { input.close(); throw error; }
				input.close();
			}
		}
		catch (error:Dynamic)
		{
			output.close();
			FileSystem.deleteFile(temporary);
			throw error;
		}
		output.close();
		try FileSystem.rename(temporary, path) catch (error:Dynamic)
		{
			FileSystem.deleteFile(temporary);
			throw error;
		}
	}
}

@:dox(hide)
class AssetPackOutput
{
	public final sourcePath:String;
	public final runtimePath:String;
	public final entries:Array<String>;
	public final condition:BuildCondition;

	public function new(sourcePath:String, runtimePath:String, entries:Array<String>, condition:BuildCondition)
	{
		this.sourcePath = sourcePath;
		this.runtimePath = runtimePath;
		this.entries = entries;
		this.condition = condition;
	}
}

private class AssetPackGroup
{
	public final files:Array<AssetPackFile> = [];
	public final condition:BuildCondition;

	public function new(condition:BuildCondition) this.condition = condition;
}

private class AssetPackFile
{
	public final sourcePath:String;
	public final runtimePath:String;
	public final key:String;
	public var offset:Int;
	public var length:Int;

	public function new(sourcePath:String, runtimePath:String)
	{
		this.sourcePath = sourcePath;
		this.runtimePath = runtimePath;
		this.key = AssetPackIndex.key(runtimePath);
	}
}
