package gx.tools.build.internal;

import sys.FileSystem;
import sys.io.File;
import gx.assets.AssetCacheHint;
import gx.assets.AssetKind;
import gx.assets.PackedTextureVariantFamily;
import gx.build.BuildCondition;
import gx.build.ProjectSpec.AssetCatalogMode;
import gx.build.ProjectSpec.AssetAtlasMode;
import gx.build.ProjectSpec.AssetBundleSpec;
import gx.build.ProjectSpec.AssetDecoderSpec;
import gx.build.ProjectSpec.AssetDecoderSource;
import gx.build.ProjectSpec.AssetRule;
import gx.tools.build.internal.PicturePipelineBuilder.PictureSet;
import gx.tools.build.internal.PicturePipelineBuilder.PreparedPicture;

@:dox(hide)
@:allow(gx.tools.build.internal.AssetPackBuilder)
@:allow(gx.tools.build.internal.PicturePipelineBuilder)
@:allow(gx.tools.build.internal.PictureSetBuilder)
class GeneratedAssetCatalogWriter
{
	public static function write(resolved:ResolvedProject):Array<String>
	{
		var model = compile(resolved);
		var sourceDirectory = PathTools.join(resolved.cwd, ResolvedProject.GENERATED_SOURCE_PATH);
		var packageDirectory = ensurePackageDirectory(sourceDirectory, model.packageName);
		var outputs = [
			PathTools.join(packageDirectory, "Assets.hx"),
			PathTools.join(packageDirectory, "Bundles.hx"),
			PathTools.join(packageDirectory, "AssetCatalogGenerated.hx")
		];

		File.saveContent(outputs[0], buildAssetsSource(model));
		File.saveContent(outputs[1], buildBundlesSource(model));
		File.saveContent(outputs[2], buildCatalogSource(model));
		return outputs;
	}

	private static function compile(resolved:ResolvedProject):GeneratedAssetCatalogModel
	{
		var packageName = resolved.getAssetCatalogPackage();
		var model = new GeneratedAssetCatalogModel(packageName);
		model.cwd = resolved.cwd;
		model.assetPacks = resolved.assetPacks;
		model.decoders = resolved.assetCatalog != null && resolved.assetCatalog.decoders != null ? resolved.assetCatalog.decoders.copy() : [];
		var packedManifests = loadPackedTextureManifests(resolved);
		var consumed:Map<String, Bool> = new Map();

		for (rule in resolved.assets)
		{
			if (rule == null) continue;
			var sourcePath = resolveProcessedSourcePath(resolved, rule);
			if (!FileSystem.exists(sourcePath)) continue;
			if (rule.catalogMode == AssetCatalogMode.MANIFEST)
			{
				appendManifestRoot(model, resolved, rule, sourcePath);
				continue;
			}
			var pictureSet = resolved.pictureSets.get(rule);
			if (pictureSet != null)
			{
				appendPictureSet(model, resolved, rule, sourcePath, pictureSet, consumed, packedManifests);
				continue;
			}
			if (FileSystem.isDirectory(sourcePath))
			{
				for (filePath in collectFiles(sourcePath))
				{
					if (consumed.exists(filePath)) continue;
					appendRuleFile(model, resolved, rule, sourcePath, filePath, consumed, packedManifests);
				}
			}
			else if (!consumed.exists(sourcePath))
			{
				appendRuleFile(model, resolved, rule, haxe.io.Path.directory(sourcePath), sourcePath, consumed, packedManifests);
			}
		}

		buildNodes(model);
		buildBundles(model, resolved.assetCatalog != null ? resolved.assetCatalog.bundles : null);
		return model;
	}

	private static function loadPackedTextureManifests(resolved:ResolvedProject):haxe.ds.ObjectMap<AssetRule, PackedTextureManifest>
	{
		var manifests:haxe.ds.ObjectMap<AssetRule, PackedTextureManifest> = new haxe.ds.ObjectMap();
		if (resolved == null || resolved.assets == null) return manifests;

		for (rule in resolved.assets)
		{
			if (rule == null || rule.texturePack == null || rule.texturePack.mode != "packed") continue;
			var manifestPath = resolved.processedAssetManifestPaths != null ? resolved.processedAssetManifestPaths.get(rule) : null;
			if ((manifestPath == null || manifestPath.length == 0) && resolved.processedAssetSources != null)
			{
				var stagedSource = resolved.processedAssetSources.get(rule);
				if (stagedSource != null && stagedSource.length > 0)
				{
					var manifestRoot = FileSystem.isDirectory(stagedSource) ? stagedSource : haxe.io.Path.directory(stagedSource);
					manifestPath = PathTools.join(manifestRoot, "graphaxe-textures.json");
				}
			}
			if (manifestPath == null || manifestPath.length == 0 || !FileSystem.exists(manifestPath)) continue;
			manifests.set(rule, PackedTextureManifest.parse(manifestPath));
		}

		return manifests;
	}

