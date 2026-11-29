package gx.build;

import gx.assets.AssetCacheHint;
import gx.rendering.AntialiasMode;
import gx.rendering.GraphicsProfile;
import gx.rendering.RenderBackend;
import gx.runtime.FrameMetricsMode;
import gx.runtime.MainLoopMode;
import gx.runtime.MainLoopProfile;
import gx.runtime.VSyncMode;
import gx.utils.ScaleMode;
import gx.utils.StageAlign;

@:structInit
/**
 * Declarative project specification consumed by the Graphaxe build pipeline.
 */
class ProjectSpec
{
	/** Application identity and output settings. */
	public var app:AppSpec = new AppSpec();

	/** Default host window export settings. */
	public var window:WindowSpec = new WindowSpec();

	/** Source directories added to the generated Haxe project. */
	public var sources:Array<String> = [];

	/** Haxelibs or source libraries contributed to the build. */
	public var libraries:Array<LibrarySpec> = [];

	/** Haxe defines contributed to the build. */
	public var defines:Array<Define> = [];

	/** Raw Haxe compiler flags contributed to the build. */
	public var haxeflags:Array<HaxeFlag> = [];

	/** Asset inclusion rules. */
	public var assets:Array<AssetRule> = [];

	/** Optional typed asset catalog generation settings. */
	public var assetCatalog:AssetCatalogSpec = null;

	/** Native libraries contributed to the build. */
	public var nativeLibraries:Array<NativeLibrarySpec> = [];

	/** External build hook commands. */
	public var hooks:Array<BuildCommand> = [];

	/** Target-conditional overrides. */
	public var targets:Array<TargetRule> = [];

	/** Optional default Graphaxe runtime settings to embed into generated output. */
	public var graphaxe:GraphaxeRuntimeSpec = null;

	/** Raw Lime XML lines copied verbatim into generated output. */
	public var raw:RawLimePassthrough = null;

	/** Creates an empty project specification. */
	public function new() {}
}

@:structInit
/** Application identity and output settings for a build. */
class AppSpec
{
	/** Fully-qualified original entry class name. When omitted inline entry config defaults to the declaring class. */
	public var mainClass:String = null;
	public var path:String = "bin";
	public var file:String = null;
	public var title:String = null;
	public var packageName:String = null;
	public var version:String = null;
	public var company:String = null;
	public var icon:String = null;

	/** Pictures drawn for one size of the icon, used there in place of `icon` made larger or smaller. */
	public var iconSizes:Array<IconSize> = [];

	/** Creates an empty application spec. */
	public function new() {}
}

@:structInit
/** A picture for one size of the application's icon. */
class IconSize
{
	/** The square picture, which is `size` pixels across. */
	public var path:String = null;
	public var size:Int = 0;

	/** Optional build condition controlling where the picture is used. */
	public var condition:BuildCondition = null;

	/** Creates an empty icon size. */
	public function new() {}
}

@:structInit
/** Host window export settings for generated builds. */
class WindowSpec
{
	public var width:Int = 1280;
	public var height:Int = 720;
	public var background:Int = 0x101820;
	public var fps:Int = 60;
	public var resizable:Bool = true;
	public var allowHighDPI:Bool = true;
	public var depthBuffer:Bool = true;
	public var stencilBuffer:Bool = true;
	public var vsync:Bool = false;
	public var fullscreen:Bool = false;
	public var hidden:Bool = false;
	public var maximized:Bool = false;
	public var minimized:Bool = false;
	public var borderless:Bool = false;
	public var alwaysOnTop:Bool = false;
	/** Which ways up a phone or tablet may show the app; `null` leaves it to the device. */
	public var orientation:Null<WindowOrientation> = null;
	public var hardware:Bool = true;
	public var antialiasing:Int = 0;
	public var colorDepth:Int = 0;
	public var x:Null<Int> = null;
	public var y:Null<Int> = null;

	/** Creates an empty window spec with Graphaxe defaults. */
	public function new() {}
}

@:structInit
/** Haxelib or source library contribution for a build. */
class LibrarySpec
{
	public var name:String = "";
	public var path:String = null;
	public var version:String = null;
	public var condition:BuildCondition = null;

