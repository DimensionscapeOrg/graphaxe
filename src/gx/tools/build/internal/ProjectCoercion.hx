package gx.tools.build.internal;

import gx.build.BuildCommand;
import gx.build.BuildCommand.BuildEnvironmentVariable;
import gx.build.BuildCondition;
import gx.build.Define;
import gx.build.ProjectSpec;
import gx.build.ProjectSpec.AppSpec;
import gx.build.ProjectSpec.AssetBundleSpec;
import gx.build.ProjectSpec.AssetCatalogSpec;
import gx.build.ProjectSpec.AssetDecoderSpec;
import gx.build.ProjectSpec.AssetPictureSpec;
import gx.build.ProjectSpec.AssetRule;
import gx.build.ProjectSpec.AssetTextureSpec;
import gx.build.ProjectSpec.HaxeFlag;
import gx.build.ProjectSpec.IconSize;
import gx.build.ProjectSpec.LibrarySpec;
import gx.build.ProjectSpec.NativeLibrarySpec;
import gx.build.ProjectSpec.RawLimePassthrough;
import gx.build.ProjectSpec.GraphaxeMainLoopSpec;
import gx.build.ProjectSpec.GraphaxeRuntimeSpec;
import gx.build.ProjectSpec.TargetRule;
import gx.build.ProjectSpec.WindowSpec;
import gx.rendering.AntialiasModeTools;
import gx.rendering.RenderBackend;

@:dox(hide)
class ProjectCoercion
{
	public static function fromDynamic(value:Dynamic):ProjectSpec
	{
		var project = new ProjectSpec();
		if (value == null) return project;

		project.app = coerceApp(field(value, "app"));
		project.window = coerceWindow(field(value, "window"));
		project.sources = copyStrings(field(value, "sources"));
		project.libraries = coerceLibraries(field(value, "libraries"));
		project.defines = coerceDefines(field(value, "defines"));
		project.haxeflags = coerceFlags(field(value, "haxeflags"));
		project.assets = coerceAssets(field(value, "assets"));
		project.assetCatalog = coerceAssetCatalog(field(value, "assetCatalog"));
		project.nativeLibraries = coerceNativeLibraries(field(value, "nativeLibraries"));
		project.hooks = coerceHooks(field(value, "hooks"));
		project.targets = coerceTargets(field(value, "targets"));
		project.graphaxe = coerceGraphaxe(field(value, "graphaxe"));
		project.raw = coerceRaw(field(value, "raw"));
		return project;
	}

	private static function coerceApp(value:Dynamic):AppSpec
	{
		var app = new AppSpec();
		if (value == null) return app;
		app.mainClass = field(value, "mainClass");
		app.path = field(value, "path", app.path);
		app.file = field(value, "file");
		app.title = field(value, "title");
		app.packageName = field(value, "packageName");
		app.version = field(value, "version");
		app.company = field(value, "company");
		app.icon = field(value, "icon");
		for (entry in asArray(field(value, "iconSizes")))
		{
			var icon = new IconSize();
			icon.path = field(entry, "path");
			icon.size = field(entry, "size", icon.size);
			icon.condition = coerceCondition(field(entry, "condition"));
			app.iconSizes.push(icon);
		}
		return app;
	}

	private static function coerceWindow(value:Dynamic):WindowSpec
	{
		var window = new WindowSpec();
		if (value == null) return window;
		window.width = field(value, "width", window.width);
		window.height = field(value, "height", window.height);
		window.background = field(value, "background", window.background);
		window.fps = field(value, "fps", window.fps);
		window.resizable = field(value, "resizable", window.resizable);
		window.allowHighDPI = field(value, "allowHighDPI", window.allowHighDPI);
		window.depthBuffer = field(value, "depthBuffer", window.depthBuffer);
		window.stencilBuffer = field(value, "stencilBuffer", window.stencilBuffer);
		window.vsync = field(value, "vsync", window.vsync);
		window.fullscreen = field(value, "fullscreen", window.fullscreen);
		window.hidden = field(value, "hidden", window.hidden);
		window.maximized = field(value, "maximized", window.maximized);
		window.minimized = field(value, "minimized", window.minimized);
		window.borderless = field(value, "borderless", window.borderless);
		window.alwaysOnTop = field(value, "alwaysOnTop", window.alwaysOnTop);
		window.orientation = field(value, "orientation", window.orientation);
		window.hardware = field(value, "hardware", window.hardware);
		window.antialiasing = field(value, "antialiasing", window.antialiasing);
		window.colorDepth = field(value, "colorDepth", window.colorDepth);
		window.x = field(value, "x");
		window.y = field(value, "y");
		return window;
	}

	private static function coerceLibraries(values:Dynamic):Array<LibrarySpec>
	{
		var results:Array<LibrarySpec> = [];
		for (value in asArray(values))
		{
			var library = new LibrarySpec();
			library.name = field(value, "name");
			library.path = field(value, "path");
			library.version = field(value, "version");
			library.condition = coerceCondition(field(value, "condition"));
			results.push(library);
		}
		return results;
	}