	private static function resolveProcessedSourcePath(resolved:ResolvedProject, rule:AssetRule):String
	{
		var stagedSource = resolved.processedAssetSources != null ? resolved.processedAssetSources.get(rule) : null;
		if (stagedSource != null && stagedSource.length > 0)
		{
			return PathTools.toAbsolute(resolved.cwd, stagedSource);
		}

		return PathTools.toAbsolute(resolved.cwd, rule.source);
	}

	private static function appendRuleFile(model:GeneratedAssetCatalogModel, resolved:ResolvedProject, rule:AssetRule, rootDirectory:String, filePath:String, consumed:Map<String, Bool>,
			packedManifests:haxe.ds.ObjectMap<AssetRule, PackedTextureManifest>):Void
	{
		var normalizedFile = PathTools.normalize(filePath);
		var relativePath = PathTools.relative(rootDirectory, normalizedFile);
		if (shouldSkipGeneratedPipelineArtifact(resolved, rule, relativePath))
		{
			return;
		}
		var sourceAbsolute = resolveProcessedSourcePath(resolved, rule);
		var isDirectoryRule = FileSystem.isDirectory(sourceAbsolute);
		var runtimeBase = resolveRuntimeBase(rule);
		var runtimePath = isDirectoryRule ? PathTools.join(runtimeBase, relativePath) : runtimeBase;
		var logicalRoot = resolveLogicalRoot(rule, runtimeBase, isDirectoryRule);
		var relativeRuntime = isDirectoryRule
			? normalizeLogicalSegment(relativePath)
			: normalizeLogicalSegment(haxe.io.Path.withoutDirectory(runtimePath));
		var logicalBasePath = joinLogical(logicalRoot, applyAlias(rule, withoutExtension(relativeRuntime), true));

		if (!matchesInclude(rule.include, relativeRuntime) || matchesAny(rule.exclude, relativeRuntime))
		{
			return;
		}

		var fileExtension = extension(normalizedFile);
		var preferredFontSiblingExists = hasPreferredFontSourceSibling(normalizedFile);
		if (isPreferredFontSourceFile(normalizedFile))
		{
			var fontEntry = addEntry(model, logicalBasePath, AssetKind.FONT, normalizedFile, runtimePath, rule, rule.condition);
			var rawFontEntry = addEntry(model, appendExtensionSuffix(logicalBasePath, fileExtension), AssetKind.BYTES, normalizedFile, runtimePath, rule, rule.condition);
			consumed.set(normalizedFile, true);
			return;
		}

		var bitmapFont = parseBitmapFont(normalizedFile);
		if (bitmapFont != null)
		{
			var imageSourcePath = PathTools.join(haxe.io.Path.directory(normalizedFile), bitmapFont.imagePath);
			if (!FileSystem.exists(imageSourcePath))
			{
				throw new BuildError("Bitmap font `" + PathTools.relative(resolved.cwd, normalizedFile) + "` references missing image `" + bitmapFont.imagePath + "`.");
			}

			var imageRuntimePath = PathTools.join(haxe.io.Path.directory(runtimePath), bitmapFont.imagePath);
			var bitmapFontEntry = addEntry(model, logicalBasePath, AssetKind.BITMAP_FONT, normalizedFile, runtimePath, rule, rule.condition);
			bitmapFontEntry.texturePath = imageRuntimePath;
			bitmapFontEntry.xmlPath = runtimePath;
			applyPackedTextureVariants(bitmapFontEntry, packedManifests.get(rule), PathTools.relative(rootDirectory, imageSourcePath), runtimeBase, isDirectoryRule);
			addEntry(model, appendExtensionSuffix(logicalBasePath, fileExtension), AssetKind.XML, normalizedFile, runtimePath, rule, rule.condition);
			consumed.set(normalizedFile, true);
			return;
		}

		var particleEffect = parseParticleEffect(normalizedFile);
		if (particleEffect != null)
		{
			var imageSourcePath = PathTools.join(haxe.io.Path.directory(normalizedFile), particleEffect.imagePath);
			if (!FileSystem.exists(imageSourcePath))
			{
				throw new BuildError("Particle effect `" + PathTools.relative(resolved.cwd, normalizedFile) + "` references missing image `" + particleEffect.imagePath + "`.");
			}

			var imageRuntimePath = PathTools.join(haxe.io.Path.directory(runtimePath), particleEffect.imagePath);
			var particleEntry = addEntry(model, logicalBasePath, AssetKind.PARTICLE_EFFECT, normalizedFile, runtimePath, rule, rule.condition);
			particleEntry.texturePath = imageRuntimePath;
			particleEntry.xmlPath = runtimePath;
			applyPackedTextureVariants(particleEntry, packedManifests.get(rule), PathTools.relative(rootDirectory, imageSourcePath), runtimeBase, isDirectoryRule);
			addEntry(model, appendExtensionSuffix(logicalBasePath, fileExtension), AssetKind.XML, normalizedFile, runtimePath, rule, rule.condition);
			consumed.set(normalizedFile, true);
			return;
		}

		var fileKind = classifyKind(fileExtension);
		if (fileKind == AssetKind.TEXTURE && hasCompanionAtlasXml(normalizedFile, rule))
		{
			return;
		}

		if (isAtlasCandidate(normalizedFile, rule))
		{
			var atlas = parseAtlas(normalizedFile);
			var imageSourcePath = PathTools.join(haxe.io.Path.directory(normalizedFile), atlas.imagePath);
			if (!FileSystem.exists(imageSourcePath))
			{
				throw new BuildError("Texture atlas `" + PathTools.relative(resolved.cwd, normalizedFile) + "` references missing image `" + atlas.imagePath + "`.");
			}

			var imageRuntimePath = PathTools.join(haxe.io.Path.directory(runtimePath), atlas.imagePath);
			var atlasPath = joinLogical(logicalRoot, applyAlias(rule, withoutExtension(relativeRuntime), true));
			var atlasEntry = addEntry(model, atlasPath, AssetKind.ATLAS, normalizedFile, runtimePath, rule, rule.condition);
			atlasEntry.texturePath = imageRuntimePath;
			atlasEntry.xmlPath = runtimePath;
			applyPackedTextureVariants(atlasEntry, packedManifests.get(rule), PathTools.relative(rootDirectory, imageSourcePath), runtimeBase,
				isDirectoryRule);
			for (subTextureName in atlas.subTextureNames)
			{
				var subTexturePath = joinLogical(atlasPath, normalizeLogicalSegment(subTextureName));
				var subEntry = addEntry(model, subTexturePath, AssetKind.SUB_TEXTURE, normalizedFile, runtimePath, rule, rule.condition);
				subEntry.residentId = atlasEntry.id;
				subEntry.subTextureName = subTextureName;
				subEntry.texturePath = atlasEntry.texturePath;
				subEntry.xmlPath = runtimePath;
			}

			consumed.set(normalizedFile, true);
			consumed.set(PathTools.normalize(imageSourcePath), true);
			return;
		}

		var logicalPath = preferredFontSiblingExists ? appendExtensionSuffix(logicalBasePath, fileExtension) : logicalBasePath;
		var entry = addEntry(model, logicalPath, fileKind, normalizedFile, runtimePath, rule, rule.condition);
		if (fileKind == AssetKind.TEXTURE)
		{
			applyPackedTextureVariants(entry, packedManifests.get(rule), relativePath, runtimeBase, isDirectoryRule);
		}
		var decoder = resolveDecoder(model, logicalPath, entry.kind);
		if (decoder != null)
		{
			entry.decoderSource = mapDecoderSource(decoder.source);
			entry.decoderTypeName = decoder.typeName;
			entry.decoderMethodPath = decoder.methodPath;
		}
		consumed.set(normalizedFile, true);
	}

