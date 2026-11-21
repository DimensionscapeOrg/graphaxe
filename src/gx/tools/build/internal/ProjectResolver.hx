package gx.tools.build.internal;

import haxe.Json;
import sys.FileSystem;
import sys.io.File;
import gx.build.BuildCommand;
import gx.build.BuildCondition;
import gx.build.Define;
import gx.build.ProjectSpec;
import gx.build.ProjectSpec.AppSpec;
import gx.build.ProjectSpec.AssetBundleSpec;
import gx.build.ProjectSpec.AssetCatalogMode;
import gx.build.ProjectSpec.AssetCatalogSpec;
import gx.build.ProjectSpec.AssetDecoderSpec;
import gx.build.ProjectSpec.AssetPackaging;
import gx.build.ProjectSpec.AssetRule;
import gx.build.ProjectSpec.AssetTextureSpec;
import gx.build.ProjectSpec.HaxeFlag;
import gx.build.ProjectSpec.LibrarySpec;
import gx.build.ProjectSpec.NativeLibrarySpec;
import gx.build.ProjectSpec.RawLimePassthrough;
import gx.build.ProjectSpec.GraphaxeMainLoopSpec;
import gx.build.ProjectSpec.GraphaxeRuntimeSpec;
import gx.build.ProjectSpec.WindowSpec;
import gx.tools.build.internal.ProjectProviderDiscovery.DiscoveredProjectProvider;
import gx.tools.build.internal.ProjectProviderDiscovery.ProjectProviderKind;
import gx.tools.build.internal.ResolvedProject.ResolvedRawXmlLine;

@:dox(hide)
class ProjectResolver
{
	public static inline final DEFAULT_APP_ICON_RELATIVE_PATH:String = "templates/ico/icon.png";

	public static function resolve(cwd:String, provider:DiscoveredProjectProvider, project:ProjectSpec):ResolvedProject
	{
		var resolved = new ResolvedProject();
		resolved.cwd = PathTools.normalize(cwd);
		resolved.provider = provider;
		resolved.app = cloneApp(project != null ? project.app : null);
		resolved.assetCatalog = cloneAssetCatalog(project != null ? project.assetCatalog : null);
		resolved.window = cloneWindow(project != null ? project.window : null);
		if ((resolved.app.mainClass == null || resolved.app.mainClass.length == 0) && provider.kind == ProjectProviderKind.BUILD_FILE)
		{
			throw new BuildError("`Graphaxe.hx` must specify `app.mainClass`.");
		}
		resolved.mainClass = resolved.app.mainClass != null && resolved.app.mainClass.length > 0 ? resolved.app.mainClass : provider.className;
		resolved.app.mainClass = resolved.mainClass;
		if (resolved.app.path == null || resolved.app.path.length == 0) resolved.app.path = "bin";
		if (resolved.app.file == null || resolved.app.file.length == 0) resolved.app.file = PathTools.kebabCase(lastSegment(resolved.mainClass));
		if (resolved.app.title == null || resolved.app.title.length == 0) resolved.app.title = lastSegment(resolved.mainClass);
		if (resolved.app.packageName == null || resolved.app.packageName.length == 0) resolved.app.packageName = resolved.mainClass;
		if (resolved.app.version == null || resolved.app.version.length == 0) resolved.app.version = "0.1.0";
		if (resolved.app.company == null || resolved.app.company.length == 0) resolved.app.company = "Unknown";
		if (resolved.app.icon == null || resolved.app.icon.length == 0) resolved.app.icon = resolveDefaultAppIcon(resolved.cwd);

		var sourceSet:Map<String, Bool> = new Map();
		for (source in normalizePaths(project != null ? project.sources : null))
		{
			if (!sourceSet.exists(source))
			{
				sourceSet.set(source, true);
				resolved.sources.push(source);
			}
		}

		var providerRelativeRoot = PathTools.relative(resolved.cwd, provider.sourceRoot);
		if ((provider.kind == ProjectProviderKind.INLINE_ENTRY || resolved.sources.length == 0) && !sourceSet.exists(providerRelativeRoot))
		{
			sourceSet.set(providerRelativeRoot, true);
			resolved.sources.push(providerRelativeRoot);
		}

		for (library in cloneLibraries(project != null ? project.libraries : null)) resolved.libraries.push(library);
		for (library in collectProjectLibraries(resolved.cwd)) resolved.libraries.push(library);
		if (!hasGraphaxeLibrary(resolved.libraries))
		{
			resolved.libraries.unshift(LibrarySpec.haxelib("graphaxe"));
		}

		for (define in cloneDefines(project != null ? project.defines : null)) resolved.defines.push(define);
		for (flag in cloneFlags(project != null ? project.haxeflags : null)) resolved.haxeflags.push(flag);
		for (asset in cloneAssets(project != null ? project.assets : null)) resolved.assets.push(asset);
		for (library in cloneNativeLibraries(project != null ? project.nativeLibraries : null)) resolved.nativeLibraries.push(library);
		for (hook in cloneHooks(project != null ? project.hooks : null)) resolved.hooks.push(hook);
		appendRaw(resolved.rawXmlLines, project != null ? project.raw : null, null);
		resolved.graphaxe = cloneGraphaxe(project != null ? project.graphaxe : null);

		for (rule in (project != null && project.targets != null ? project.targets : []))
		{
			if (rule == null) continue;
			appendLibraries(resolved.libraries, rule.libraries, rule.condition);
			appendDefines(resolved.defines, rule.defines, rule.condition);
			appendFlags(resolved.haxeflags, rule.haxeflags, rule.condition);
			appendAssets(resolved.assets, rule.assets, rule.condition);
			appendNativeLibraries(resolved.nativeLibraries, rule.nativeLibraries, rule.condition);
			appendHooks(resolved.hooks, rule.hooks, rule.condition);
			appendRaw(resolved.rawXmlLines, rule.raw, rule.condition);
		}

		ensureGeneratedRuntimeDefine(resolved.defines);

		validate(resolved);
		return resolved;
	}