	/** Creates an empty library spec. */
	public function new() {}

	/**
	 * Creates a library spec targeting a haxelib or source path.
	 *
	 * @param name Library name.
	 * @param path Optional explicit source path.
	 * @param version Optional version constraint.
	 * @param condition Optional build condition.
	 * @return A configured library spec.
	 */
	public static function haxelib(name:String, ?path:String, ?version:String, ?condition:BuildCondition):LibrarySpec
	{
		var library = new LibrarySpec();
		library.name = name;
		library.path = path;
		library.version = version;
		library.condition = BuildCondition.clone(condition);
		return library;
	}
}

@:structInit
/** Raw Haxe compiler flag contributed to a build. */
class HaxeFlag
{
	public var name:String = "";
	public var value:String = null;
	public var condition:BuildCondition = null;

	/** Creates an empty compiler flag entry. */
	public function new() {}

	/**
	 * Creates a named compiler flag.
	 *
	 * @param name Flag name.
	 * @param value Optional flag value.
	 * @param condition Optional build condition.
	 * @return A configured compiler flag.
	 */
	public static function named(name:String, ?value:String, ?condition:BuildCondition):HaxeFlag
	{
		var flag = new HaxeFlag();
		flag.name = name;
		flag.value = value;
		flag.condition = BuildCondition.clone(condition);
		return flag;
	}
}

@:structInit
/** Asset inclusion rule for the Graphaxe build pipeline. */
class AssetRule
{
	public var source:String = "";
	public var rename:String = null;
	public var namespace:String = null;
	public var include:Array<String> = [];
	public var exclude:Array<String> = [];
	public var cacheHint:AssetCacheHint = AssetCacheHint.AUTO;
	public var atlas:AssetAtlasMode = AssetAtlasMode.AUTO;
	public var alias:String = null;
	public var catalogMode:AssetCatalogMode = AssetCatalogMode.TYPED;
	public var packaging:AssetPackaging = AssetPackaging.EMBED;
	public var texturePack:AssetTextureSpec = null;
	/** How the rule's pictures are cropped and packed, or null to leave them as they are. */
	public var pictures:AssetPictureSpec = null;
	/** Optional shipping pack name. Enabled by the asset_packs build define. */
	public var packName:String = null;
	public var condition:BuildCondition = null;

	/** Creates an empty asset rule. */
	public function new() {}

	/**
	 * Creates an embedded asset rule.
	 *
	 * @param source Source file or directory.
	 * @param rename Optional output rename.
	 * @param condition Optional build condition.
	 * @return A configured asset rule.
	 */
	public static function embed(source:String, ?rename:String, ?condition:BuildCondition):AssetRule
	{
		var rule = new AssetRule();
		rule.source = source;
		rule.rename = rename;
		rule.packaging = AssetPackaging.EMBED;
		rule.condition = BuildCondition.clone(condition);
		return rule;
	}

	/**
	 * Creates a copied asset rule.
	 *
	 * @param source Source file or directory.
	 * @param rename Optional output rename.
	 * @param condition Optional build condition.
	 * @return A configured asset rule.
	 */
	public static function copy(source:String, ?rename:String, ?condition:BuildCondition):AssetRule
	{
		var rule = new AssetRule();
		rule.source = source;
		rule.rename = rename;
		rule.packaging = AssetPackaging.COPY;
		rule.condition = BuildCondition.clone(condition);
		return rule;
	}

	/**
	 * Creates an external asset rule.
	 *
	 * @param source Source file or directory.
	 * @param rename Optional output rename.
	 * @param condition Optional build condition.
	 * @return A configured asset rule.
	 */
	public static function external(source:String, ?rename:String, ?condition:BuildCondition):AssetRule
	{
		var rule = new AssetRule();
		rule.source = source;
		rule.rename = rename;
		rule.packaging = AssetPackaging.EXTERNAL;
		rule.condition = BuildCondition.clone(condition);
		return rule;
	}