	/**
	 * Adds a folder whose pictures were prepared. Each picture has the entry its file would have had, whatever it is drawn from
	 * now, so a rule can start or stop preparing its pictures without a change to the code that uses them.
	 */
	private static function appendPictureSet(model:GeneratedAssetCatalogModel, resolved:ResolvedProject, rule:AssetRule, rootDirectory:String,
			set:PictureSet, consumed:Map<String, Bool>, packedManifests:haxe.ds.ObjectMap<AssetRule, PackedTextureManifest>):Void
	{
		var runtimeBase = resolveRuntimeBase(rule);
		var logicalRoot = resolveLogicalRoot(rule, runtimeBase, true);
		var manifest = packedManifests.get(rule);
		var pages:Array<GeneratedAssetEntry> = [];
		for (page in set.pages)
		{
			var xml = PathTools.join(runtimeBase, page + ".xml");
			var entry = addEntry(model, joinLogical(logicalRoot, page), AssetKind.ATLAS, PathTools.join(rootDirectory, page + ".xml"), xml, rule, rule.condition);
			entry.texturePath = PathTools.join(runtimeBase, page + ".png");
			entry.xmlPath = xml;
			applyPackedTextureVariants(entry, manifest, page + ".png", runtimeBase, true);
			pages.push(entry);
		}

		var files:Map<String, GeneratedAssetEntry> = new Map();
		var addFile = function(path:String, stored:String, logicalPath:String):GeneratedAssetEntry
		{
			var entry = addEntry(model, logicalPath, AssetKind.TEXTURE, PathTools.join(set.sourceRoot, path), PathTools.join(runtimeBase, stored), rule,
				rule.condition);
			applyPackedTextureVariants(entry, manifest, stored, runtimeBase, true);
			files.set(stored, entry);
			return entry;
		};
		var pictures:Map<String, PreparedPicture> = [for (picture in set.pictures) picture.path => picture];
		var paths = set.others.concat([for (picture in set.pictures) picture.path]);
		paths.sort(Reflect.compare);
		for (path in paths)
		{
			var picture = pictures.get(path);
			if (picture == null)
			{
				appendRuleFile(model, resolved, rule, rootDirectory, PathTools.join(rootDirectory, path), consumed, packedManifests);
				continue;
			}

			var logicalPath = joinLogical(logicalRoot, applyAlias(rule, withoutExtension(path), true));
			if (hasPreferredFontSourceSibling(PathTools.join(set.sourceRoot, path))) logicalPath = appendExtensionSuffix(logicalPath, extension(path));
			if (picture.page == null && picture.stored == path && picture.frame == null)
			{
				addFile(path, path, logicalPath);
				continue;
			}

			var entry = addEntry(model, logicalPath, AssetKind.SUB_TEXTURE, PathTools.join(set.sourceRoot, path), null, rule, rule.condition);
			if (picture.page != null)
			{
				var page = pages[picture.page];
				entry.residentId = page.id;
				entry.subTextureName = withoutExtension(path);
				entry.runtimePath = page.runtimePath;
				entry.texturePath = page.texturePath;
				entry.xmlPath = page.xmlPath;
				continue;
			}
			var file = files.get(picture.stored);
			if (file == null)
			{
				// What the file keeps isn't a whole picture, so it has no reference of its own
				file = addFile(path, picture.stored, joinLogical(logicalRoot, picture.stored));
				file.hidden = true;
			}
			entry.residentId = file.id;
			entry.runtimePath = file.runtimePath;
			entry.frame = picture.frame;
			entry.flipX = picture.flipX == true;
			entry.flipY = picture.flipY == true;
		}
	}

