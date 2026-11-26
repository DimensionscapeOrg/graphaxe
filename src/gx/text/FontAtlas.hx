package gx.text;

import gx.errors.ArgumentError;
import gx.text._internal.TextTileset;
import gx.math.Rectangle;
import gx.math.Point;
import gx.text._internal.SystemUtil;
import lime.graphics.Image;
import lime.graphics.ImageBuffer;
import lime.graphics.ImageType;
import lime.text.Glyph;
import gx.display.BitmapData;
import lime.utils.UInt8Array;
import haxe.ds.IntMap;
import haxe.ds.ObjectMap;
import haxe.ds.StringMap;
import lime.text.Font as LimeFont;
import gx.text.TextGlyphRasterizer.RasterizedGlyph;
import gx.text.engine.TextShapingSettings;
import gx.text.AntiAliasType;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureTree;
import gx.textures._internal.TextureArrayLayerAllocator;
#if (js && html5)
import js.Browser;
import js.html.CanvasElement;
import js.html.DivElement;
import js.html.Element;
import js.html.ImageData;
import js.lib.Uint8ClampedArray;
import haxe.io.Bytes;
#end

@:dox(hide)
final class FontAtlas {
	private var _ownerFont:Font;
	private var _font:LimeFont;
	private var _atlasMap:IntMap<AtlasCollection>;
	/** Its pages, where they're its own: those of a font with a texture tree. */
	private var _ownPages:GlyphPages;
	public var textureTree(default, null):TextureTree;

	/** Residency policy is fixed for a cache generation; live cached glyphs cannot migrate silently. */
	public function setTextureTree(value:TextureTree):TextureTree {
		if (value == textureTree) return value;
		if (_atlasMap.keys().hasNext()) throw new gx.errors.StateError("Configure glyphTextureTree before caching or prewarming the font.");
		if (value != null) {
			value.validateBitmapUpdates();
			if (value.options.scale != 1.0) throw new ArgumentError("Glyph TextureTree residency requires scale 1; glyph rasterization already accounts for display scale.");
		}
		return textureTree = value;
	}
	public static var atlasInspectorEnabled(get, set):Bool;
	public static var maxResidentAtlasBytes(get, set):Int;
	public static var residentAtlasBytes(get, never):Int;
	public static var residentAtlasPageCount(get, never):Int;
	/** Maximum source-byte budget for idle co-packed pages; live fields are never evicted. */
	public static var maxIdleSharedGlyphBytes(get,set):Int;
	private static function get_maxIdleSharedGlyphBytes():Int return gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer.maxIdleGlyphBytes;
	private static function set_maxIdleSharedGlyphBytes(value:Int):Int return gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer.maxIdleGlyphBytes = value;
	/** Release reusable idle residency without disturbing live fields or their placements. */
	public static function clearIdleSharedGlyphTextures():Void gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer.clearIdleSharedGlyphTextures();
	

	public function new(font:Font) {
		_ownerFont = font;
		@:privateAccess _font = font._font;
		_atlasMap = new IntMap();
		GlyphCacheManager.registerAtlas(this);
		// setup();
	}

	private function setup():Void {
		var numGlyphs:Int = _font.numGlyphs;
	}

	/**
	 * The atlas tile for a glyph at a size and raster phase, rasterized and placed on first use: `pixelRatio` pixels of
	 * the tile to one of the size, which may be more or fewer, and needn't be a whole number. With `strokeRadius` > 0
	 * it is the glyph's outline tile instead: its coverage grown by that many pixels (`TextGlyphRasterizer.stroke`).
	 */
	public function cacheGlyph(glyph:Glyph, size:Int, pixelRatio:Float = 1.0, xPhaseBucket:Int = 0, xPhaseBucketCount:Int = 1,
			?shapingSettings:TextShapingSettings, strokeRadius:Int = 0):GlyphRenderInfo {
		var atlas:AtlasCollection;

		if (_atlasMap.exists(size)) {
			atlas = _atlasMap.get(size);
		} else {
			@:privateAccess atlas = new AtlasCollection(_getPages());
			_atlasMap.set(size, atlas);
		}

		var info = atlas.addGlyph(glyph, _ownerFont, size, pixelRatio, xPhaseBucket, xPhaseBucketCount, shapingSettings, strokeRadius);
		if (info != null && Std.isOfType(info.tileset, AtlasObject)) {
			var page:AtlasObject = cast info.tileset;
			page.textureTree = textureTree;
		}
		return info;
	}

	private function _getPages():GlyphPages {
		if (textureTree == null) {
			return GlyphPages.shared;
		}

		if (_ownPages == null) {
			_ownPages = new GlyphPages(GlyphPages.OWN_PAGE_SIZE);
		}
		return _ownPages;
	}

