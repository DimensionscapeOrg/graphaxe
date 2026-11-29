package gx.build;

import gx.build.ProjectSpec.AssetRule;
import gx.build.ProjectSpec.AssetBundleSpec;
import gx.build.ProjectSpec.AssetCatalogSpec;
import gx.build.ProjectSpec.AssetDecoderSource;
import gx.build.ProjectSpec.AssetDecoderSpec;
import gx.build.ProjectSpec.HaxeFlag;
import gx.build.ProjectSpec.IconSize;
import gx.build.ProjectSpec.LibrarySpec;
import gx.build.ProjectSpec.NativeLibrarySpec;
import gx.build.ProjectSpec.RawLimePassthrough;
import gx.build.ProjectSpec.GraphaxeMainLoopSpec;
import gx.build.ProjectSpec.GraphaxeRuntimeSpec;
import gx.build.ProjectSpec.TargetRule;
import gx.build.ProjectSpec.WindowSpec;
import gx.rendering.AntialiasMode;
import gx.rendering.GraphicsProfile;
import gx.rendering.RenderBackend;
import gx.runtime.FrameMetricsMode;
import gx.runtime.MainLoopMode;
import gx.runtime.MainLoopProfile;
import gx.runtime.VSyncMode;
import gx.utils.ScaleMode;
import gx.utils.StageAlign;

/**
 * Entry point for the fluent Graphaxe project-definition DSL.
 */
class Project
{
	/** @return A new empty fluent project builder. */
	public static function create():ProjectBuilder
	{
		return new ProjectBuilder();
	}

	/**
	 * Creates a fluent project builder and seeds its main class name.
	 *
	 * @param mainClassName Fully-qualified main class name.
	 * @return A configured project builder.
	 */
	public static function named(mainClassName:String):ProjectBuilder
	{
		return create().mainClass(mainClassName);
	}

	/**
	 * Creates a fluent project builder and seeds its main class from a Haxe type.
	 *
	 * @param mainType Main application type.
	 * @return A configured project builder.
	 */
	public static function fromMain(mainType:Class<Dynamic>):ProjectBuilder
	{
		return create().main(mainType);
	}
}

/** Fluent builder for {@link ProjectSpec}. */
class ProjectBuilder
{
	private final spec:ProjectSpec;

	/** Creates a new empty project builder. */
	public function new()
	{
		spec = new ProjectSpec();
	}

	/**
	 * Sets the main class from a Haxe type.
	 *
	 * @param mainType Main application type.
	 * @return This builder.
	 */
	public function main(mainType:Class<Dynamic>):ProjectBuilder
	{
		return mainClass(Type.getClassName(mainType));
	}

	/**
	 * Sets the fully-qualified main class name.
	 *
	 * @param mainClassName Fully-qualified main class name.
	 * @return This builder.
	 */
	public function mainClass(mainClassName:String):ProjectBuilder
	{
		spec.app.mainClass = mainClassName;
		return this;
	}

	public function identity(file:String, title:String, ?path:String = "bin"):ProjectBuilder
	{
		spec.app.file = file;
		spec.app.title = title;
		spec.app.path = path;
		return this;
	}

	public function output(path:String):ProjectBuilder
	{
		spec.app.path = path;
		return this;
	}

	public function file(value:String):ProjectBuilder
	{
		spec.app.file = value;
		return this;
	}

	public function title(value:String):ProjectBuilder
	{
		spec.app.title = value;
		return this;
	}

	public function packageName(value:String):ProjectBuilder
	{
		spec.app.packageName = value;
		return this;
	}

	public function version(value:String):ProjectBuilder
	{
		spec.app.version = value;
		return this;
	}

	public function company(value:String):ProjectBuilder
	{
		spec.app.company = value;
		return this;
	}

	public function icon(path:String):ProjectBuilder
	{
		spec.app.icon = path;
		return this;
	}

	/**
	 * Gives one size of the icon a picture of its own, used there in place of `icon` made larger or smaller. A picture
	 * drawn for 16 or 24 pixels stays clear where a large one brought down to them blurs. Windows shows an icon at 16, 24,
	 * 32, 40, 48, 64, 96 and 128 pixels and larger; a web page gives the browser one of 192, which it makes smaller itself.
	 *
	 * @param path The square picture, relative to the project.
	 * @param size How many pixels across it is.
	 * @param condition Optional build condition controlling where it is used.
	 * @return This builder.
	 */
	public function iconSize(path:String, size:Int, ?condition:BuildCondition):ProjectBuilder
	{
		var icon = new IconSize();
		icon.path = path;
		icon.size = size;
		icon.condition = condition;
		spec.app.iconSizes.push(icon);
		return this;
	}