	private static function collectProjectLibraries(cwd:String):Array<LibrarySpec>
	{
		var results:Array<LibrarySpec> = [];
		var haxelibPath = PathTools.join(cwd, "haxelib.json");
		if (!FileSystem.exists(haxelibPath) || FileSystem.isDirectory(haxelibPath))
		{
			return results;
		}

		try
		{
			var data:Dynamic = Json.parse(File.getContent(haxelibPath));
			var dependencies:Dynamic = Reflect.field(data, "dependencies");
			if (dependencies == null)
			{
				return results;
			}

			for (field in Reflect.fields(dependencies))
			{
				if (field == null || StringTools.trim(field).length == 0) continue;
				results.push(LibrarySpec.haxelib(field));
			}
		}
		catch (_:Dynamic) {}

		return results;
	}

	/**
		Checks that every asset root exists. This runs when the build prepares assets, after the prebuild hooks, not when
		the project resolves: a prebuild hook may be what creates an asset root (generated or cooked content), so a fresh
		checkout must still build. Assets whose condition is off for this build (`activeTokens`) are not checked: an
		`unless` rule's root needn't exist in the builds that leave it out.
	**/
	public static function validateAssetSources(resolved:ResolvedProject, ?activeTokens:Map<String, Bool>):Void
	{
		for (asset in resolved.assets)
		{
			if (activeTokens != null && !BuildCondition.isActive(asset.condition, activeTokens)) continue;
			if (asset.catalogMode == AssetCatalogMode.MANIFEST)
			{
				var manifestSourceAbsolute = PathTools.toAbsolute(resolved.cwd, asset.source);
				if (!FileSystem.exists(manifestSourceAbsolute) || !FileSystem.isDirectory(manifestSourceAbsolute))
				{
					throw new BuildError("Manifest-backed asset roots must point at an existing directory. `" + asset.source + "` did not resolve to a directory.");
				}
			}
			if (asset.packaging == AssetPackaging.EXTERNAL) continue;
			if (!FileSystem.exists(PathTools.toAbsolute(resolved.cwd, asset.source)))
			{
				throw new BuildError("Missing asset path `" + asset.source + "` in Graphaxe project config.");
			}
		}
	}

