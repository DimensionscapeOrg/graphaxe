package gx.ui._internal;
import gx.display.BitmapData;
import gx.display.Canvas;
import gx.display.DisplayObject;
import gx.display.GridMode;
import gx.display.Image;
import gx.display.Sprite;
import gx.errors.StateError;
import gx.events.Event;
import gx.math.Rectangle;
import gx.runtime.GraphaxeRuntime;
import gx.textures.TextureTree;
import gx.textures.TextureTreeOptions;
import gx.textures.DynamicTextureAtlas;
import gx.textures.DynamicTextureAtlasOptions;
import gx.textures.TextureBatchMode;
import gx.textures.Texture;
import gx.textures.TextureSmoothing;
import gx.textures._internal.ShelfAtlasPacker;
import gx.ui.IControlSkin;
import gx.ui.Theme;
import gx.ui.ThemeSkinSource;
import gx.ui.ThemeTextureMode;

@:dox(hide)
class ThemeTextureCache
{
	private static inline final MIN_ATLAS_WIDTH:Int = 256;
	private static inline final SCALE_PRECISION:Float = 1000.0;

	private var bundles:Array<ThemeTextureCacheEntry> = [];
	private var owner:Theme;

	public function new(owner:Theme)
	{
		this.owner = owner;
	}

	public function invalidate():Void
	{
		for (entry in bundles)
		{
			if (entry != null && entry.bundle != null)
			{
				entry.bundle.dispose();
			}
		}
		bundles = [];
	}

	public function createSquareSkin(entry:String, fallbackFactory:Void->DisplayObject, defaultSize:Float):DisplayObject
	{
		return new ThemeTextureSkin(owner, entry, fallbackFactory, null, ThemeTextureSkinSizeMode.SQUARE, defaultSize, defaultSize);
	}

	public function createStretchSkin(entry:String, fallbackFactory:Void->DisplayObject, ?grid:Rectangle, defaultWidth:Float = 0.0, defaultHeight:Float = 0.0):DisplayObject
	{
		return new ThemeTextureSkin(owner, entry, fallbackFactory, grid, ThemeTextureSkinSizeMode.STRETCH, defaultWidth, defaultHeight);
	}

	public function getScaleKey(runtime:GraphaxeRuntime):Int
	{
		return Std.int(Math.round(resolveScale(runtime) * SCALE_PRECISION));
	}

	public function requireTexture(runtime:GraphaxeRuntime, entry:String):Texture
	{
		var bundle = getBundle(runtime);
		if (bundle == null)
		{
			return null;
		}

		var texture = bundle.textures.get(entry);
		if (texture == null)
		{
			throw new StateError('Theme skin entry is missing: $entry');
		}

		return texture;
	}

	private function getBundle(runtime:GraphaxeRuntime):ThemeTextureBundle
	{
		if (runtime == null) return null;

		pruneDisposedBundles();

		var scaleKey = getScaleKey(runtime);
		var failedEntryIndex = -1;
		for (index in 0...bundles.length)
		{
			var entry = bundles[index];
			if (entry.runtime == runtime && entry.scaleKey == scaleKey)
			{
				if (entry.bundle == null)
				{
					failedEntryIndex = index;
					break;
				}
				return entry.bundle;
			}
		}
		if (failedEntryIndex >= 0)
		{
			bundles.splice(failedEntryIndex, 1);
		}

		var bundle:ThemeTextureBundle = null;
		try
		{
			bundle = buildBundle(runtime, resolveScale(runtime));
		}
		catch (error:Dynamic)
		{
			#if debug
			trace("Theme texture build failed: " + Std.string(error));
			#end
		}

		if (bundle != null)
		{
			bundles.push(new ThemeTextureCacheEntry(runtime, scaleKey, bundle));
		}
		return bundle;
	}