	public function window(configure:WindowBuilder->Void):ProjectBuilder
	{
		if (spec.window == null) spec.window = new WindowSpec();
		if (configure != null) configure(new WindowBuilder(spec.window));
		return this;
	}

	public function source(path:String):ProjectBuilder
	{
		pushPath(spec.sources, path);
		return this;
	}

	public function sources(paths:Array<String>):ProjectBuilder
	{
		for (path in (paths != null ? paths : [])) pushPath(spec.sources, path);
		return this;
	}

	public function library(library:LibrarySpec):ProjectBuilder
	{
		if (library != null) spec.libraries.push(library);
		return this;
	}

	public function libraries(values:Array<LibrarySpec>):ProjectBuilder
	{
		for (item in (values != null ? values : [])) library(item);
		return this;
	}

	public function define(value:Define):ProjectBuilder
	{
		if (value != null) spec.defines.push(value);
		return this;
	}

	public function defines(values:Array<Define>):ProjectBuilder
	{
		for (item in (values != null ? values : [])) define(item);
		return this;
	}

	public function haxeflag(name:String, ?value:String, ?condition:BuildCondition):ProjectBuilder
	{
		return flag(HaxeFlag.named(name, value, condition));
	}

	public function flag(value:HaxeFlag):ProjectBuilder
	{
		if (value != null) spec.haxeflags.push(value);
		return this;
	}

	public function flags(values:Array<HaxeFlag>):ProjectBuilder
	{
		for (item in (values != null ? values : [])) flag(item);
		return this;
	}

	public function asset(value:AssetRule):ProjectBuilder
	{
		if (value != null) spec.assets.push(value);
		return this;
	}

	public function assets(values:Array<AssetRule>):ProjectBuilder
	{
		for (item in (values != null ? values : [])) asset(item);
		return this;
	}

	public function assetCatalog(configure:AssetCatalogBuilder->Void):ProjectBuilder
	{
		if (spec.assetCatalog == null) spec.assetCatalog = new AssetCatalogSpec();
		if (configure != null) configure(new AssetCatalogBuilder(spec.assetCatalog));
		return this;
	}

	public function nativeLibrary(value:NativeLibrarySpec):ProjectBuilder
	{
		if (value != null) spec.nativeLibraries.push(value);
		return this;
	}

	public function nativeLibraries(values:Array<NativeLibrarySpec>):ProjectBuilder
	{
		for (item in (values != null ? values : [])) nativeLibrary(item);
		return this;
	}

	public function hook(value:BuildCommand):ProjectBuilder
	{
		if (value != null) spec.hooks.push(value);
		return this;
	}

	public function hooks(values:Array<BuildCommand>):ProjectBuilder
	{
		for (item in (values != null ? values : [])) hook(item);
		return this;
	}

	public function when(condition:BuildCondition, configure:TargetBuilder->Void):ProjectBuilder
	{
		var target = new TargetRule();
		target.condition = BuildCondition.clone(condition);
		if (configure != null) configure(new TargetBuilder(target));
		spec.targets.push(target);
		return this;
	}

	public function graphaxe(configure:GraphaxeRuntimeBuilder->Void):ProjectBuilder
	{
		if (spec.graphaxe == null) spec.graphaxe = new GraphaxeRuntimeSpec();
		if (configure != null) configure(new GraphaxeRuntimeBuilder(spec.graphaxe));
		return this;
	}

	public function rawXml(line:String):ProjectBuilder
	{
		if (line == null || StringTools.trim(line).length == 0) return this;
		if (spec.raw == null) spec.raw = new RawLimePassthrough();
		spec.raw.xmlLines.push(line);
		return this;
	}

	/**
	 * Finishes the fluent builder and returns the accumulated specification object.
	 *
	 * @return The built project specification.
	 */
	public function done():ProjectSpec
	{
		return spec;
	}

	private static function pushPath(paths:Array<String>, path:String):Void
	{
		if (path == null || path.length == 0) return;
		for (existing in paths)
		{
			if (existing == path) return;
		}
		paths.push(path);
	}
}

/** Fluent builder for target-conditional overrides. */
class TargetBuilder
{
	private final target:TargetRule;

	public function new(target:TargetRule)
	{
		this.target = target;
	}

	public function library(value:LibrarySpec):TargetBuilder
	{
		if (value != null) target.libraries.push(value);
		return this;
	}

	public function libraries(values:Array<LibrarySpec>):TargetBuilder
	{
		for (item in (values != null ? values : [])) library(item);
		return this;
	}