	private static function validate(resolved:ResolvedProject):Void
	{
		for (source in resolved.sources)
		{
			if (!FileSystem.exists(PathTools.toAbsolute(resolved.cwd, source)))
			{
				throw new BuildError("Missing source path `" + source + "` in Graphaxe project config.");
			}
		}

		for (asset in resolved.assets)
		{
			rejectUnsafeRuntimeRoot("rename", asset.rename);
			rejectUnsafeRuntimeRoot("namespace", asset.namespace);
			if (asset.catalogMode == AssetCatalogMode.MANIFEST && asset.packaging == AssetPackaging.EXTERNAL)
			{
				throw new BuildError("Manifest-backed asset roots do not support `AssetPackaging.EXTERNAL`. Use `embed` or `copy` instead.");
			}
		}

		for (library in resolved.nativeLibraries)
		{
			if (library.path == null || library.path.length == 0) continue;
			if (!FileSystem.exists(PathTools.toAbsolute(resolved.cwd, library.path)))
			{
				throw new BuildError("Missing native library path `" + library.path + "` in Graphaxe project config.");
			}
		}

		for (hook in resolved.hooks)
		{
			if (hook.command == null || hook.command.length == 0)
			{
				throw new BuildError("Build hooks must specify a command.");
			}

			if (hook.cwd != null && hook.cwd.length > 0 && !FileSystem.exists(PathTools.toAbsolute(resolved.cwd, hook.cwd)))
			{
				throw new BuildError("Missing hook working directory `" + hook.cwd + "` in Graphaxe project config.");
			}
		}

		if (resolved.app.icon != null && resolved.app.icon.length > 0 && !FileSystem.exists(PathTools.toAbsolute(resolved.cwd, resolved.app.icon)))
		{
			throw new BuildError("Missing app icon path `" + resolved.app.icon + "` in Graphaxe project config.");
		}
	}

	private static function rejectUnsafeRuntimeRoot(field:String, value:String):Void
	{
		if (value == null || value.length == 0) return;
		var normalized = PathTools.normalize(value);
		if (PathTools.isAbsolute(value) || PathTools.isAbsolute(normalized))
		{
			throw new BuildError("Asset `" + field + "` value `" + value + "` must be a relative path, not an absolute one.");
		}
		if (normalized == ".." || StringTools.startsWith(normalized, "../"))
		{
			throw new BuildError("Asset `" + field + "` value `" + value + "` must not escape the asset root with `..` segments.");
		}
	}

	private static function resolveDefaultAppIcon(cwd:String):String
	{
		var current = PathTools.normalize(cwd);
		while (current != null && current.length > 0)
		{
			var candidate = PathTools.join(current, DEFAULT_APP_ICON_RELATIVE_PATH);
			if (FileSystem.exists(candidate)) return PathTools.relative(cwd, candidate);

			var parent = PathTools.normalize(haxe.io.Path.directory(current));
			if (parent == current) break;
			current = parent;
		}

		try
		{
			var graphaxeRootIcon = PathTools.join(ToolEnvironment.getGraphaxeRoot(), DEFAULT_APP_ICON_RELATIVE_PATH);
			if (FileSystem.exists(graphaxeRootIcon)) return graphaxeRootIcon;
		}
		catch (_:Dynamic) {}

		return DEFAULT_APP_ICON_RELATIVE_PATH;
	}

	private static function appendLibraries(target:Array<LibrarySpec>, source:Array<LibrarySpec>, condition:BuildCondition):Void
	{
		for (library in cloneLibraries(source))
		{
			library.condition = BuildCondition.combine(condition, library.condition);
			target.push(library);
		}
	}

	private static function appendDefines(target:Array<Define>, source:Array<Define>, condition:BuildCondition):Void
	{
		for (define in cloneDefines(source))
		{
			define.condition = BuildCondition.combine(condition, define.condition);
			target.push(define);
		}
	}

	private static function ensureGeneratedRuntimeDefine(target:Array<Define>):Void
	{
		for (define in target)
		{
			if (define == null) continue;
			if (define.name == "graphaxe_generated_project_runtime") return;
		}

		target.push(Define.custom("graphaxe_generated_project_runtime"));
	}

	private static function appendFlags(target:Array<HaxeFlag>, source:Array<HaxeFlag>, condition:BuildCondition):Void
	{
		for (flag in cloneFlags(source))
		{
			flag.condition = BuildCondition.combine(condition, flag.condition);
			target.push(flag);
		}
	}


	private static function appendAssets(target:Array<AssetRule>, source:Array<AssetRule>, condition:BuildCondition):Void
	{
		for (asset in cloneAssets(source))
		{
			asset.condition = BuildCondition.combine(condition, asset.condition);
			target.push(asset);
		}
	}

	private static function appendNativeLibraries(target:Array<NativeLibrarySpec>, source:Array<NativeLibrarySpec>, condition:BuildCondition):Void
	{
		for (library in cloneNativeLibraries(source))
		{
			library.condition = BuildCondition.combine(condition, library.condition);
			target.push(library);
		}
	}

	private static function appendHooks(target:Array<BuildCommand>, source:Array<BuildCommand>, condition:BuildCondition):Void
	{
		for (hook in cloneHooks(source))
		{
			hook.condition = BuildCondition.combine(condition, hook.condition);
			target.push(hook);
		}
	}