	/**
	 * Creates a texture asset rule with texture-pipeline settings.
	 *
	 * @param source Source file or directory.
	 * @param mode Texture pipeline mode.
	 * @param rename Optional output rename.
	 * @param profile Packed texture profile.
	 * @param condition Optional build condition.
	 * @return A configured texture asset rule.
	 */
	public static function texture(source:String, mode:AssetTextureMode = AssetTextureMode.PACKED, ?rename:String,
			profile:PackedTextureProfile = PackedTextureProfile.SMART, ?condition:BuildCondition):AssetRule
	{
		var rule = copy(source, rename, condition);
		rule.texturePack = AssetTextureSpec.simple(mode, profile);
		return rule;
	}

	/**
	 * Cooks PNGs to upload-ready RGBA8 KTX2 using Khronos' build-time `ktx` tool.
	 * Keep the source PNGs in the package when callers also load them directly by path.
	 */
	public function cooked(?options:{?mipmaps:Bool, ?keepRawFallback:Bool}):AssetRule
	{
		if (texturePack == null) texturePack = AssetTextureSpec.simple();
		texturePack.mode = AssetTextureMode.PACKED;
		texturePack.cook = true;
		texturePack.mipmaps = options != null && options.mipmaps == true;
		texturePack.keepRawFallback = options == null || options.keepRawFallback != false;
		return this;
	}

	/**
	 * Crops the clear edges off the folder's PNGs, and keeps one copy of pictures that are the same or mirror images. Each
	 * picture is drawn as before, at its own size, under its own name.
	 *
	 * They stay separate files, which suits art that comes and goes a little at a time. Art that loads together loads faster
	 * from pages ({@link atlased}).
	 *
	 * @param options `trim`, false to keep clear edges (the pictures of a tile map must be whole cells). `mirror`, false to
	 * keep mirror images as pictures of their own.
	 * @return This asset rule for fluent chaining.
	 */
	public function compacted(?options:{?trim:Bool, ?mirror:Bool}):AssetRule
	{
		pictures = new AssetPictureSpec();
		if (options != null && options.trim == false) pictures.trim = false;
		if (options != null && options.mirror == false) pictures.mirror = false;
		return this;
	}

	/**
	 * Packs the folder's PNGs on atlas pages, cropped and kept once as {@link compacted} does. Each picture is drawn as
	 * before, at its own size, under its own name.
	 *
	 * @param options `trim` and `mirror` as for {@link compacted}. `pageSize`, the most a page measures each way: a power of
	 * two, 2048 unless given. `padding`, the pixels around a picture that repeat its edge, 2 unless given. `perFolder`, true
	 * for each folder inside this one to have pages of its own, so one character's or place's art loads by itself.
	 * @return This asset rule for fluent chaining.
	 */
	public function atlased(?options:{?pageSize:Int, ?padding:Int, ?trim:Bool, ?mirror:Bool, ?perFolder:Bool}):AssetRule
	{
		compacted(options != null ? {trim: options.trim, mirror: options.mirror} : null);
		pictures.pages = true;
		if (options != null && options.pageSize != null) pictures.pageSize = options.pageSize;
		if (options != null && options.padding != null) pictures.padding = options.padding;
		if (options != null && options.perFolder == true) pictures.perFolder = true;
		return this;
	}

	/** Places this rule's files in a named shipping pack when asset_packs is enabled. */
	public function pack(name:String):AssetRule
	{
		packName = name;
		return this;
	}

	/**
	 * Selects how this asset rule participates in the generated catalog.
	 *
	 * @param value Catalog mode for the rule.
	 * @return This asset rule for fluent chaining.
	 */
	public function catalog(value:AssetCatalogMode):AssetRule
	{
		catalogMode = value;
		return this;
	}

	/**
	 * Configures this asset rule as a manifest-backed root instead of generating one typed leaf per file.
	 *
	 * @return This asset rule for fluent chaining.
	 */
	public function manifest():AssetRule
	{
		catalogMode = AssetCatalogMode.MANIFEST;
		return this;
	}

	/**
	 * Configures this asset rule to emit ordinary typed catalog entries for each matching file.
	 *
	 * @return This asset rule for fluent chaining.
	 */
	public function typed():AssetRule
	{
		catalogMode = AssetCatalogMode.TYPED;
		return this;
	}