	private function pruneDisposedBundles():Void
	{
		var index = bundles.length - 1;
		while (index >= 0)
		{
			var entry = bundles[index];
			if (entry == null || entry.runtime == null || entry.runtime.root == null)
			{
				if (entry != null && entry.bundle != null)
				{
					entry.bundle.dispose();
				}
				bundles.splice(index, 1);
			}
			index--;
		}
	}

	private function buildBundle(runtime:GraphaxeRuntime, scale:Float):ThemeTextureBundle
	{
		var sources = owner.buildTextureSkinSources();
		if (sources == null || sources.length == 0)
		{
			return new ThemeTextureBundle();
		}

		validateUniqueNames(sources);

		var captures:Array<ThemeTextureCapture> = [];
		var maxWidth:Int = 0;
		var totalArea:Int = 0;

		for (source in sources)
		{
			var canvas:Canvas = null;
			var capture:ThemeTextureCapture = null;
			var bitmap:BitmapData = null;
			try
			{
				if (source.bitmapFactory != null)
				{
					bitmap = source.bitmapFactory();
					if (bitmap == null)
					{
						throw new StateError('Theme skin source bitmap factory returned null: ${source.name}');
					}
				}
				else
				{
					canvas = source.factory != null ? source.factory() : null;
					if (canvas == null)
					{
						throw new StateError('Theme skin source factory returned null: ${source.name}');
					}

					canvas.resolution = scale;
					var directTexture = canvas.__captureDirectTexture();
					if (directTexture == null)
					{
						bitmap = canvas.__captureBitmapData();
					}
					if (bitmap == null && directTexture == null)
					{
						throw new StateError('Theme skin source did not rasterize: ${source.name}');
					}

					capture = new ThemeTextureCapture(source, canvas, directTexture, bitmap);
					captures.push(capture);
					canvas = null;
				}

				if (capture == null)
				{
					capture = new ThemeTextureCapture(source, null, null, bitmap);
					captures.push(capture);
				}
			}
			catch (error:Dynamic)
			{
				if (canvas != null)
				{
					canvas.dispose();
				}

				disposeCaptures(captures);
				throw error;
			}

			if (capture.width > maxWidth) maxWidth = capture.width;
			totalArea += capture.width * capture.height;
		}

		try
		{
			var bundle = switch (owner.textureMode)
			{
				case ATLAS:
					buildRuntimeAtlasBundle(runtime, captures, scale, maxWidth, totalArea);

				case PAGED_ATLAS:
					buildTextureTreeBundle(runtime, captures, scale);
			};
			disposeCaptures(captures);
			return bundle;
		}
		catch (error:Dynamic)
		{
			disposeCaptures(captures);
			throw error;
		}
	}

	private function buildRuntimeAtlasBundle(runtime:GraphaxeRuntime, captures:Array<ThemeTextureCapture>, scale:Float, maxWidth:Int, totalArea:Int):ThemeTextureBundle
	{
		var bundle = new ThemeTextureBundle();
		var atlas = new DynamicTextureAtlas(runtime, buildDynamicTextureAtlasOptions(runtime, captures, scale, maxWidth, totalArea));
		bundle.atlas = atlas;
		for (capture in captures)
		{
			var texture = if (capture.shouldPackAsTexture()) atlas.addTexture(capture.source.name, capture.texture) else atlas.addBitmapData(capture.source.name, capture.ensureBitmap());
			bundle.textures.set(capture.source.name, texture);
		}
		atlas.texture.data.allowFamilyPlacement=true;
		return bundle;
	}

	private function buildTextureTreeBundle(runtime:GraphaxeRuntime, captures:Array<ThemeTextureCapture>, scale:Float):ThemeTextureBundle
	{
		var bundle = new ThemeTextureBundle();
		var tree = new TextureTree(null, buildTextureTreeOptions(runtime, scale), runtime);
		bundle.tree = tree;
		for (capture in captures)
		{
			var texture = if (capture.shouldPackAsTexture()) tree.addTexture(capture.source.name, capture.texture) else tree.addBitmapData(capture.source.name, capture.ensureBitmap());
			bundle.textures.set(capture.source.name, texture);
		}
		// These generated pages are theme-owned, not caller-provided tree pages.
		for (i in 0...tree.pageCount) tree.getPageAt(i).texture.data.allowFamilyPlacement=true;
		return bundle;
	}