	private static function appendRaw(target:Array<ResolvedRawXmlLine>, raw:RawLimePassthrough, condition:BuildCondition):Void
	{
		if (raw == null || raw.xmlLines == null) return;
		for (line in raw.xmlLines)
		{
			if (line == null || StringTools.trim(line).length == 0) continue;
			target.push(new ResolvedRawXmlLine(line, BuildCondition.clone(condition)));
		}
	}

	private static function normalizePaths(values:Array<String>):Array<String>
	{
		var results:Array<String> = [];
		if (values == null) return results;
		for (value in values)
		{
			if (value == null || value.length == 0) continue;
			results.push(PathTools.normalize(value));
		}
		return results;
	}

	private static function cloneApp(value:AppSpec):AppSpec
	{
		var app = value != null ? value : new AppSpec();
		var clone = new AppSpec();
		clone.mainClass = app.mainClass;
		clone.path = app.path;
		clone.file = app.file;
		clone.title = app.title;
		clone.packageName = app.packageName;
		clone.version = app.version;
		clone.company = app.company;
		clone.icon = app.icon;
		return clone;
	}

	private static function cloneWindow(value:WindowSpec):WindowSpec
	{
		var window = value != null ? value : new WindowSpec();
		var clone = new WindowSpec();
		clone.width = window.width;
		clone.height = window.height;
		clone.background = window.background;
		clone.fps = window.fps;
		clone.resizable = window.resizable;
		clone.allowHighDPI = window.allowHighDPI;
		clone.depthBuffer = window.depthBuffer;
		clone.stencilBuffer = window.stencilBuffer;
		clone.vsync = window.vsync;
		clone.fullscreen = window.fullscreen;
		clone.hidden = window.hidden;
		clone.maximized = window.maximized;
		clone.minimized = window.minimized;
		clone.borderless = window.borderless;
		clone.alwaysOnTop = window.alwaysOnTop;
		clone.hardware = window.hardware;
		clone.antialiasing = window.antialiasing;
		clone.colorDepth = window.colorDepth;
		clone.x = window.x;
		clone.y = window.y;
		return clone;
	}

	private static function cloneLibraries(values:Array<LibrarySpec>):Array<LibrarySpec>
	{
		var results:Array<LibrarySpec> = [];
		if (values == null) return results;
		for (library in values)
		{
			if (library == null) continue;
			var clone = new LibrarySpec();
			clone.name = library.name;
			clone.path = library.path;
			clone.version = library.version;
			clone.condition = BuildCondition.clone(library.condition);
			results.push(clone);
		}
		return results;
	}

	private static function cloneDefines(values:Array<Define>):Array<Define>
	{
		var results:Array<Define> = [];
		if (values == null) return results;
		for (define in values)
		{
			if (define == null) continue;
			var clone = new Define();
			clone.name = define.name;
			clone.value = define.value;
			clone.condition = BuildCondition.clone(define.condition);
			results.push(clone);
		}
		return results;
	}

	private static function cloneFlags(values:Array<HaxeFlag>):Array<HaxeFlag>
	{
		var results:Array<HaxeFlag> = [];
		if (values == null) return results;
		for (flag in values)
		{
			if (flag == null) continue;
			var clone = new HaxeFlag();
			clone.name = flag.name;
			clone.value = flag.value;
			clone.condition = BuildCondition.clone(flag.condition);
			results.push(clone);
		}
		return results;
	}

	private static function cloneAssets(values:Array<AssetRule>):Array<AssetRule>
	{
		var results:Array<AssetRule> = [];
		if (values == null) return results;
		for (asset in values)
		{
			if (asset == null) continue;
			var clone = new AssetRule();
			clone.source = asset.source;
			clone.rename = asset.rename;
			clone.namespace = asset.namespace;
			clone.include = asset.include != null ? asset.include.copy() : [];
			clone.exclude = asset.exclude != null ? asset.exclude.copy() : [];
			clone.cacheHint = asset.cacheHint;
			clone.atlas = asset.atlas;
			clone.alias = asset.alias;
			clone.catalogMode = asset.catalogMode;
			clone.packaging = asset.packaging;
			clone.texturePack = cloneAssetTexture(asset.texturePack);
			clone.packName = asset.packName;
			clone.condition = BuildCondition.clone(asset.condition);
			results.push(clone);
		}
		return results;
	}

	private static function cloneAssetTexture(value:AssetTextureSpec):AssetTextureSpec
	{
		if (value == null) return null;
		var clone = new AssetTextureSpec();
		clone.mode = value.mode;
		clone.profile = value.profile;
		clone.keepRawFallback = value.keepRawFallback;
		clone.cook = value.cook;
		clone.mipmaps = value.mipmaps;
		return clone;
	}