	/** A copy of this rule that can be changed without changing this one. */
	@:dox(hide)
	public function clone():AssetRule
	{
		var result = new AssetRule();
		result.source = source;
		result.rename = rename;
		result.namespace = namespace;
		result.include = include != null ? include.copy() : [];
		result.exclude = exclude != null ? exclude.copy() : [];
		result.cacheHint = cacheHint;
		result.atlas = atlas;
		result.alias = alias;
		result.catalogMode = catalogMode;
		result.packaging = packaging;
		result.texturePack = texturePack != null ? texturePack.clone() : null;
		result.pictures = pictures != null ? pictures.clone() : null;
		result.packName = packName;
		result.condition = BuildCondition.clone(condition);
		return result;
	}
}

@:structInit
/** How an asset rule's pictures are cropped and packed. Set by {@link AssetRule.compacted} and {@link AssetRule.atlased}. */
class AssetPictureSpec
{
	/** Crop clear edges. Off, every picture keeps its whole size, as the cells of a tile map must. */
	public var trim:Bool = true;
	/** Keep one copy of pictures that are mirror images. Off, only pictures that are the same share one. */
	public var mirror:Bool = true;
	/** Pack the pictures on atlas pages. Off, they stay separate files. */
	public var pages:Bool = false;
	/** The most a page measures each way, in pixels. A power of two. */
	public var pageSize:Int = 2048;
	/** Pixels around each picture on a page, which repeat its edge. */
	public var padding:Int = 2;
	/** Give each folder inside the rule's pages of its own. */
	public var perFolder:Bool = false;

	/** Creates a spec that crops pictures and leaves them separate files. */
	public function new() {}

	@:dox(hide)
	public function clone():AssetPictureSpec
	{
		var result = new AssetPictureSpec();
		result.trim = trim;
		result.mirror = mirror;
		result.pages = pages;
		result.pageSize = pageSize;
		result.padding = padding;
		result.perFolder = perFolder;
		return result;
	}
}

@:structInit
/** Texture-pipeline settings applied to a matching asset rule. */
class AssetTextureSpec
{
	/** Cook PNGs to RGBA8 KTX2 with Khronos' `ktx` tool, independently of GPU compression. */
	public var cook:Bool = false;
	/** Include precomputed resolution levels in cooked KTX2. Only meaningful when cook is enabled. */
	public var mipmaps:Bool = false;
	public var mode:AssetTextureMode = AssetTextureMode.PACKED;
	public var profile:PackedTextureProfile = PackedTextureProfile.SMART;
	/** Keep the authored PNG in the package alongside its cooked KTX2. */
	public var keepRawFallback:Bool = true;

	/** Creates an empty texture spec. */
	public function new() {}

	/**
	 * Creates a simple texture spec.
	 *
	 * @param mode Texture pipeline mode.
	 * @param profile Packed texture profile.
	 * @param keepRawFallback Whether raw texture copies should be retained as fallback assets.
	 * @return A configured texture spec.
	 */
	public static function simple(mode:AssetTextureMode = AssetTextureMode.PACKED, profile:PackedTextureProfile = PackedTextureProfile.SMART,
			keepRawFallback:Bool = true):AssetTextureSpec
	{
		var texture = new AssetTextureSpec();
		texture.mode = mode;
		texture.profile = profile;
		texture.keepRawFallback = keepRawFallback;
		return texture;
	}

	@:dox(hide)
	public function clone():AssetTextureSpec
	{
		var result = new AssetTextureSpec();
		result.mode = mode;
		result.profile = profile;
		result.keepRawFallback = keepRawFallback;
		result.cook = cook;
		result.mipmaps = mipmaps;
		return result;
	}
}

abstract AssetTextureMode(String) from String to String
{
	/** Run the texture pipeline and generate packed variants when `texture_compression` is enabled. */
	public static inline final PACKED:AssetTextureMode = "packed";

	/** Keep textures as raw source assets only. */
	public static inline final RAW:AssetTextureMode = "raw";
}