	private function buildDynamicTextureAtlasOptions(runtime:GraphaxeRuntime, captures:Array<ThemeTextureCapture>, scale:Float, maxWidth:Int, totalArea:Int):DynamicTextureAtlasOptions
	{
		var resolvedPadding = owner.textureAtlasPadding < Theme.MIN_TEXTURE_ATLAS_PADDING ? Theme.MIN_TEXTURE_ATLAS_PADDING : owner.textureAtlasPadding;
		var atlasWidth = estimateAtlasWidth(maxWidth, totalArea, resolvedPadding);
		var atlasHeight = measurePackedHeight(captures, atlasWidth, resolvedPadding);
		return new DynamicTextureAtlasOptions(atlasWidth, atlasHeight, resolvedPadding, scale, owner.atlasBuildMode);
	}

	private function buildTextureTreeOptions(runtime:GraphaxeRuntime, scale:Float):TextureTreeOptions
	{
		var resolvedPadding = owner.textureAtlasPadding < Theme.MIN_TEXTURE_ATLAS_PADDING ? Theme.MIN_TEXTURE_ATLAS_PADDING : owner.textureAtlasPadding;
		var options = owner.textureTreeOptions;
		options.scale = scale;
		if (options.padding < resolvedPadding) options.padding = resolvedPadding;
		if (options.resolveMode(runtime) == TextureBatchMode.ADVANCED && (options.familyId == null || options.familyId.length == 0))
		{
			options.familyId = buildPagedAtlasFamilyId(scale);
		}
		return options;
	}

	/** How high a page has to be for its own packer to find room for all of them, in this order. */
	private function measurePackedHeight(captures:Array<ThemeTextureCapture>, atlasWidth:Int, padding:Int):Int
	{
		var tallest = 1, enough = 0;
		for (capture in captures)
		{
			var height = capture.height + padding * 2;
			if (height > tallest) tallest = height;
			enough += height;
		}

		// As far down as they go with room to spare. Where the page ends there they can lie another way, and now and then need more
		var height = pack(captures, new ShelfAtlasPacker(atlasWidth, enough), padding);
		if (height < 1) return tallest;
		while (height < enough && pack(captures, new ShelfAtlasPacker(atlasWidth, height), padding) < 1) height += tallest;
		return height;
	}

	/** @return How far down the page they go, or `0` where there is no room for one of them. */
	private static function pack(captures:Array<ThemeTextureCapture>, packer:ShelfAtlasPacker, padding:Int):Int
	{
		var bottom = 0;
		for (capture in captures)
		{
			var place = packer.reserve(capture.width, capture.height, padding);
			if (place == null) return 0;
			if (place.bottom + padding > bottom) bottom = Std.int(place.bottom) + padding;
		}
		return bottom;
	}

	private function validateUniqueNames(sources:Array<ThemeSkinSource>):Void
	{
		var seen = new Map<String, Bool>();
		for (source in sources)
		{
			if (source == null || source.name == null || source.name.length == 0)
			{
				throw new StateError("Theme skin sources must have non-empty names.");
			}
			if (seen.exists(source.name))
			{
				throw new StateError('Theme skin sources must use unique names. Duplicate entry: ${source.name}');
			}
			seen.set(source.name, true);
		}
	}

	private function buildPagedAtlasFamilyId(scale:Float):String
	{
		return "theme-paged-atlas-" + Type.getClassName(Type.getClass(owner)) + "-" + Std.string(owner.__getTextureCacheRevision()) + "-"
			+ Std.string(getScaleKeyForScale(scale));
	}

	private function estimateAtlasWidth(maxEntryWidth:Int, totalArea:Int, padding:Int):Int
	{
		var minWidth:Int = Std.int(Math.max(MIN_ATLAS_WIDTH, maxEntryWidth + padding * 2));
		var estimated = Std.int(Math.ceil(Math.sqrt(totalArea) * 1.35));
		return nextPowerOfTwo(Std.int(Math.max(minWidth, estimated)));
	}