	private static function cloneNativeLibraries(values:Array<NativeLibrarySpec>):Array<NativeLibrarySpec>
	{
		var results:Array<NativeLibrarySpec> = [];
		if (values == null) return results;
		for (library in values)
		{
			if (library == null) continue;
			var clone = new NativeLibrarySpec();
			clone.name = library.name;
			clone.haxelib = library.haxelib;
			clone.path = library.path;
			clone.condition = BuildCondition.clone(library.condition);
			results.push(clone);
		}
		return results;
	}

	private static function cloneHooks(values:Array<BuildCommand>):Array<BuildCommand>
	{
		var results:Array<BuildCommand> = [];
		if (values == null) return results;
		for (hook in values)
		{
			if (hook == null) continue;
			var clone = new BuildCommand();
			clone.command = hook.command;
			clone.args = hook.args != null ? hook.args.copy() : [];
			clone.cwd = hook.cwd;
			clone.environment = hook.environment != null ? hook.environment.copy() : [];
			clone.phase = hook.phase;
			clone.condition = BuildCondition.clone(hook.condition);
			results.push(clone);
		}
		return results;
	}

	private static function cloneGraphaxe(value:GraphaxeRuntimeSpec):GraphaxeRuntimeSpec
	{
		if (value == null) return null;
		var clone = new GraphaxeRuntimeSpec();
		clone.stageWidth = value.stageWidth;
		clone.stageHeight = value.stageHeight;
		clone.clearColor = value.clearColor;
		clone.clearAlpha = value.clearAlpha;
		clone.contentScaleFactor = value.contentScaleFactor;
		clone.autoClear = value.autoClear;
		clone.antialiasing = value.antialiasing;
		clone.antialiasMode = value.antialiasMode;
		clone.scaleMode = value.scaleMode;
		clone.stageAlign = value.stageAlign;
		clone.graphicsProfile = value.graphicsProfile;
		clone.allowGraphicsProfileFallback = value.allowGraphicsProfileFallback;
		clone.renderBackend = value.renderBackend;
		clone.mainLoop = cloneMainLoop(value.mainLoop);
		return clone;
	}

	private static function cloneAssetCatalog(value:AssetCatalogSpec):AssetCatalogSpec
	{
		if (value == null) return null;
		var clone = new AssetCatalogSpec();
		clone.packageName = value.packageName;
		clone.bundles = cloneBundles(value.bundles);
		clone.decoders = cloneDecoders(value.decoders);
		return clone;
	}

	private static function cloneBundles(values:Array<AssetBundleSpec>):Array<AssetBundleSpec>
	{
		var results:Array<AssetBundleSpec> = [];
		if (values == null) return results;
		for (bundle in values)
		{
			if (bundle == null) continue;
			var clone = new AssetBundleSpec();
			clone.name = bundle.name;
			clone.include = bundle.include != null ? bundle.include.copy() : [];
			clone.exclude = bundle.exclude != null ? bundle.exclude.copy() : [];
			results.push(clone);
		}
		return results;
	}

	private static function cloneDecoders(values:Array<AssetDecoderSpec>):Array<AssetDecoderSpec>
	{
		var results:Array<AssetDecoderSpec> = [];
		if (values == null) return results;
		for (decoder in values)
		{
			if (decoder == null) continue;
			var clone = new AssetDecoderSpec();
			clone.pattern = decoder.pattern;
			clone.source = decoder.source;
			clone.typeName = decoder.typeName;
			clone.methodPath = decoder.methodPath;
			results.push(clone);
		}
		return results;
	}

	private static function cloneMainLoop(value:GraphaxeMainLoopSpec):GraphaxeMainLoopSpec
	{
		if (value == null) return null;
		var clone = new GraphaxeMainLoopSpec();
		clone.mode = value.mode;
		clone.profile = value.profile;
		clone.targetFrameRate = value.targetFrameRate;
		clone.vsyncMode = value.vsyncMode;
		clone.frameMetricsMode = value.frameMetricsMode;
		return clone;
	}

	private static function hasGraphaxeLibrary(libraries:Array<LibrarySpec>):Bool
	{
		for (library in libraries)
		{
			if (library != null && library.name == "graphaxe") return true;
		}
		return false;
	}

	private static function lastSegment(value:String):String
	{
		if (value == null || value.length == 0) return "Main";
		var parts = value.split(".");
		return parts[parts.length - 1];
	}
}