	public function reset():Void {
		for (atlasCollection in _atlasMap) {
			if (atlasCollection != null) {
				atlasCollection.dispose();
			}
		}
		_atlasMap = new IntMap();
		if (_ownPages != null) {
			_ownPages.dispose();
			_ownPages = null;
		}
		GlyphCacheManager.markAtlasInspectorDirty();
	}

	public function dispose():Void {
		reset();
		GlyphCacheManager.unregisterAtlas(this);
	}

	public static function beginCacheBatch():Void {
		GlyphCacheManager.beginCacheBatch();
	}

	public static function endCacheBatch():Void {
		GlyphCacheManager.endCacheBatch();
	}

	@:allow(gx.text.AtlasCollection)
	private static inline function __isCacheBatchActive():Bool {
		return GlyphCacheManager.isCacheBatchActive();
	}

	@:allow(gx.text.AtlasCollection)
	private static function __registerPendingBatchCollection(collection:AtlasCollection):Void {
		GlyphCacheManager.registerPendingBatchCollection(collection);
	}

	public static function get_atlasInspectorEnabled():Bool {
		return GlyphCacheManager.atlasInspectorEnabled;
	}

	public static function set_atlasInspectorEnabled(value:Bool):Bool {
		return GlyphCacheManager.atlasInspectorEnabled = value;
	}

	public static function setAtlasInspectorEnabled(value:Bool):Void {
		atlasInspectorEnabled = value;
	}

	public static function showAtlasInspector():Void {
		GlyphCacheManager.showAtlasInspector();
	}

	public static function isAtlasInspectorSupported():Bool {
		return GlyphCacheManager.isAtlasInspectorSupported();
	}

	public static function refreshAtlasInspector():Void {
		GlyphCacheManager.refreshAtlasInspector();
	}

	public static function hideAtlasInspector():Void {
		GlyphCacheManager.hideAtlasInspector();
	}

	public static function __markAtlasInspectorDirty():Void {
		GlyphCacheManager.markAtlasInspectorDirty();
	}

	private static function get_maxResidentAtlasBytes():Int {
		return GlyphCacheManager.maxResidentAtlasBytes;
	}

	private static function set_maxResidentAtlasBytes(value:Int):Int {
		return GlyphCacheManager.maxResidentAtlasBytes = value;
	}

	private static function get_residentAtlasBytes():Int {
		return GlyphCacheManager.residentAtlasBytes;
	}

	private static function get_residentAtlasPageCount():Int {
		return GlyphCacheManager.residentAtlasPageCount;
	}

	@:allow(gx.text.AtlasObject)
	private static function __touchResidentAtlas(atlas:AtlasObject):Void {
		GlyphCacheManager.touchResidentAtlas(atlas);
	}

	@:allow(gx.text.AtlasPageSet)
	private static function __registerResidentAtlas(atlas:AtlasObject):Void {
		GlyphCacheManager.registerResidentAtlas(atlas);
	}

	@:allow(gx.text.AtlasPageSet)
	private static function __unregisterResidentAtlas(atlas:AtlasObject):Void {
		GlyphCacheManager.unregisterResidentAtlas(atlas);
	}

	private static function _enforceResidentAtlasBudget():Void {
		GlyphCacheManager.enforceResidentAtlasBudget();
	}

	#if (js && html5)
	/** Shows a page in the atlas inspector. */
	@:allow(gx.text.GlyphCacheManager)
	private static function _appendDebugAtlasPage(container:Element, atlas:AtlasObject, number:Int):Void {
		var document = Browser.document;
		var block:Element = document.createElement("div");
		block.setAttribute("style", "margin-bottom:12px;padding-bottom:12px;border-bottom:1px solid #ddd;");

		var label:Element = document.createElement("div");
		label.textContent = "page " + number + " | " + atlas.bitmapData.width + "x" + atlas.bitmapData.height + " | rects " + atlas.numRects
			+ " | alpha preview";
		label.setAttribute("style", "margin-bottom:6px;");
		block.appendChild(label);

		var canvas:CanvasElement = _createDebugCanvas(atlas.bitmapData);
		canvas.setAttribute("style",
			"display:block;background:#fff;border:1px solid #bbb;image-rendering:pixelated;width:" + _getDebugCanvasCssWidth(atlas.bitmapData.width)
			+ "px;height:auto;");
		block.appendChild(canvas);
		container.appendChild(block);
	}

	private static function _getDebugCanvasCssWidth(bitmapWidth:Int):Int {
		if (bitmapWidth <= 192) {
			return bitmapWidth * 2;
		}

		return bitmapWidth;
	}