	private function disposeCaptures(captures:Array<ThemeTextureCapture>):Void
	{
		for (capture in captures)
		{
			if (capture != null)
			{
				capture.dispose();
			}
		}
	}

	private function nextPowerOfTwo(value:Int):Int
	{
		var result = 1;
		while (result < value)
		{
			result <<= 1;
		}
		return result;
	}

	private function resolveScale(runtime:GraphaxeRuntime):Float
	{
		if (runtime == null || runtime.config == null || runtime.config.contentScaleFactor <= 0.0)
		{
			return 1.0;
		}
		return runtime.config.contentScaleFactor;
	}

	private inline function getScaleKeyForScale(scale:Float):Int
	{
		return Std.int(Math.round(scale * SCALE_PRECISION));
	}
}

private class ThemeTextureSkin extends Sprite implements IControlSkin
{
	private var entry:String;
	private var fallbackFactory:Void->DisplayObject;
	private var fallbackSkin:DisplayObject;
	private var image:Image;
	private var owner:Theme;
	private var resolvedRevision:Int = -1;
	// Each window's runtime has pictures of its own, which go with it, and a skin may be moved from one to another.
	private var resolvedRuntime:GraphaxeRuntime = null;
	private var resolvedScaleKey:Null<Int> = null;
	private var scale9Grid:Rectangle;
	private var sizeMode:ThemeTextureSkinSizeMode;
	private var widthValue:Float;
	private var heightValue:Float;

	public function new(owner:Theme, entry:String, fallbackFactory:Void->DisplayObject, ?scale9Grid:Rectangle, sizeMode:ThemeTextureSkinSizeMode = STRETCH,
			defaultWidth:Float = 0.0, defaultHeight:Float = 0.0)
	{
		super();
		this.owner = owner;
		this.entry = entry;
		this.fallbackFactory = fallbackFactory;
		this.scale9Grid = scale9Grid != null ? scale9Grid.clone() : null;
		this.sizeMode = sizeMode;
		this.widthValue = defaultWidth;
		this.heightValue = defaultHeight;
		interactive = false;
		addEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
	}

	public override function dispose():Void
	{
		removeEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
		if (fallbackSkin != null)
		{
			fallbackSkin.dispose();
			fallbackSkin = null;
		}
		if (image != null)
		{
			image.dispose();
			image = null;
		}
		super.dispose();
	}

	public function setSize(width:Float, height:Float):Void
	{
		widthValue = width;
		heightValue = height;
		syncVisual();
		applySize();
	}

	public override function getLocalBounds(?out:Rectangle):Rectangle
	{
		if (out == null) out = new Rectangle();
		return out.setTo(0.0, 0.0, widthValue, heightValue);
	}

	public override function getLocalBoundsWidth():Float
	{
		return widthValue;
	}

	public override function getLocalBoundsHeight():Float
	{
		return heightValue;
	}

	private function onAddedToStage(_):Void
	{
		syncVisual();
		applySize();
	}

	private function syncVisual():Void
	{
		if (runtime == null || owner == null) return;

		var cache = owner.__getTextureCache();
		var revision = owner.__getTextureCacheRevision();
		var scaleKey = cache.getScaleKey(runtime);
		if (resolvedRuntime == runtime && resolvedRevision == revision && resolvedScaleKey == scaleKey && image != null)
		{
			return;
		}

		var texture:Texture = null;
		try
		{
			texture = owner.getSkinTexture(entry, runtime);
		}
		catch (_:Dynamic)
		{
			clearAtlasImage();
			ensureFallback();
			return;
		}
		if (texture == null)
		{
			clearAtlasImage();
			ensureFallback();
			return;
		}

		resolvedRuntime = runtime;
		resolvedRevision = revision;
		resolvedScaleKey = scaleKey;
		if (fallbackSkin != null)
		{
			if (fallbackSkin.parent == this) removeChild(fallbackSkin);
			fallbackSkin.dispose();
			fallbackSkin = null;
		}

		if (image == null)
		{
			image = new Image(texture);
			image.interactive = false;
			image.textureSmoothing = TextureSmoothing.NONE;
			image.gridMode = scale9Grid != null ? GridMode.Scale9(scale9Grid) : GridMode.None;
			addChild(image);
		}
		else
		{
			image.texture = texture;
			image.textureSmoothing = TextureSmoothing.NONE;
			image.gridMode = scale9Grid != null ? GridMode.Scale9(scale9Grid) : GridMode.None;
		}
	}