	private static function appendManifestRoot(model:GeneratedAssetCatalogModel, resolved:ResolvedProject, rule:AssetRule, sourcePath:String):Void
	{
		if (!FileSystem.isDirectory(sourcePath))
		{
			throw new BuildError("Manifest-backed asset root `" + rule.source + "` must resolve to a directory during catalog generation.");
		}

		var runtimeBase = resolveRuntimeBase(rule);
		var logicalRoot = resolveLogicalRoot(rule, runtimeBase, true);
		if (logicalRoot == null || logicalRoot.length == 0)
		{
			throw new BuildError("Manifest-backed asset root `" + rule.source
				+ "` resolved to an empty logical catalog path. Set `rename` or `namespace` so the root can be referenced safely.");
		}

		var manifestSourcePath = PathTools.join(sourcePath, ManifestPipelineBuilder.MANIFEST_RUNTIME_PATH);
		var usingPreparedSource = resolved != null && resolved.processedAssetSources != null && resolved.processedAssetSources.exists(rule);
		if (usingPreparedSource && !FileSystem.exists(manifestSourcePath))
		{
			throw new BuildError("Manifest-backed asset root `" + rule.source + "` did not stage `" + ManifestPipelineBuilder.MANIFEST_RUNTIME_PATH
				+ "`. Run the manifest pipeline before generating the catalog.");
		}

		var entry = addEntry(model, logicalRoot, AssetKind.MANIFEST, manifestSourcePath, runtimeBase, rule, rule.condition);
		entry.manifestPath = PathTools.join(runtimeBase, ManifestPipelineBuilder.MANIFEST_RUNTIME_PATH);
	}

	private static function shouldSkipGeneratedPipelineArtifact(resolved:ResolvedProject, rule:AssetRule, relativePath:String):Bool
	{
		if (resolved == null || rule == null || relativePath == null || relativePath.length == 0) return false;
		if (resolved.processedAssetSources == null || !resolved.processedAssetSources.exists(rule)) return false;
		if (rule.texturePack == null || rule.texturePack.mode != "packed") return false;

		var normalized = AssetPathTools.normalize(relativePath);
		if (normalized.length == 0) return false;
		if (normalized == "graphaxe-textures.json") return true;
		return StringTools.startsWith(normalized, "_graphaxe/");
	}

	private static function addEntry(model:GeneratedAssetCatalogModel, logicalPath:String, kind:AssetKind, sourcePath:String, runtimePath:String, rule:AssetRule,
			condition:BuildCondition):GeneratedAssetEntry
	{
		var sourceRelative = PathTools.relative(model.cwd, sourcePath);
		var normalizedPath = resolveUniqueLogicalPath(model, logicalPath, sourceRelative);
		var existing = model.entryByPath.get(normalizedPath);
		if (existing != null)
		{
			if (existing.sourcePath == sourceRelative && existing.kind == kind) return existing;
			throw new BuildError("Generated asset path collision for `" + normalizedPath + "`. Use namespace or alias overrides to disambiguate.");
		}

		var entry = new GeneratedAssetEntry();
		entry.id = model.entries.length;
		entry.logicalPath = normalizedPath;
		entry.kind = kind;
		entry.sourcePath = sourceRelative;
		entry.runtimePath = runtimePath;
		entry.residentId = entry.id;
		entry.cacheHint = rule.cacheHint;
		entry.condition = BuildCondition.clone(condition);
		model.entries.push(entry);
		model.entryByPath.set(normalizedPath, entry);
		return entry;
	}

	private static function resolveUniqueLogicalPath(model:GeneratedAssetCatalogModel, logicalPath:String, sourceRelative:String):String
	{
		var normalizedPath = AssetPathTools.normalize(logicalPath);
		var existing = model.entryByPath.get(normalizedPath);
		if (existing == null || existing.sourcePath == sourceRelative) return normalizedPath;

		var extension = extension(sourceRelative);
		if (extension == null || extension.length == 0)
		{
			throw new BuildError("Generated asset path collision for `" + normalizedPath + "`. Use namespace or alias overrides to disambiguate.");
		}

		var suffixed = appendExtensionSuffix(normalizedPath, extension);
		existing = model.entryByPath.get(suffixed);
		if (existing == null || existing.sourcePath == sourceRelative) return suffixed;

		throw new BuildError("Generated asset path collision for `" + normalizedPath + "`. Use namespace or alias overrides to disambiguate.");
	}