	private static function coerceDefines(values:Dynamic):Array<Define>
	{
		var results:Array<Define> = [];
		for (value in asArray(values))
		{
			var define = new Define();
			define.name = field(value, "name");
			define.value = field(value, "value");
			define.condition = coerceCondition(field(value, "condition"));
			results.push(define);
		}
		return results;
	}

	private static function coerceFlags(values:Dynamic):Array<HaxeFlag>
	{
		var results:Array<HaxeFlag> = [];
		for (value in asArray(values))
		{
			var flag = new HaxeFlag();
			flag.name = field(value, "name");
			flag.value = field(value, "value");
			flag.condition = coerceCondition(field(value, "condition"));
			results.push(flag);
		}
		return results;
	}

	private static function coerceAssets(values:Dynamic):Array<AssetRule>
	{
		var results:Array<AssetRule> = [];
		for (value in asArray(values))
		{
			var asset = new AssetRule();
			asset.source = field(value, "source");
			asset.rename = field(value, "rename");
			asset.namespace = field(value, "namespace");
			asset.include = copyStrings(field(value, "include"));
			asset.exclude = copyStrings(field(value, "exclude"));
			asset.cacheHint = field(value, "cacheHint", asset.cacheHint);
			asset.atlas = field(value, "atlas", asset.atlas);
			asset.alias = field(value, "alias");
			asset.catalogMode = field(value, "catalogMode", asset.catalogMode);
			asset.packName = field(value, "packName");
			asset.packaging = field(value, "packaging", asset.packaging);
			asset.texturePack = coerceAssetTexture(field(value, "texturePack"));
			asset.pictures = coerceAssetPictures(field(value, "pictures"));
			asset.condition = coerceCondition(field(value, "condition"));
			results.push(asset);
		}
		return results;
	}

	private static function coerceAssetTexture(value:Dynamic):AssetTextureSpec
	{
		if (value == null) return null;
		var texture = new AssetTextureSpec();
		texture.mode = field(value, "mode", texture.mode);
		texture.profile = field(value, "profile", texture.profile);
		texture.keepRawFallback = field(value, "keepRawFallback", texture.keepRawFallback);
		texture.cook = field(value, "cook", texture.cook);
		texture.mipmaps = field(value, "mipmaps", texture.mipmaps);
		return texture;
	}

	private static function coerceAssetPictures(value:Dynamic):AssetPictureSpec
	{
		if (value == null) return null;
		var pictures = new AssetPictureSpec();
		pictures.trim = field(value, "trim", pictures.trim);
		pictures.mirror = field(value, "mirror", pictures.mirror);
		pictures.pages = field(value, "pages", pictures.pages);
		pictures.pageSize = field(value, "pageSize", pictures.pageSize);
		pictures.padding = field(value, "padding", pictures.padding);
		pictures.perFolder = field(value, "perFolder", pictures.perFolder);
		return pictures;
	}

	private static function coerceAssetCatalog(value:Dynamic):AssetCatalogSpec
	{
		if (value == null) return null;
		var catalog = new AssetCatalogSpec();
		catalog.packageName = field(value, "packageName");
		catalog.bundles = coerceBundles(field(value, "bundles"));
		catalog.decoders = coerceDecoders(field(value, "decoders"));
		return catalog;
	}

	private static function coerceBundles(values:Dynamic):Array<AssetBundleSpec>
	{
		var results:Array<AssetBundleSpec> = [];
		for (value in asArray(values))
		{
			var bundle = new AssetBundleSpec();
			bundle.name = field(value, "name");
			bundle.include = copyStrings(field(value, "include"));
			bundle.exclude = copyStrings(field(value, "exclude"));
			results.push(bundle);
		}
		return results;
	}

	private static function coerceDecoders(values:Dynamic):Array<AssetDecoderSpec>
	{
		var results:Array<AssetDecoderSpec> = [];
		for (value in asArray(values))
		{
			var decoder = new AssetDecoderSpec();
			decoder.pattern = field(value, "pattern");
			decoder.source = field(value, "source", decoder.source);
			decoder.typeName = field(value, "typeName");
			decoder.methodPath = field(value, "methodPath");
			results.push(decoder);
		}
		return results;
	}

	private static function coerceNativeLibraries(values:Dynamic):Array<NativeLibrarySpec>
	{
		var results:Array<NativeLibrarySpec> = [];
		for (value in asArray(values))
		{
			var library = new NativeLibrarySpec();
			library.name = field(value, "name");
			library.haxelib = field(value, "haxelib");
			library.path = field(value, "path");
			library.condition = coerceCondition(field(value, "condition"));
			results.push(library);
		}
		return results;
	}