	private static function _createDebugCanvas(bitmapData:BitmapData):CanvasElement {
		var rect:Rectangle = bitmapData.rect;
		var width:Int = Std.int(rect.width);
		var height:Int = Std.int(rect.height);
		var pixels:Bytes = bitmapData.getPixels(rect);

		var rgba:Uint8ClampedArray = new Uint8ClampedArray(width * height * 4);
		var writeIndex:Int = 0;
		var readIndex:Int = 0;
		while (readIndex <= pixels.length - 4) {
			var alpha:Int = pixels.get(readIndex + 3);
			var previewValue:Int = 255 - alpha;
			rgba[writeIndex++] = previewValue;
			rgba[writeIndex++] = previewValue;
			rgba[writeIndex++] = previewValue;
			rgba[writeIndex++] = 0xFF;
			readIndex += 4;
		}

		var canvas:CanvasElement = cast Browser.document.createElement("canvas");
		canvas.width = width;
		canvas.height = height;

		var context:js.html.CanvasRenderingContext2D = cast canvas.getContext("2d");
		var imageData:ImageData = new ImageData(rgba, width, height);
		context.putImageData(imageData, 0, 0);
		return canvas;
	}
	#end
}

private class PendingGlyphWrite {
	public var atlas:AtlasObject;
	public var bitmapData:BitmapData;
	public var x:Int;
	public var y:Int;

	public function new(atlas:AtlasObject, bitmapData:BitmapData, x:Int, y:Int) {
		this.atlas = atlas;
		this.bitmapData = bitmapData;
		this.x = x;
		this.y = y;
	}
}

private class AtlasGlyphPlacement {
	public var atlas:AtlasObject;
	public var tileIndex:Int;
	public var x:Int;
	public var y:Int;

	public function new(atlas:AtlasObject, tileIndex:Int, x:Int, y:Int) {
		this.atlas = atlas;
		this.tileIndex = tileIndex;
		this.x = x;
		this.y = y;
	}
}

/**
 * The pages that glyphs are kept in. Every font shares one set of them, at every size, weight and way it's drawn, so the
 * words on a screen are in one texture or two however many fonts and sizes they're in, and can be drawn along with the
 * pictures around them. A font with a texture tree has a set of its own, whose pages are small enough to go in the tree's.
 */
@:allow(gx.text.AtlasPageSet)
final class GlyphPages {
	public static inline var SHARED_PAGE_SIZE:Int = 512;
	public static inline var OWN_PAGE_SIZE:Int = 256;

	/** The pages of every font without a texture tree. */
	public static var shared(get, never):GlyphPages;

	private static var _shared:GlyphPages;
	private static var _nextTextureArrayFamilyId:Int = 0;

	/** The largest a page can be. */
	public var maxSize(default, null):Int;

	private var _pageSize:Int;
	private var _pageSetDimensions:Array<Int> = [];
	private var _pageSetsByDimension:IntMap<AtlasPageSet> = new IntMap();
	private var _arrayAllocators:Array<TextureArrayLayerAllocator> = [];
	private var _usersByAtlas:ObjectMap<AtlasObject, Array<AtlasRasterBucket>> = new ObjectMap();

	/** Pages of `pageSize` pixels a side, or as much more as a glyph needs. */
	public function new(pageSize:Int) {
		_pageSize = pageSize;
		maxSize = Std.int(Math.max(SystemUtil.MAX_TEXTURE_SIZE / 2, 512));
	}

	private static function get_shared():GlyphPages {
		// made when it's first wanted: how large a texture can be isn't known before there's a window
		if (_shared == null) {
			_shared = new GlyphPages(SHARED_PAGE_SIZE);
		}
		return _shared;
	}

	/** Makes room for a glyph of `bucket`'s. */
	public function place(bitmapData:BitmapData, bucket:AtlasRasterBucket):AtlasGlyphPlacement {
		var placement:AtlasGlyphPlacement = getPageSet(_resolvePageDimension(bitmapData.width, bitmapData.height)).reserveGlyphSlot(bitmapData);
		var users:Array<AtlasRasterBucket> = _usersByAtlas.get(placement.atlas);
		if (users == null) {
			_usersByAtlas.set(placement.atlas, [bucket]);
		} else if (users.indexOf(bucket) == -1) {
			users.push(bucket);
		}
		return placement;
	}

	/** `bucket` wants nothing more of a page, which goes if nobody else does. */
	public function leave(atlas:AtlasObject, bucket:AtlasRasterBucket):Void {
		var users:Array<AtlasRasterBucket> = _usersByAtlas.get(atlas);
		if (users == null) {
			return;
		}

		users.remove(bucket);
		if (users.length == 0) {
			_usersByAtlas.remove(atlas);
			if (atlas.pageSet != null) {
				atlas.pageSet.retire(atlas);
			}
		}
	}