	private static function appendExtensionSuffix(path:String, extension:String):String
	{
		var normalized = AssetPathTools.normalize(path);
		var lastSlash = normalized.lastIndexOf("/");
		var directory = lastSlash >= 0 ? normalized.substr(0, lastSlash + 1) : "";
		var leaf = lastSlash >= 0 ? normalized.substr(lastSlash + 1) : normalized;
		var suffix = AssetPathTools.toTypeSuffix(extension);
		return directory + leaf + suffix;
	}

	private static function buildNodes(model:GeneratedAssetCatalogModel):Void
	{
		for (entry in model.entries)
		{
			if (entry.hidden) continue;
			var current = model.root;
			for (segment in entry.logicalPath.split("/"))
			{
				current = current.getOrCreate(segment);
			}
			if (current.entry != null)
			{
				throw new BuildError("Generated asset path collision for `" + entry.logicalPath + "`. Use namespace or alias overrides to disambiguate.");
			}
			current.entry = entry;
		}

		model.nodes = [];
		flattenNode(model, model.root);
	}

	private static function applyPackedTextureVariants(asset:GeneratedAssetEntry, manifest:PackedTextureManifest, relativePath:String,
			runtimeBase:String, isDirectoryRule:Bool):Void
	{
		if (manifest == null || relativePath == null || relativePath.length == 0) return;
		var entry = manifest.entries.get(AssetPathTools.normalize(relativePath));
		if (entry == null || entry.variants.length == 0) return;

		var sourceIncluded = false;
		var cookedPath:String = null;
		for (variant in entry.variants)
		{
			var path = PackedTextureManifest.runtimePath(variant, runtimeBase, isDirectoryRule);
			asset.textureVariants.push(new GeneratedPackedTextureVariant(variant.family, path));
			if (variant.family == PackedTextureVariantFamily.RAW) sourceIncluded = true;
			if (variant.family == PackedTextureVariantFamily.RGBA8_KTX2) cookedPath = path;
		}
		if (!sourceIncluded && cookedPath != null)
		{
			if (asset.kind == AssetKind.TEXTURE) asset.runtimePath = cookedPath;
			else asset.texturePath = cookedPath;
		}
	}

	private static function flattenNode(model:GeneratedAssetCatalogModel, node:GeneratedAssetNode):Void
	{
		model.nodes.push(node);
		node.sortChildren();
		for (child in node.children)
		{
			flattenNode(model, child);
		}
	}

	private static function buildBundles(model:GeneratedAssetCatalogModel, configuredBundles:Array<AssetBundleSpec>):Void
	{
		var bundleGetters:Map<String, Bool> = new Map();
		var all = new GeneratedAssetBundle();
		all.id = model.bundles.length;
		all.name = "all";
		all.getterName = "all";
		for (entry in model.entries) all.entryIds.push(entry.id);
		model.bundles.push(all);
		bundleGetters.set(all.getterName, true);

		for (bundle in (configuredBundles != null ? configuredBundles : []))
		{
			if (bundle == null || bundle.name == null || bundle.name.length == 0) continue;
			var generated = new GeneratedAssetBundle();
			generated.id = model.bundles.length;
			generated.name = bundle.name;
			generated.getterName = AssetPathTools.toGetterName(bundle.name);
			if (bundleGetters.exists(generated.getterName))
			{
				throw new BuildError("Generated asset bundle name collision for `" + bundle.name + "`.");
			}
			for (entry in model.entries)
			{
				if (entry.hidden || !matchesInclude(bundle.include, entry.logicalPath)) continue;
				if (matchesAny(bundle.exclude, entry.logicalPath)) continue;
				generated.entryIds.push(entry.id);
			}
			model.bundles.push(generated);
			bundleGetters.set(generated.getterName, true);
		}
	}

	private static function resolveDecoder(model:GeneratedAssetCatalogModel, logicalPath:String, kind:AssetKind):AssetDecoderSpec
	{
		var matches:Array<AssetDecoderSpec> = [];
		for (decoder in (model.decoders != null ? model.decoders : []))
		{
			if (decoder == null || decoder.pattern == null || decoder.pattern.length == 0) continue;
			if (!matchesPattern(decoder.pattern, logicalPath)) continue;
			matches.push(decoder);
		}

		if (matches.length > 1)
		{
			throw new BuildError("Multiple asset decoders matched `" + logicalPath + "`.");
		}

		if (matches.length == 1 && (!supportsDecoderKind(kind) || mapDecoderSource(matches[0].source) != kind))
		{
			throw new BuildError("Asset decoder `" + matches[0].methodPath + "` cannot target `" + logicalPath + "` (" + kind + ").");
		}

		return matches.length == 1 ? matches[0] : null;
	}

	private static function supportsDecoderKind(kind:AssetKind):Bool
	{
		return kind == AssetKind.JSON || kind == AssetKind.TEXT || kind == AssetKind.XML || kind == AssetKind.BYTES;
	}