	public function define(value:Define):TargetBuilder
	{
		if (value != null) target.defines.push(value);
		return this;
	}

	public function defines(values:Array<Define>):TargetBuilder
	{
		for (item in (values != null ? values : [])) define(item);
		return this;
	}

	public function haxeflag(name:String, ?value:String, ?condition:BuildCondition):TargetBuilder
	{
		return flag(HaxeFlag.named(name, value, condition));
	}

	public function flag(value:HaxeFlag):TargetBuilder
	{
		if (value != null) target.haxeflags.push(value);
		return this;
	}

	public function flags(values:Array<HaxeFlag>):TargetBuilder
	{
		for (item in (values != null ? values : [])) flag(item);
		return this;
	}

	public function asset(value:AssetRule):TargetBuilder
	{
		if (value != null) target.assets.push(value);
		return this;
	}

	public function assets(values:Array<AssetRule>):TargetBuilder
	{
		for (item in (values != null ? values : [])) asset(item);
		return this;
	}

	public function nativeLibrary(value:NativeLibrarySpec):TargetBuilder
	{
		if (value != null) target.nativeLibraries.push(value);
		return this;
	}

	public function nativeLibraries(values:Array<NativeLibrarySpec>):TargetBuilder
	{
		for (item in (values != null ? values : [])) nativeLibrary(item);
		return this;
	}

	public function hook(value:BuildCommand):TargetBuilder
	{
		if (value != null) target.hooks.push(value);
		return this;
	}

	public function hooks(values:Array<BuildCommand>):TargetBuilder
	{
		for (item in (values != null ? values : [])) hook(item);
		return this;
	}

	public function rawXml(line:String):TargetBuilder
	{
		if (line == null || StringTools.trim(line).length == 0) return this;
		if (target.raw == null) target.raw = new RawLimePassthrough();
		target.raw.xmlLines.push(line);
		return this;
	}
}

/** Fluent builder for typed asset catalog generation. */
class AssetCatalogBuilder
{
	private final catalog:AssetCatalogSpec;

	public function new(catalog:AssetCatalogSpec)
	{
		this.catalog = catalog;
	}

	public function packageName(value:String):AssetCatalogBuilder
	{
		catalog.packageName = value;
		return this;
	}

	public function bundle(name:String, include:Array<String>, ?exclude:Array<String>):AssetCatalogBuilder
	{
		catalog.bundles.push(AssetBundleSpec.named(name, include, exclude));
		return this;
	}

	public function bundles(values:Array<AssetBundleSpec>):AssetCatalogBuilder
	{
		for (item in (values != null ? values : []))
		{
			if (item != null) catalog.bundles.push(item);
		}
		return this;
	}

	public function decoder(pattern:String, typeName:String, methodPath:String, source:AssetDecoderSource = AssetDecoderSource.JSON):AssetCatalogBuilder
	{
		catalog.decoders.push(AssetDecoderSpec.decode(pattern, typeName, methodPath, source));
		return this;
	}

	public function decoders(values:Array<AssetDecoderSpec>):AssetCatalogBuilder
	{
		for (item in (values != null ? values : []))
		{
			if (item != null) catalog.decoders.push(item);
		}
		return this;
	}
}

/** Fluent builder for window export settings. */
class WindowBuilder
{
	private final window:WindowSpec;

	public function new(window:WindowSpec)
	{
		this.window = window;
	}

	public function size(width:Int, height:Int):WindowBuilder
	{
		window.width = width;
		window.height = height;
		return this;
	}

	public function position(x:Int, y:Int):WindowBuilder
	{
		window.x = x;
		window.y = y;
		return this;
	}

	public function background(color:Int):WindowBuilder
	{
		window.background = color;
		return this;
	}

	public function fps(value:Int):WindowBuilder
	{
		window.fps = value;
		return this;
	}

	public function resizable(?value:Bool = true):WindowBuilder
	{
		window.resizable = value;
		return this;
	}

	public function allowHighDPI(?value:Bool = true):WindowBuilder
	{
		window.allowHighDPI = value;
		return this;
	}

	public function depthBuffer(?value:Bool = true):WindowBuilder
	{
		window.depthBuffer = value;
		return this;
	}

	public function stencilBuffer(?value:Bool = true):WindowBuilder
	{
		window.stencilBuffer = value;
		return this;
	}

	public function vsync(?value:Bool = true):WindowBuilder
	{
		window.vsync = value;
		return this;
	}

	public function fullscreen(?value:Bool = true):WindowBuilder
	{
		window.fullscreen = value;
		return this;
	}

	public function hidden(?value:Bool = true):WindowBuilder
	{
		window.hidden = value;
		return this;
	}