	/** A page is going: nobody's glyphs are there any more. */
	private function _forget(atlas:AtlasObject):Void {
		var users:Array<AtlasRasterBucket> = _usersByAtlas.get(atlas);
		if (users == null) {
			return;
		}

		_usersByAtlas.remove(atlas);
		for (bucket in users) {
			bucket.evictAtlas(atlas);
		}
	}

	/** The smallest pages that something so large fits in. */
	public function getPageSet(requiredDimension:Int):AtlasPageSet {
		var bestDimension:Int = -1;
		for (dimension in _pageSetDimensions) {
			if (dimension >= requiredDimension && (bestDimension < 0 || dimension < bestDimension)) {
				bestDimension = dimension;
			}
		}

		if (bestDimension >= 0) {
			return _pageSetsByDimension.get(bestDimension);
		}

		var allocator:TextureArrayLayerAllocator = new TextureArrayLayerAllocator("text-atlas-family-" + requiredDimension + "-" + _nextTextureArrayFamilyId++);
		// A few pages of letters fit in a draw beside the pictures and boxes they're on, and that's most text.
		allocator.family.minimumLayers = 5;
		_arrayAllocators.push(allocator);
		var pageSet:AtlasPageSet = new AtlasPageSet(requiredDimension, this, allocator);
		_pageSetsByDimension.set(requiredDimension, pageSet);
		_pageSetDimensions.push(requiredDimension);
		return pageSet;
	}

	public function dispose():Void {
		for (pageSet in _pageSetsByDimension) {
			pageSet.dispose();
		}
		_pageSetDimensions = [];
		_pageSetsByDimension = new IntMap();
		_usersByAtlas = new ObjectMap();
		for (allocator in _arrayAllocators) {
			allocator.retire();
		}
		_arrayAllocators = [];
	}

	private inline function _resolvePageDimension(requiredWidth:Int, requiredHeight:Int):Int {
		var desiredDimension:Int = Std.int(Math.max(requiredWidth, requiredHeight)) + AtlasCollection.MARGIN;
		if (desiredDimension < _pageSize) {
			desiredDimension = _pageSize;
		}

		var resolvedDimension:Int = 1;
		while (resolvedDimension < desiredDimension && resolvedDimension < maxSize) {
			resolvedDimension <<= 1;
		}

		return resolvedDimension > maxSize ? maxSize : resolvedDimension;
	}
}

@:access(gx.text.AtlasObject)
@:allow(gx.text.AtlasRasterBucket)
final class AtlasCollection {
	public static inline var MARGIN:Int = 20;

	public var atlases(get, never):Array<AtlasObject>;

	private var _copyDestPoint:Point;
	private var _bucketsByKey:StringMap<AtlasRasterBucket>;
	private var _pages:GlyphPages;
	private var _ownsPages:Bool;
	private var _pendingGlyphWrites:Array<PendingGlyphWrite>;

	/** Keeps its glyphs in `pages`, or in some of its own. */
	private function new(?pages:GlyphPages) {
		_ownsPages = pages == null;
		_pages = _ownsPages ? new GlyphPages(GlyphPages.OWN_PAGE_SIZE) : pages;
		_copyDestPoint = new Point();
		_bucketsByKey = new StringMap();
		_pendingGlyphWrites = [];
	}