	private static function resolveRuntimeBase(rule:AssetRule):String
	{
		return PathTools.normalize(rule.rename != null && rule.rename.length > 0 ? rule.rename : rule.source);
	}

	private static function resolveLogicalRoot(rule:AssetRule, runtimeBase:String, isDirectoryRule:Bool):String
	{
		if (rule.namespace != null) return AssetPathTools.normalize(rule.namespace);
		var logical = AssetPathTools.normalize(isDirectoryRule ? runtimeBase : haxe.io.Path.directory(runtimeBase));
		if (logical == ".") logical = "";
		if (logical == "assets") return "";
		if (StringTools.startsWith(logical, "assets/")) logical = logical.substr("assets/".length);
		return logical;
	}

	private static function classifyKind(extension:String):AssetKind
	{
		return switch (extension)
		{
			case "json": AssetKind.JSON;
			case "xml", "pex", "fnt": AssetKind.XML;
			case "txt", "md", "glsl", "vert", "frag", "svg", "obj", "mtl", "gltf": AssetKind.TEXT;
			case "png", "jpg", "jpeg", "gif", "webp", "dds", "ktx", "ktx2": AssetKind.TEXTURE;
			case "mp3", "ogg", "wav": AssetKind.SOUND;
			default: AssetKind.BYTES;
		};
	}

	private static function isPreferredFontSourceFile(filePath:String):Bool
	{
		return switch (extension(filePath))
		{
			case "ttf", "otf": true;
			default: false;
		};
	}

	private static function hasPreferredFontSourceSibling(filePath:String):Bool
	{
		if (isPreferredFontSourceFile(filePath)) return false;
		var basePath = haxe.io.Path.withoutExtension(filePath);
		return FileSystem.exists(basePath + ".ttf") || FileSystem.exists(basePath + ".otf");
	}

	private static function parseBitmapFont(filePath:String):ParsedBitmapFont
	{
		if (extension(filePath) != "fnt") return null;
		try
		{
			var parsed = Xml.parse(File.getContent(filePath));
			var root = parsed.firstElement();
			if (root == null || root.nodeName != "font")
			{
				return null;
			}

			var imagePath:String = null;
			for (pages in root.elementsNamed("pages"))
			{
				for (page in pages.elementsNamed("page"))
				{
					imagePath = page.get("file");
					if (imagePath != null && imagePath.length > 0) break;
				}
				if (imagePath != null && imagePath.length > 0) break;
			}

			if (imagePath == null || imagePath.length == 0)
			{
				imagePath = haxe.io.Path.withoutExtension(haxe.io.Path.withoutDirectory(filePath)) + ".png";
			}

			return new ParsedBitmapFont(imagePath);
		}
		catch (_:Dynamic)
		{
			return null;
		}
	}

	private static function parseParticleEffect(filePath:String):ParsedParticleEffect
	{
		if (extension(filePath) != "pex") return null;
		try
		{
			var parsed = Xml.parse(File.getContent(filePath));
			var root = parsed.firstElement();
			if (root == null || root.nodeName != "particleEmitterConfig")
			{
				return null;
			}

			var imagePath:String = null;
			for (texture in root.elementsNamed("texture"))
			{
				imagePath = texture.get("name");
				if (imagePath != null && imagePath.length > 0) break;
			}

			if (imagePath == null || imagePath.length == 0)
			{
				imagePath = haxe.io.Path.withoutExtension(haxe.io.Path.withoutDirectory(filePath)) + "_particle.png";
			}

			return new ParsedParticleEffect(imagePath);
		}
		catch (_:Dynamic)
		{
			return null;
		}
	}

	private static function hasCompanionAtlasXml(filePath:String, rule:AssetRule):Bool
	{
		if (rule.atlas == AssetAtlasMode.IGNORE) return false;
		var xmlPath = haxe.io.Path.withoutExtension(filePath) + ".xml";
		return FileSystem.exists(xmlPath) && isAtlasCandidate(xmlPath, rule);
	}

	private static function isAtlasCandidate(filePath:String, rule:AssetRule):Bool
	{
		if (extension(filePath) != "xml") return false;
		if (rule.atlas == AssetAtlasMode.IGNORE) return false;
		var xmlText = File.getContent(filePath);
		var parsed = Xml.parse(xmlText);
		var root = parsed.firstElement();
		return root != null && root.nodeName == "TextureAtlas";
	}