	public function maximized(?value:Bool = true):WindowBuilder
	{
		window.maximized = value;
		return this;
	}

	public function minimized(?value:Bool = true):WindowBuilder
	{
		window.minimized = value;
		return this;
	}

	public function borderless(?value:Bool = true):WindowBuilder
	{
		window.borderless = value;
		return this;
	}

	public function alwaysOnTop(?value:Bool = true):WindowBuilder
	{
		window.alwaysOnTop = value;
		return this;
	}

	/** Which ways up a phone or tablet may show the app. */
	public function orientation(value:WindowOrientation):WindowBuilder
	{
		window.orientation = value;
		return this;
	}

	public function hardware(?value:Bool = true):WindowBuilder
	{
		window.hardware = value;
		return this;
	}

	public function antialiasing(value:Int):WindowBuilder
	{
		window.antialiasing = value;
		return this;
	}

	public function colorDepth(value:Int):WindowBuilder
	{
		window.colorDepth = value;
		return this;
	}
}

/** Fluent builder for Graphaxe runtime defaults exported with the project. */
class GraphaxeRuntimeBuilder
{
	private final runtime:GraphaxeRuntimeSpec;

	public function new(runtime:GraphaxeRuntimeSpec)
	{
		this.runtime = runtime;
	}

	public function size(width:Int, height:Int):GraphaxeRuntimeBuilder
	{
		runtime.stageWidth = width;
		runtime.stageHeight = height;
		return this;
	}

	public function clearColor(value:Int):GraphaxeRuntimeBuilder
	{
		runtime.clearColor = value;
		return this;
	}

	public function clearAlpha(value:Float):GraphaxeRuntimeBuilder
	{
		runtime.clearAlpha = value;
		return this;
	}

	public function contentScaleFactor(value:Float):GraphaxeRuntimeBuilder
	{
		runtime.contentScaleFactor = value;
		return this;
	}

	public function autoClear(?value:Bool = true):GraphaxeRuntimeBuilder
	{
		runtime.autoClear = value;
		return this;
	}

	public function antialiasing(value:Int):GraphaxeRuntimeBuilder
	{
		runtime.antialiasing = value;
		return this;
	}

	public function antialiasMode(value:AntialiasMode):GraphaxeRuntimeBuilder
	{
		runtime.antialiasMode = value;
		return this;
	}

	public function scaleMode(value:ScaleMode):GraphaxeRuntimeBuilder
	{
		runtime.scaleMode = value;
		return this;
	}

	public function stageAlign(value:StageAlign):GraphaxeRuntimeBuilder
	{
		runtime.stageAlign = value;
		return this;
	}

	public function graphicsProfile(value:GraphicsProfile):GraphaxeRuntimeBuilder
	{
		runtime.graphicsProfile = value;
		return this;
	}

	/** Allows the generated runtime to fall back to a compatible lower graphics profile when needed. */
	public function allowGraphicsProfileFallback(?value:Bool = true):GraphaxeRuntimeBuilder
	{
		runtime.allowGraphicsProfileFallback = value;
		return this;
	}

	/** Selects the preferred renderer backend for the generated runtime. */
	public function renderBackend(value:RenderBackend):GraphaxeRuntimeBuilder
	{
		runtime.renderBackend = RenderBackend.normalize(value);
		return this;
	}

	public function mainLoop(configure:MainLoopBuilder->Void):GraphaxeRuntimeBuilder
	{
		if (runtime.mainLoop == null) runtime.mainLoop = new GraphaxeMainLoopSpec();
		if (configure != null) configure(new MainLoopBuilder(runtime.mainLoop));
		return this;
	}
}

/** Fluent builder for Graphaxe main-loop defaults exported with the project. */
class MainLoopBuilder
{
	private final loop:GraphaxeMainLoopSpec;

	public function new(loop:GraphaxeMainLoopSpec)
	{
		this.loop = loop;
	}

	public function mode(value:MainLoopMode):MainLoopBuilder
	{
		loop.mode = value;
		return this;
	}

	public function profile(value:MainLoopProfile):MainLoopBuilder
	{
		loop.profile = value;
		return this;
	}

	public function targetFrameRate(value:Float):MainLoopBuilder
	{
		loop.targetFrameRate = value;
		return this;
	}

	public function vsyncMode(value:VSyncMode):MainLoopBuilder
	{
		loop.vsyncMode = value;
		return this;
	}

	public function frameMetricsMode(value:FrameMetricsMode):MainLoopBuilder
	{
		loop.frameMetricsMode = value;
		return this;
	}
}