	public function addGlyph(glyph:Glyph, font:Font, size:Int, pixelRatio:Float = 1.0, xPhaseBucket:Int = 0, xPhaseBucketCount:Int = 1,
			?shapingSettings:TextShapingSettings, strokeRadius:Int = 0):GlyphRenderInfo {
		var resolvedShapingSettings:TextShapingSettings = TextShapingSettings.resolve(shapingSettings);
		var resolvedPixelRatioKey:Int = _resolvePixelRatioKey(pixelRatio);
		var resolvedPhaseBucketCount:Int = _resolvePhaseBucketCount(xPhaseBucketCount);
		var resolvedPhaseBucket:Int = _resolvePhaseBucket(xPhaseBucket, resolvedPhaseBucketCount);
		var resolvedStrokeRadius:Int = strokeRadius <= 0 ? 0 : (strokeRadius > TextGlyphRasterizer.MAX_STROKE_RADIUS ? TextGlyphRasterizer.MAX_STROKE_RADIUS : strokeRadius);
		var bucket:AtlasRasterBucket = _getOrCreateBucket(resolvedPixelRatioKey, resolvedPhaseBucket, resolvedPhaseBucketCount, resolvedShapingSettings,
			resolvedStrokeRadius);
		var glyphCodepoint:Int = cast(glyph, Int);
		var cachedRenderInfo:GlyphRenderInfo = bucket.getCachedGlyphRenderInfo(glyphCodepoint);
		if (cachedRenderInfo != null) {
			return cachedRenderInfo;
		}

		var renderedGlyph:RasterizedGlyph = TextGlyphRasterizer.rasterize(font, glyph, size, pixelRatio, xPhaseBucket, xPhaseBucketCount, resolvedShapingSettings);
		if (resolvedStrokeRadius > 0) {
			// An outline tile: the same raster grown by the stroke, kept in a bucket of its own beside the fills
			var fill:BitmapData = renderedGlyph.bitmapData;
			renderedGlyph = TextGlyphRasterizer.stroke(renderedGlyph, resolvedStrokeRadius);
			if (renderedGlyph.bitmapData != fill && fill != null) fill.dispose();
		}
		var bmd:BitmapData = renderedGlyph.bitmapData;
		if (bmd.width > _pages.maxSize || bmd.height > _pages.maxSize) {
			var size:String = '${bmd.width}x${bmd.height} > ${_pages.maxSize}x${_pages.maxSize}';
			bmd.dispose();
			throw new ArgumentError('Glyph exceeds atlas page size ($size)');
		}

		var useBatch:Bool = GlyphCacheManager.isCacheBatchActive();
		var placement:AtlasGlyphPlacement = _pages.place(bmd, bucket);
		var renderInfo:GlyphRenderInfo = new GlyphRenderInfo(placement.tileIndex, placement.atlas, renderedGlyph.offsetX, renderedGlyph.offsetY, renderedGlyph.renderScale,
			renderedGlyph.inkOffsetX, renderedGlyph.inkOffsetY, renderedGlyph.inkWidth, renderedGlyph.inkHeight);
		bucket.rememberGlyphRenderInfo(glyphCodepoint, renderInfo);
		if (useBatch) {
			_queuePendingGlyphWrite(placement.atlas, bmd, placement.x, placement.y);
		} else {
			_copyDestPoint.x = placement.x;
			_copyDestPoint.y = placement.y;
			placement.atlas.bitmapData.copyPixels(bmd, bmd.rect, _copyDestPoint, true);
			placement.atlas.markGlyphPixelsChanged(new Rectangle(placement.x,placement.y,bmd.width,bmd.height));
			GlyphCacheManager.markAtlasInspectorDirty();
			bmd.dispose();
			GlyphCacheManager.enforceResidentAtlasBudget();
		}

		return renderInfo;
	}

	private inline function _resolvePixelRatioKey(pixelRatio:Float):Int {
		return Std.int(Math.round((pixelRatio > 0.0 ? pixelRatio : 1.0) * 1000.0));
	}

	private inline function _resolvePhaseBucketCount(xPhaseBucketCount:Int):Int {
		return xPhaseBucketCount <= 1 ? 1 : xPhaseBucketCount;
	}

	private inline function _resolvePhaseBucket(xPhaseBucket:Int, resolvedPhaseBucketCount:Int):Int {
		var resolvedPhaseBucket:Int = xPhaseBucket % resolvedPhaseBucketCount;
		if (resolvedPhaseBucket < 0) {
			resolvedPhaseBucket += resolvedPhaseBucketCount;
		}

		return resolvedPhaseBucket;
	}

	private inline function _getShapingSharpnessKey(settings:TextShapingSettings):Int {
		return Std.int(Math.round(settings.sharpness));
	}

	private inline function _getShapingThicknessKey(settings:TextShapingSettings):Int {
		return Std.int(Math.round(settings.thickness));
	}

	private function _getOrCreateBucket(pixelRatioKey:Int, phaseBucket:Int, phaseBucketCount:Int, shapingSettings:TextShapingSettings,
			strokeRadius:Int = 0):AtlasRasterBucket {
		var bucketKey:String = _buildBucketKey(pixelRatioKey, phaseBucket, phaseBucketCount, shapingSettings);
		if (strokeRadius > 0) bucketKey += "|stroke" + strokeRadius;
		var bucket:AtlasRasterBucket = _bucketsByKey.get(bucketKey);
		if (bucket == null) {
			bucket = new AtlasRasterBucket(_pages);
			_bucketsByKey.set(bucketKey, bucket);
		}
		return bucket;
	}

	private function _buildBucketKey(pixelRatioKey:Int, phaseBucket:Int, phaseBucketCount:Int, shapingSettings:TextShapingSettings):String {
		return pixelRatioKey
			+ "|" + phaseBucket
			+ "|" + phaseBucketCount
			+ "|" + TextGlyphRasterizer.getSceneAntialiasRasterProfileKey()
			+ "|" + Std.string(shapingSettings.antiAliasType)
			+ "|" + _getShapingSharpnessKey(shapingSettings)
			+ "|" + _getShapingThicknessKey(shapingSettings);
	}

	private function get_atlases():Array<AtlasObject> {
		var result:Array<AtlasObject> = [];
		for (bucket in _bucketsByKey) {
			bucket.appendAtlases(result);
		}
		return result;
	}