/** Named texture profile groups understood by the Graphaxe texture pipeline. */
abstract PackedTextureProfile(String) from String to String
{
	/** Select a profile automatically from the current target. */
	public static inline final SMART:PackedTextureProfile = "smart";

	/** Emit mobile-oriented compressed families. */
	public static inline final MOBILE:PackedTextureProfile = "mobile";

	/** Emit desktop-oriented compressed families. */
	public static inline final DESKTOP:PackedTextureProfile = "desktop";

	/** Emit both mobile and desktop compressed families. */
	public static inline final MOBILE_AND_DESKTOP:PackedTextureProfile = "mobile_and_desktop";
}

/** Controls atlas detection behavior for an asset rule. */
abstract AssetAtlasMode(String) from String to String
{
	/** Detect atlas-like assets automatically. */
	public static inline final AUTO:AssetAtlasMode = "auto";

	/** Never treat the asset as an atlas source. */
	public static inline final IGNORE:AssetAtlasMode = "ignore";

	/** Force atlas treatment when possible. */
	public static inline final FORCE:AssetAtlasMode = "force";
}

/** Controls how matching assets are packaged into generated output. */
abstract AssetPackaging(String) from String to String
{
	/** Embed assets directly in the application bundle. */
	public static inline final EMBED:AssetPackaging = "embed";

	/** Copy assets alongside the build output. */
	public static inline final COPY:AssetPackaging = "copy";

	/** Treat assets as external runtime dependencies. */
	public static inline final EXTERNAL:AssetPackaging = "external";
}

/** Controls how an asset rule appears in the generated Graphaxe catalog. */
abstract AssetCatalogMode(String) from String to String
{
	/** Generate the normal typed per-file catalog entries. */
	public static inline final TYPED:AssetCatalogMode = "typed";

	/** Generate one manifest-backed root entry instead of one typed entry per matching file. */
	public static inline final MANIFEST:AssetCatalogMode = "manifest";
}

@:structInit
/** Typed asset catalog generation settings. */
class AssetCatalogSpec
{
	public var packageName:String = null;
	public var bundles:Array<AssetBundleSpec> = [];
	public var decoders:Array<AssetDecoderSpec> = [];

	/** Creates an empty asset catalog spec. */
	public function new() {}
}

@:structInit
/** Named typed-asset bundle definition. */
class AssetBundleSpec
{
	public var name:String = "";
	public var include:Array<String> = [];
	public var exclude:Array<String> = [];

	/** Creates an empty bundle spec. */
	public function new() {}

	/**
	 * Creates a named asset bundle spec.
	 *
	 * @param name Bundle name.
	 * @param include Include globs or asset ids.
	 * @param exclude Optional exclude globs or asset ids.
	 * @return A configured bundle spec.
	 */
	public static function named(name:String, ?include:Array<String>, ?exclude:Array<String>):AssetBundleSpec
	{
		var bundle = new AssetBundleSpec();
		bundle.name = name;
		bundle.include = include != null ? include.copy() : [];
		bundle.exclude = exclude != null ? exclude.copy() : [];
		return bundle;
	}
}

@:structInit
/** Decoder registration for generated typed asset accessors. */
class AssetDecoderSpec
{
	public var pattern:String = "";
	public var source:AssetDecoderSource = AssetDecoderSource.JSON;
	public var typeName:String = "";
	public var methodPath:String = "";

	/** Creates an empty decoder spec. */
	public function new() {}

	/**
	 * Creates a typed asset decoder registration.
	 *
	 * @param pattern Asset id or glob pattern.
	 * @param typeName Fully-qualified Haxe type name returned by the decoder.
	 * @param methodPath Fully-qualified static decoder method path.
	 * @param source Raw asset source kind passed to the decoder.
	 * @return A configured decoder spec.
	 */
	public static function decode(pattern:String, typeName:String, methodPath:String, source:AssetDecoderSource = AssetDecoderSource.JSON):AssetDecoderSpec
	{
		var decoder = new AssetDecoderSpec();
		decoder.pattern = pattern;
		decoder.typeName = typeName;
		decoder.methodPath = methodPath;
		decoder.source = source;
		return decoder;
	}
}