	private static function parseAtlas(filePath:String):ParsedAtlas
	{
		var parsed = Xml.parse(File.getContent(filePath));
		var root = parsed.firstElement();
		if (root == null || root.nodeName != "TextureAtlas")
		{
			throw new BuildError("Invalid texture atlas XML `" + filePath + "`.");
		}

		var imagePath = root.get("imagePath");
		if (imagePath == null || imagePath.length == 0)
		{
			imagePath = haxe.io.Path.withoutExtension(haxe.io.Path.withoutDirectory(filePath)) + ".png";
		}

		var subTextures:Array<String> = [];
		for (child in root.elements())
		{
			if (child.nodeName != "SubTexture") continue;
			var name = child.get("name");
			if (name != null && name.length > 0) subTextures.push(name);
		}

		return new ParsedAtlas(imagePath, subTextures);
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

	private static function applyAlias(rule:AssetRule, relativePath:String, isFileEntry:Bool):String
	{
		if (!isFileEntry || rule.alias == null || rule.alias.length == 0) return relativePath;
		var directory = haxe.io.Path.directory(relativePath);
		return directory != null && directory != "." && directory.length > 0 ? PathTools.join(directory, rule.alias) : rule.alias;
	}

	private static function normalizeLogicalSegment(path:String):String
	{
		return AssetPathTools.normalize(StringTools.replace(path, "\\", "/"));
	}

	private static function withoutExtension(path:String):String
	{
		return haxe.io.Path.withoutExtension(path);
	}

	private static function extension(path:String):String
	{
		return haxe.io.Path.extension(path).toLowerCase();
	}

	private static function joinLogical(left:String, right:String):String
	{
		return AssetPathTools.normalize(left != null && left.length > 0 ? PathTools.join(left, right) : right);
	}

	private static function mapDecoderSource(source:AssetDecoderSource):AssetKind
	{
		return switch (source)
		{
			case JSON: AssetKind.JSON;
			case TEXT: AssetKind.TEXT;
			case XML: AssetKind.XML;
			case BYTES: AssetKind.BYTES;
			default: AssetKind.JSON;
		};
	}

	private static function ensurePackageDirectory(sourceDirectory:String, packageName:String):String
	{
		var current = sourceDirectory;
		for (segment in packageName.split("."))
		{
			current = PathTools.join(current, segment);
			PathTools.ensureDirectory(current);
		}
		return current;
	}

	private static function buildAssetsSource(model:GeneratedAssetCatalogModel):String return GeneratedAssetSourceBuilder.buildAssetsSource(model);
	private static function buildBundlesSource(model:GeneratedAssetCatalogModel):String return GeneratedAssetSourceBuilder.buildBundlesSource(model);
	private static function buildCatalogSource(model:GeneratedAssetCatalogModel):String return GeneratedAssetSourceBuilder.buildCatalogSource(model);
}

@:dox(hide)
class ParsedAtlas
{
	public var imagePath:String;
	public var subTextureNames:Array<String>;

	public function new(imagePath:String, subTextureNames:Array<String>)
	{
		this.imagePath = imagePath;
		this.subTextureNames = subTextureNames != null ? subTextureNames.copy() : [];
	}
}

@:dox(hide)
class ParsedBitmapFont
{
	public var imagePath:String;

	public function new(imagePath:String)
	{
		this.imagePath = imagePath;
	}
}

@:dox(hide)
class ParsedParticleEffect
{
	public var imagePath:String;

	public function new(imagePath:String)
	{
		this.imagePath = imagePath;
	}
}

@:dox(hide)
class GeneratedAssetCatalogModel
{
	public var assetPacks:Array<AssetPackBuilder.AssetPackOutput> = [];
	public var bundles:Array<GeneratedAssetBundle> = [];
	public var cwd:String = "";
	public var decoders:Array<AssetDecoderSpec> = [];
	public var entries:Array<GeneratedAssetEntry> = [];
	public var entryByPath:Map<String, GeneratedAssetEntry> = new Map();
	public var nodes:Array<GeneratedAssetNode> = [];
	public var packageName:String = "";
	public var root:GeneratedAssetNode = new GeneratedAssetNode("", "", "");

	public function new(packageName:String)
	{
		this.packageName = packageName;
	}
}

@:dox(hide)
class GeneratedAssetEntry
{
	public var cacheHint:AssetCacheHint = AssetCacheHint.AUTO;
	public var condition:BuildCondition = null;
	public var decoderMethodPath:String = null;
	public var decoderSource:AssetKind = null;
	public var decoderTypeName:String = null;
	public var flipX:Bool = false;
	public var flipY:Bool = false;
	public var frame:Array<Int> = null;
	/** Whether the entry is only what others are drawn from, with no reference of its own. */
	public var hidden:Bool = false;
	public var id:Int = -1;
	public var kind:AssetKind = AssetKind.BYTES;
	public var logicalPath:String = "";
	public var manifestPath:String = null;
	public var residentId:Int = -1;
	public var runtimePath:String = "";
	public var sourcePath:String = "";
	public var subTextureName:String = null;
	public var textureVariants:Array<GeneratedPackedTextureVariant> = [];
	public var texturePath:String = null;
	public var xmlPath:String = null;

	public function new() {}
}

@:dox(hide)
class GeneratedPackedTextureVariant
{
	public var family:PackedTextureVariantFamily;
	public var path:String;

	public function new(family:PackedTextureVariantFamily, path:String)
	{
		this.family = family;
		this.path = path;
	}
}

@:dox(hide)
class GeneratedAssetBundle
{
	public var entryIds:Array<Int> = [];
	public var getterName:String = "";
	public var id:Int = -1;
	public var name:String = "";

	public function new() {}
}

@:dox(hide)
class GeneratedAssetNode
{
	public var children:Array<GeneratedAssetNode> = [];
	public var entry:GeneratedAssetEntry = null;
	public var getterName:String;
	public var name:String;
	public var path:String;