	private function ensureFallback():Void
	{
		if (fallbackSkin != null) return;
		if (fallbackFactory == null) return;
		fallbackSkin = fallbackFactory();
		if (fallbackSkin == null) return;
		fallbackSkin.interactive = false;
		addChild(fallbackSkin);
	}

	private function clearAtlasImage():Void
	{
		resolvedRuntime = null;
		resolvedScaleKey = null;
		if (image == null) return;
		if (image.parent == this) removeChild(image);
		image.dispose();
		image = null;
	}

	private function applySize():Void
	{
		var active = image != null ? cast(image, DisplayObject) : fallbackSkin;
		if (active == null) return;

		switch (sizeMode)
		{
			case STRETCH:
				active.width = widthValue;
				active.height = heightValue;

			case SQUARE:
				var size = Math.min(widthValue, heightValue);
				active.width = size;
				active.height = size;
		}
	}
}

private enum ThemeTextureSkinSizeMode
{
	STRETCH;
	SQUARE;
}

private class ThemeTextureCapture
{
	public var bitmap(default, null):BitmapData;
	public var canvas(default, null):Canvas;
	public var source(default, null):ThemeSkinSource;
	public var texture(default, null):Texture;
	public var width(get, never):Int;
	public var height(get, never):Int;

	public function new(source:ThemeSkinSource, canvas:Canvas, texture:Texture, bitmap:BitmapData)
	{
		this.source = source;
		this.canvas = canvas;
		this.texture = texture;
		this.bitmap = bitmap;
	}

	public function ensureBitmap():BitmapData
	{
		if (bitmap == null && texture != null)
		{
			bitmap = texture.toBitmapData();
		}
		return bitmap;
	}

	public function shouldPackAsTexture():Bool
	{
		return texture != null && texture.data != null && !texture.data.isRenderTarget();
	}

	public function dispose():Void
	{
		if (canvas != null)
		{
			canvas.dispose();
			canvas = null;
		}
		if (bitmap != null)
		{
			bitmap.dispose();
			bitmap = null;
		}
		texture = null;
	}

	private inline function get_width():Int
	{
		if (bitmap != null) return bitmap.width;
		return texture != null ? texture.nativeWidth : 0;
	}

	private inline function get_height():Int
	{
		if (bitmap != null) return bitmap.height;
		return texture != null ? texture.nativeHeight : 0;
	}
}

private class ThemeTextureBundle
{
	public var atlas:DynamicTextureAtlas;
	public var tree:TextureTree;
	public var textures(default, null):Map<String, Texture>;

	public function new()
	{
		textures = new Map();
	}

	public function dispose():Void
	{
		if (tree != null)
		{
			tree.dispose();
			tree = null;
		}
		if (atlas != null)
		{
			atlas.dispose();
			atlas = null;
		}
		textures = new Map();
	}
}

private class ThemeTextureCacheEntry
{
	public var bundle(default, null):ThemeTextureBundle;
	public var runtime(default, null):GraphaxeRuntime;
	public var scaleKey(default, null):Int;

	public function new(runtime:GraphaxeRuntime, scaleKey:Int, bundle:ThemeTextureBundle)
	{
		this.runtime = runtime;
		this.scaleKey = scaleKey;
		this.bundle = bundle;
	}
}