	private inline function _queuePendingGlyphWrite(atlas:AtlasObject, bmd:BitmapData, x:Int, y:Int):Void {
		_pendingGlyphWrites.push(new PendingGlyphWrite(atlas, bmd, x, y));
		GlyphCacheManager.registerPendingBatchCollection(this);
	}

	public function flushPendingGlyphWrites():Void {
		if (_pendingGlyphWrites.length == 0) {
			return;
		}

		for (entry in _pendingGlyphWrites) {
			if (entry.atlas == null || entry.atlas.bitmapData == null || entry.bitmapData == null) {
				if (entry.bitmapData != null) entry.bitmapData.dispose();
				continue;
			}

			_copyDestPoint.x = entry.x;
			_copyDestPoint.y = entry.y;
			entry.atlas.bitmapData.copyPixels(entry.bitmapData, entry.bitmapData.rect, _copyDestPoint, true);
			entry.atlas.markGlyphPixelsChanged(new Rectangle(entry.x,entry.y,entry.bitmapData.width,entry.bitmapData.height));
			entry.bitmapData.dispose();
		}

		_pendingGlyphWrites = [];
		GlyphCacheManager.markAtlasInspectorDirty();
	}

	public function dispose():Void {
		for (bucket in _bucketsByKey) {
			if (bucket != null) {
				bucket.dispose();
			}
		}
		_bucketsByKey = new StringMap();
		if (_ownsPages) {
			_pages.dispose();
		}
		for (entry in _pendingGlyphWrites) {
			if (entry != null && entry.bitmapData != null) {
				entry.bitmapData.dispose();
			}
		}
		_pendingGlyphWrites = [];
	}
}

/** The glyphs of one font and size, drawn one way. */
final class AtlasRasterBucket {
	private var _glyphMap:IntMap<GlyphRenderInfo>;
	private var _glyphCodesByAtlas:ObjectMap<AtlasObject, Array<Int>>;
	private var _pages:GlyphPages;

	public function new(pages:GlyphPages) {
		_glyphMap = new IntMap();
		_glyphCodesByAtlas = new ObjectMap();
		_pages = pages;
	}

	public function getCachedGlyphRenderInfo(glyphCodepoint:Int):GlyphRenderInfo {
		var renderInfo:GlyphRenderInfo = _glyphMap.get(glyphCodepoint);
		if (renderInfo == null) {
			return null;
		}

		var atlas:AtlasObject = Std.isOfType(renderInfo.tileset, AtlasObject) ? cast renderInfo.tileset : null;
		if (atlas == null || atlas.isRetired || atlas.bitmapData == null) {
			_glyphMap.remove(glyphCodepoint);
			return null;
		}

		atlas.touch();
		return renderInfo;
	}

	public function rememberGlyphRenderInfo(glyphCodepoint:Int, renderInfo:GlyphRenderInfo):Void {
		_glyphMap.set(glyphCodepoint, renderInfo);
		var atlas:AtlasObject = Std.isOfType(renderInfo.tileset, AtlasObject) ? cast renderInfo.tileset : null;
		if (atlas == null) {
			return;
		}

		var glyphCodes:Array<Int> = _glyphCodesByAtlas.get(atlas);
		if (glyphCodes == null) {
			glyphCodes = [];
			_glyphCodesByAtlas.set(atlas, glyphCodes);
		}
		glyphCodes.push(glyphCodepoint);
		atlas.touch();
	}

	public function appendAtlases(target:Array<AtlasObject>):Void {
		for (atlas in _glyphCodesByAtlas.keys()) {
			if (target.indexOf(atlas) == -1) {
				target.push(atlas);
			}
		}
	}

	public function evictAtlas(atlas:AtlasObject):Void {
		if (atlas == null) {
			return;
		}

		var glyphCodes:Array<Int> = _glyphCodesByAtlas.get(atlas);
		if (glyphCodes != null) {
			for (glyphCodepoint in glyphCodes) {
				var renderInfo:GlyphRenderInfo = _glyphMap.get(glyphCodepoint);
				if (renderInfo != null && renderInfo.tileset == atlas) {
					_glyphMap.remove(glyphCodepoint);
				}
			}
			_glyphCodesByAtlas.remove(atlas);
		}
	}

	public function dispose():Void {
		for (atlas in _glyphCodesByAtlas.keys()) {
			_pages.leave(atlas, this);
		}
		_glyphMap = new IntMap();
		_glyphCodesByAtlas = new ObjectMap();
	}

	private function _getOrCreatePageSet(requiredDimension:Int):AtlasPageSet {
		return _pages.getPageSet(requiredDimension);
	}
}