/** Source payload kind consumed by an asset decoder. */
abstract AssetDecoderSource(String) from String to String
{
	/** Decode from JSON text. */
	public static inline final JSON:AssetDecoderSource = "json";
	/** Decode from plain text. */
	public static inline final TEXT:AssetDecoderSource = "text";
	/** Decode from XML text. */
	public static inline final XML:AssetDecoderSource = "xml";
	/** Decode from raw bytes. */
	public static inline final BYTES:AssetDecoderSource = "bytes";
}

@:structInit
/** Native library contribution for a build. */
class NativeLibrarySpec
{
	public var name:String = "";
	public var haxelib:String = null;
	public var path:String = null;
	public var condition:BuildCondition = null;

	/** Creates an empty native library spec. */
	public function new() {}

	/**
	 * Creates a native library spec.
	 *
	 * @param name Native library name.
	 * @param haxelib Optional owning haxelib name.
	 * @param path Optional explicit path.
	 * @param condition Optional build condition.
	 * @return A configured native library spec.
	 */
	public static function named(name:String, ?haxelib:String, ?path:String, ?condition:BuildCondition):NativeLibrarySpec
	{
		var library = new NativeLibrarySpec();
		library.name = name;
		library.haxelib = haxelib;
		library.path = path;
		library.condition = BuildCondition.clone(condition);
		return library;
	}
}

@:structInit
/** Target-conditional override block inside a project spec. */
class TargetRule
{
	public var condition:BuildCondition = null;
	public var libraries:Array<LibrarySpec> = [];
	public var defines:Array<Define> = [];
	public var haxeflags:Array<HaxeFlag> = [];
	public var assets:Array<AssetRule> = [];
	public var nativeLibraries:Array<NativeLibrarySpec> = [];
	public var hooks:Array<BuildCommand> = [];
	public var raw:RawLimePassthrough = null;

	/** Creates an empty target rule. */
	public function new() {}
}

@:structInit
/** Raw Lime XML lines to copy verbatim into generated output. */
class RawLimePassthrough
{
	public var xmlLines:Array<String> = [];

	/** Creates an empty passthrough block. */
	public function new() {}
}

@:structInit
/** Default Graphaxe runtime settings embedded into generated output. */
class GraphaxeRuntimeSpec
{
	public var stageWidth:Int = 0;
	public var stageHeight:Int = 0;
	public var clearColor:Int = 0x101820;
	public var clearAlpha:Float = 1.0;
	public var contentScaleFactor:Float = 0.0;
	public var autoClear:Bool = true;
	public var antialiasing:Int = 0;
	public var antialiasMode:AntialiasMode = AntialiasMode.OFF;
	public var scaleMode:ScaleMode = ScaleMode.NO_SCALE;
	public var stageAlign:StageAlign = StageAlign.TOP_LEFT;
	/** Requested Graphaxe hardware profile policy for the generated runtime config. */
	public var graphicsProfile:GraphicsProfile = GraphicsProfile.AUTO;
	/** Allows fallback to a lower compatible graphics profile when the requested one is unavailable. */
	public var allowGraphicsProfileFallback:Bool = true;
	/** Preferred runtime renderer backend. `AUTO` preserves the existing OpenGL renderer path. */
	public var renderBackend:RenderBackend = RenderBackend.AUTO;
	public var mainLoop:GraphaxeMainLoopSpec = null;

	/** Creates an empty runtime spec with Graphaxe defaults. */
	public function new() {}
}

@:structInit
/** Default Graphaxe main-loop settings embedded into generated output. */
class GraphaxeMainLoopSpec
{
	public var mode:MainLoopMode = MainLoopMode.HOST_DRIVEN;
	public var profile:MainLoopProfile = MainLoopProfile.BALANCED;
	public var targetFrameRate:Float = 0.0;
	public var vsyncMode:VSyncMode = VSyncMode.OFF;
	public var frameMetricsMode:FrameMetricsMode = FrameMetricsMode.RENDER;

	/** Creates an empty Graphaxe main-loop spec with default values. */
	public function new() {}
}