	private var byGetter:Map<String, GeneratedAssetNode> = new Map();

	public function new(name:String, path:String, getterName:String)
	{
		this.name = name;
		this.path = path;
		this.getterName = getterName;
	}

	public function getOrCreate(segment:String):GeneratedAssetNode
	{
		var getter = AssetPathTools.toGetterName(segment);
		if (!byGetter.exists(getter))
		{
			var childPath = path.length > 0 ? path + "/" + segment : segment;
			var child = new GeneratedAssetNode(segment, childPath, getter);
			byGetter.set(getter, child);
			children.push(child);
		}
		var existing = byGetter.get(getter);
		if (existing.name != segment)
		{
			throw new BuildError("Generated asset name collision between `" + existing.path + "` and `" + (path.length > 0 ? path + "/" + segment : segment)
				+ "`. Use alias or namespace overrides to disambiguate.");
		}
		return existing;
	}

	public function sortChildren():Void
	{
		children.sort(function(left, right) return Reflect.compare(left.getterName, right.getterName));
	}
}

@:dox(hide)
class PackedTextureManifest
{
	public var entries:Map<String, PackedTextureManifestEntry> = new Map();

	public function new() {}

	public static function runtimePath(variant:GeneratedPackedTextureVariant, runtimeBase:String, isDirectoryRule:Bool):String
	{
		if (isDirectoryRule) return PathTools.join(runtimeBase, variant.path);
		if (variant.family == PackedTextureVariantFamily.RAW) return runtimeBase;
		var baseName = haxe.io.Path.withoutDirectory(runtimeBase);
		var fileName = baseName + "." + haxe.io.Path.extension(variant.path);
		return PathTools.join(haxe.io.Path.directory(runtimeBase), PathTools.join(haxe.io.Path.directory(variant.path), fileName));
	}

	public static function parse(path:String):PackedTextureManifest
	{
		var manifest = new PackedTextureManifest();
		var content:Dynamic = haxe.Json.parse(File.getContent(path));
		var rawEntries:Array<Dynamic> = content != null ? cast Reflect.field(content, "entries") : null;
		for (rawEntry in (rawEntries != null ? rawEntries : []))
		{
			if (rawEntry == null) continue;
			var rawPath:Dynamic = Reflect.field(rawEntry, "path");
			var relativePath = rawPath != null ? AssetPathTools.normalize(Std.string(rawPath)) : "";
			if (relativePath.length == 0) continue;
			var manifestEntry = new PackedTextureManifestEntry();
			var rawVariants:Array<Dynamic> = cast Reflect.field(rawEntry, "variants");
			for (rawVariant in (rawVariants != null ? rawVariants : []))
			{
				if (rawVariant == null) continue;
				var rawVariantPath:Dynamic = Reflect.field(rawVariant, "path");
				var variantPath = rawVariantPath != null ? AssetPathTools.normalize(Std.string(rawVariantPath)) : "";
				var rawFamily:Dynamic = Reflect.field(rawVariant, "family");
				var family:PackedTextureVariantFamily = rawFamily != null ? cast Std.string(rawFamily) : null;
				if (variantPath.length == 0 || family == null) continue;
				manifestEntry.variants.push(new GeneratedPackedTextureVariant(family, variantPath));
			}
			manifest.entries.set(relativePath, manifestEntry);
		}
		return manifest;
	}
}

private class PackedTextureManifestEntry
{
	public var variants:Array<GeneratedPackedTextureVariant> = [];

	public function new() {}
}

@:dox(hide)
class AssetPathTools
{
	public static function normalize(path:String):String
	{
		if (path == null || path.length == 0) return "";
		var normalized = StringTools.replace(path, "\\", "/");
		while (StringTools.startsWith(normalized, "/")) normalized = normalized.substr(1);
		while (StringTools.endsWith(normalized, "/")) normalized = normalized.substr(0, normalized.length - 1);
		return normalized;
	}

	public static function toGetterName(segment:String):String
	{
		var raw = normalize(segment);
		var result = new StringBuf();
		var first = true;
		var capitalizeNext = false;
		for (index in 0...raw.length)
		{
			var char = raw.charAt(index);
			var code = raw.charCodeAt(index);
			var isLetter = (code >= "A".code && code <= "Z".code) || (code >= "a".code && code <= "z".code);
			var isDigit = code >= "0".code && code <= "9".code;
			if (!isLetter && !isDigit)
			{
				capitalizeNext = !first;
				continue;
			}

			var lower = char.toLowerCase();
			if (first)
			{
				result.add(lower);
				first = false;
				capitalizeNext = false;
			}
			else if (capitalizeNext)
			{
				result.add(lower.toUpperCase());
				capitalizeNext = false;
			}
			else result.add(lower);
		}

		var text = result.toString();
		if (text.length == 0) text = "item";
		if (!~/^[A-Za-z_]/.match(text)) text = "_" + text;
		return text;
	}

	public static function toTypeSuffix(segment:String):String
	{
		var getter = toGetterName(segment);
		return getter.substr(0, 1).toUpperCase() + getter.substr(1);
	}
}