final class AtlasPageSet {
	private static inline var GLYPH_PADDING:Int = 1;

	public var atlases(default, null):Array<AtlasObject>;
	public var pageDimension(default, null):Int;

	private var _arrayFamily:TextureArrayFamily;
	private var _currentAtlas:AtlasObject;
	private var _arrayAllocator:TextureArrayLayerAllocator;
	private var _lineHeight:Int;
	private var _nextX:Int;
	private var _nextY:Int;
	private var _owner:GlyphPages;

	public function new(pageDimension:Int, owner:GlyphPages, arrayAllocator:TextureArrayLayerAllocator) {
		this.pageDimension = pageDimension;
		this.atlases = [];
		this._arrayAllocator = arrayAllocator;
		this._arrayFamily = arrayAllocator.family;
		this._currentAtlas = null;
		this._nextX = 0;
		this._nextY = 0;
		this._lineHeight = 0;
		this._owner = owner;
	}

	public function appendAtlases(target:Array<AtlasObject>):Void {
		for (atlas in atlases) {
			target.push(atlas);
		}
	}

	public function reserveGlyphSlot(bitmapData:BitmapData):AtlasGlyphPlacement {
		if (_currentAtlas == null || _willOverflow(bitmapData.width, bitmapData.height)) {
			_beginNewPage();
		}

		if (_nextX > 0 && _nextX + bitmapData.width > pageDimension) {
			_nextX = 0;
			_nextY += _lineHeight + GLYPH_PADDING;
			_lineHeight = 0;
		}

		var reservedX:Int = _nextX;
		var reservedY:Int = _nextY;
		_currentAtlas.addRect(new Rectangle(reservedX, reservedY, bitmapData.width, bitmapData.height));
		_currentAtlas.touch();
		var tileIndex:Int = _currentAtlas.numRects - 1;
		_nextX += bitmapData.width + GLYPH_PADDING;
		_lineHeight = Std.int(Math.max(_lineHeight, bitmapData.height));
		return new AtlasGlyphPlacement(_currentAtlas, tileIndex, reservedX, reservedY);
	}

	public function evictAtlas(atlas:AtlasObject):Bool {
		if (atlas == null || !atlas.isEvictable()) {
			return false;
		}

		return retire(atlas);
	}

	/** Lets a page go, whoever has glyphs there. */
	public function retire(atlas:AtlasObject):Bool {
		if (!atlases.remove(atlas)) {
			return false;
		}

		if (_currentAtlas == atlas) {
			_currentAtlas = null;
		}
		_owner._forget(atlas);
		GlyphCacheManager.unregisterResidentAtlas(atlas);
		atlas.dispose();
		GlyphCacheManager.markAtlasInspectorDirty();
		return true;
	}

	public inline function isCurrentAtlas(atlas:AtlasObject):Bool {
		return atlas != null && atlas == _currentAtlas;
	}

	private inline function _willOverflow(newWidth:Int, newHeight:Int):Bool {
		var projectedX:Int = _nextX;
		var projectedY:Int = _nextY;
		if (projectedX > 0 && projectedX + newWidth > pageDimension) {
			projectedX = 0;
			projectedY += _lineHeight + GLYPH_PADDING;
		}

		return projectedY + newHeight > pageDimension;
	}

	private function _beginNewPage():Void {
		var atlas:AtlasObject = new AtlasObject(_createAtlasBitmapData(pageDimension, pageDimension), this, _arrayFamily,
			_arrayAllocator.allocate(), _arrayAllocator, true);
		atlases.push(atlas);
		_currentAtlas = atlas;
		_nextX = 0;
		_nextY = 0;
		_lineHeight = 0;
		GlyphCacheManager.registerResidentAtlas(atlas);
		GlyphCacheManager.markAtlasInspectorDirty();
	}

	private static function _createAtlasBitmapData(width:Int, height:Int):BitmapData {
		#if (js && html5)
		var pixelData:UInt8Array = new UInt8Array(width * height * 4);
		var buffer:ImageBuffer = new ImageBuffer(pixelData, width, height);
		buffer.premultiplied = false;
		buffer.transparent = true;
		var image:Image = new Image(buffer, 0, 0, width, height, null, ImageType.DATA);
		image.transparent = true;
		return BitmapData.fromImage(image, true);
		#else
		return new BitmapData(width, height, true, 0x00000000);
		#end
	}

	public function dispose():Void {
		for (atlas in atlases) {
			if (atlas == null) {
				continue;
			}
			GlyphCacheManager.unregisterResidentAtlas(atlas);
			atlas.dispose();
		}
		atlases = [];
		_currentAtlas = null;
		_arrayAllocator = null;
		_lineHeight = 0;
		_nextX = 0;
		_nextY = 0;
		_owner = null;
	}
}