	private static function coerceHooks(values:Dynamic):Array<BuildCommand>
	{
		var results:Array<BuildCommand> = [];
		for (value in asArray(values))
		{
			var hook = new BuildCommand();
			hook.command = field(value, "command");
			hook.args = copyStrings(field(value, "args"));
			hook.cwd = field(value, "cwd");
			hook.environment = coerceEnvironment(field(value, "environment"));
			hook.phase = field(value, "phase", hook.phase);
			hook.condition = coerceCondition(field(value, "condition"));
			results.push(hook);
		}
		return results;
	}

	private static function coerceTargets(values:Dynamic):Array<TargetRule>
	{
		var results:Array<TargetRule> = [];
		for (value in asArray(values))
		{
			var rule = new TargetRule();
			rule.condition = coerceCondition(field(value, "condition"));
			rule.libraries = coerceLibraries(field(value, "libraries"));
			rule.defines = coerceDefines(field(value, "defines"));
			rule.haxeflags = coerceFlags(field(value, "haxeflags"));
			rule.assets = coerceAssets(field(value, "assets"));
			rule.nativeLibraries = coerceNativeLibraries(field(value, "nativeLibraries"));
			rule.hooks = coerceHooks(field(value, "hooks"));
			rule.raw = coerceRaw(field(value, "raw"));
			results.push(rule);
		}
		return results;
	}

	private static function coerceRaw(value:Dynamic):RawLimePassthrough
	{
		if (value == null) return null;
		var raw = new RawLimePassthrough();
		raw.xmlLines = copyStrings(field(value, "xmlLines"));
		return raw;
	}

	private static function coerceGraphaxe(value:Dynamic):GraphaxeRuntimeSpec
	{
		if (value == null) return null;
		var runtime = new GraphaxeRuntimeSpec();
		runtime.stageWidth = field(value, "stageWidth", runtime.stageWidth);
		runtime.stageHeight = field(value, "stageHeight", runtime.stageHeight);
		runtime.clearColor = field(value, "clearColor", runtime.clearColor);
		runtime.clearAlpha = field(value, "clearAlpha", runtime.clearAlpha);
		runtime.contentScaleFactor = field(value, "contentScaleFactor", runtime.contentScaleFactor);
		runtime.autoClear = field(value, "autoClear", runtime.autoClear);
		runtime.antialiasing = field(value, "antialiasing", runtime.antialiasing);
		runtime.antialiasMode = AntialiasModeTools.coerceDynamic(field(value, "antialiasMode"), runtime.antialiasMode);
		runtime.scaleMode = field(value, "scaleMode", runtime.scaleMode);
		runtime.stageAlign = field(value, "stageAlign", runtime.stageAlign);
		runtime.graphicsProfile = field(value, "graphicsProfile", runtime.graphicsProfile);
		runtime.allowGraphicsProfileFallback = field(value, "allowGraphicsProfileFallback", runtime.allowGraphicsProfileFallback);
		runtime.renderBackend = RenderBackend.normalize(field(value, "renderBackend", runtime.renderBackend));
		runtime.mainLoop = coerceMainLoop(field(value, "mainLoop"));
		return runtime;
	}

	private static function coerceMainLoop(value:Dynamic):GraphaxeMainLoopSpec
	{
		if (value == null) return null;
		var loop = new GraphaxeMainLoopSpec();
		loop.mode = field(value, "mode", loop.mode);
		loop.profile = field(value, "profile", loop.profile);
		loop.targetFrameRate = field(value, "targetFrameRate", loop.targetFrameRate);
		loop.vsyncMode = field(value, "vsyncMode", loop.vsyncMode);
		loop.frameMetricsMode = field(value, "frameMetricsMode", loop.frameMetricsMode);
		return loop;
	}

	private static function coerceEnvironment(values:Dynamic):Array<BuildEnvironmentVariable>
	{
		var results:Array<BuildEnvironmentVariable> = [];
		for (value in asArray(values))
		{
			var variable = new BuildEnvironmentVariable();
			variable.name = field(value, "name");
			variable.value = field(value, "value");
			results.push(variable);
		}
		return results;
	}

	private static function coerceCondition(value:Dynamic):BuildCondition
	{
		if (value == null) return null;
		var condition = new BuildCondition();
		condition.ifTokens = copyStrings(field(value, "ifTokens"));
		condition.unlessTokens = copyStrings(field(value, "unlessTokens"));
		return condition;
	}

	private static function copyStrings(value:Dynamic):Array<String>
	{
		var results:Array<String> = [];
		for (item in asArray(value))
		{
			results.push(Std.string(item));
		}
		return results;
	}

	private static function asArray(value:Dynamic):Array<Dynamic>
	{
		return value != null ? cast value : [];
	}

	private static function field<T>(value:Dynamic, name:String, ?fallback:T):T
	{
		if (value == null || !Reflect.hasField(value, name)) return fallback;
		var v = Reflect.field(value, name);
		return (value == null || v == null) ? fallback : cast v;
	}
}