final class AtlasObject extends TextTileset {
	/** Optional co-packed GPU destination; CPU glyph coordinates remain page-local. */
	@:allow(gx.text.FontAtlas)
	public var textureTree(default, null):TextureTree;
	public var arrayFamily(default, null):TextureArrayFamily;
	public var arrayLayer(default, null):Int;
	public var byteSize(default, null):Int;
	public var isRetired(default, null):Bool = false;
	public var isPinned(get, never):Bool;
	public var lastTouchTick(get, never):Int;
	public var pageSet(default, null):AtlasPageSet;
	public var revision:Int;
	private var _pixelUpdates = new gx.textures._internal.PixelUpdateJournal();
	public function markGlyphPixelsChanged(rect:Rectangle):Void {
		if (_pixelUpdates.revision != revision) _pixelUpdates.reset(revision);
		revision++; _pixelUpdates.record(revision,rect);
	}
	public function dirtyPixelsSince(previousRevision:Int):Rectangle { return _pixelUpdates.revision == revision ? _pixelUpdates.since(previousRevision) : null; }

	private var _lastTouchTick:Int = 0;
	private var _pinCount:Int = 0;
	private var _backingReferences:Int = 0;
	private var _layerAllocator:TextureArrayLayerAllocator;
	private var _ownsBitmapData:Bool;

	public function new(bmd:BitmapData, pageSet:AtlasPageSet, arrayFamily:TextureArrayFamily, arrayLayer:Int,
			?layerAllocator:TextureArrayLayerAllocator, ownsBitmapData:Bool = false) {
		super(bmd, []);
		this.pageSet = pageSet;
		this.arrayFamily = arrayFamily;
		this.arrayLayer = arrayLayer;
		this.byteSize = bmd != null ? bmd.width * bmd.height * 4 : 0;
		this.revision = 0;
		_layerAllocator = layerAllocator;
		_ownsBitmapData = ownsBitmapData;
	}

	/** Renderer cache entries retain backing independently of CPU eviction/prewarm pins. */
	public function retainBacking():Void {
		if (isRetired) throw new gx.errors.StateError("Cannot retain a retired glyph page.");
		_backingReferences++;
	}
	public function releaseBacking():Void {
		if (_backingReferences <= 0) throw new gx.errors.StateError("Unbalanced glyph backing release.");
		_backingReferences--;
		_releaseRetiredLayer();
	}
	private function _releaseRetiredLayer():Void {
		if (isRetired && _backingReferences == 0 && _layerAllocator != null) {
			var allocator = _layerAllocator;
			_layerAllocator = null;
			allocator.release(arrayLayer);
		}
	}

	public inline function touch():Void {
		if (!isRetired) {
			GlyphCacheManager.touchResidentAtlas(this);
		}
	}

	public inline function pin():Void {
		if (!isRetired) {
			_pinCount++;
		}
	}

	public inline function unpin():Void {
		if (_pinCount > 0) {
			_pinCount--;
		}
	}

	public inline function isEvictable():Bool {
		return !isRetired && _pinCount == 0 && pageSet != null && !pageSet.isCurrentAtlas(this);
	}

	public override function dispose():Void {
		if (isRetired) {
			return;
		}

		isRetired = true;
		gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer.releaseCachedAtlas(this);
		_pinCount = 0;
		pageSet = null;
		if (_ownsBitmapData && bitmapData != null) bitmapData.dispose();
		super.dispose();
		_releaseRetiredLayer();
	}

	@:allow(gx.text.FontAtlas)
	private inline function __setLastTouchTick(value:Int):Void {
		_lastTouchTick = value;
	}

	private inline function get_lastTouchTick():Int {
		return _lastTouchTick;
	}

	private inline function get_isPinned():Bool {
		return _pinCount > 0;
	}
}

final class GlyphRenderInfo {
	public var tileIndex:Int;
	public var tileset:TextTileset;
	public var offsetX:Float;
	public var offsetY:Float;
	public var renderScale:Float;
	public var inkOffsetX:Float;
	public var inkOffsetY:Float;
	public var inkWidth:Float;
	public var inkHeight:Float;

	public inline function new(tileIndex:Int, tileset:TextTileset, offsetX:Float, offsetY:Float, renderScale:Float, inkOffsetX:Float = 0.0, inkOffsetY:Float = 0.0,
			inkWidth:Float = -1.0, inkHeight:Float = -1.0) {
		this.tileIndex = tileIndex;
		this.tileset = tileset;
		this.offsetX = offsetX;
		this.offsetY = offsetY;
		this.renderScale = renderScale;
		this.inkOffsetX = inkOffsetX;
		this.inkOffsetY = inkOffsetY;
		this.inkWidth = inkWidth;
		this.inkHeight = inkHeight;
	}
}
