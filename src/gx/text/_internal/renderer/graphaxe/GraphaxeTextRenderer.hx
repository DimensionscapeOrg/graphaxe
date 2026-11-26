package gx.text._internal.renderer.graphaxe;

import haxe.ds.IntMap;
import haxe.ds.ObjectMap;
import haxe.ds.StringMap;
import gx.display.BitmapData;
import gx.text._internal.GraphaxeTextMeshRenderer;
import gx.text._internal.TextTileset;
import gx.math.Rectangle;
import gx.text.AntiAliasType;
import lime.text.Glyph;
import gx.display.Image;
import gx.display.Sprite;
import gx.rendering.SDFMaterial;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.textures.TextureTree;
import gx.textures.TextureTreeLease;
import gx.textures.TextureTreeEntry;
import gx.events.TextureTreeEvent;
import gx.textures.TextureSmoothing;
import gx.text.EmbeddedFontRenderMode;
import gx.text.Font;
import gx.text.FontAtlas;
import gx.text.FontAtlas.GlyphRenderInfo;
import gx.text.GlyphCacheManager;
import gx.text.TextGlyphRasterizer;
import gx.text.engine.TextInlineAttachment;
import gx.text.engine.TextShaper;
import gx.text.engine.TextShapingSettings;
import gx.text.extensions.TextDecorationRect;
import gx.text.extensions.TextDecorationGlyphCommand;
import gx.text.extensions.TextDecorationLayer;
import gx.text.extensions.TextDecorationOutlineCommand;
import gx.text.extensions.builtin.TextStrokeFormatExtension;
import gx.text._internal.EmbeddedMsdfFontData;
import gx.text.layout.LineBox;
import gx.text.layout.LayoutRun;
import gx.text.layout.TextLayout;

private final class TextLineGeometry {
	public var line:LineBox;
	public var x:Float;
	public var y:Float;
	public var baselineY:Float;
	public var quadCount:Int;
	public var imageCount:Int;
	public var underlineCount:Int;
	public var versions:Array<Int>;
	public var visible:Bool;
	public function new(line:LineBox, quads:Int, images:Int, underlines:Int, visible:Bool = true) {
		this.line = line; x = line.x; y = line.y; baselineY = line.baselineY;
		this.visible = visible;
		quadCount = quads; imageCount = images; underlineCount = underlines;
		versions = [for (run in line.runs) run.source != null ? run.source.version : -1];
	}
	public function matches(value:LineBox):Bool {
		return x == value.x && y == value.y && baselineY == value.baselineY && matchesContent(value);
	}
	public function matchesContent(value:LineBox):Bool {
		if (line != value || versions.length != value.runs.length) return false;
		for (i in 0...versions.length) if (versions[i] != (value.runs[i].source != null ? value.runs[i].source.version : -1)) return false;
		return true;
	}
}

private final class GraphaxePasswordGlyphCacheEntry {
	public var glyph:Null<Glyph>;
	public var advance:Float;
	public var compiledAdvance:Float;
	public var xOffset:Float;
	public var yOffset:Float;

	public function new(glyph:Null<Glyph>, advance:Float, compiledAdvance:Float, xOffset:Float, yOffset:Float) {
		this.glyph = glyph;
		this.advance = advance;
		this.compiledAdvance = compiledAdvance;
		this.xOffset = xOffset;
		this.yOffset = yOffset;
	}
}

private final class GraphaxeTilesetTextureCacheEntry {
	public var treeLease:TextureTreeLease;
	public var treeEntry:TextureTreeEntry;
	private var owningTree:TextureTree;
	public var treeEntryRevision:Int = 0;
	public var onTreeChange:TextureTreeEvent->Void;
	public var references:Int = 0;
	public var atlas:Null<FontAtlas.AtlasObject>;
	private var atlasPinned:Bool = false;
	public var bitmapData:BitmapData;
	public var revision:Int;
	public var baseTexture:Texture;
	public var subTextures:IntMap<Texture>;
	public var idleByteSize(default, null):Int;

	public function new(bitmapData:BitmapData, revision:Int, baseTexture:Texture, ?atlas:FontAtlas.AtlasObject, ?treeLease:TextureTreeLease) {
		this.bitmapData = bitmapData;
		this.revision = revision;
		this.baseTexture = baseTexture;
		this.subTextures = new IntMap();
		this.atlas = atlas;
		this.treeLease = treeLease;
		this.treeEntry = treeLease != null ? treeLease.entry : null;
		this.owningTree = treeEntry != null ? treeEntry.tree : null;
		this.treeEntryRevision = treeEntry != null ? treeEntry.revision : 0;
		this.idleByteSize = bitmapData.width * bitmapData.height * 4;
		if (atlas != null) atlas.retainBacking();
		pinAtlas();
	}
	private function pinAtlas():Void { if (atlas != null && !atlasPinned) { atlas.pin(); atlasPinned = true; } }
	private function unpinAtlas():Void { if (atlas != null && atlasPinned) { atlas.unpin(); atlasPinned = false; } }
	public function makeIdle():Void {
		if (treeLease != null) { treeLease.release(); treeLease = null; }
		unpinAtlas();
	}
	public function reacquire():Void {
		if (treeEntry != null) {
			// Idle entries are deliberately movable/evictable. Rebase handles after compaction.
			if (treeEntryRevision != treeEntry.revision) {
				for (subTexture in subTextures) subTexture.dispose(); subTextures = new IntMap();
				baseTexture = treeEntry.texture; treeEntryRevision = treeEntry.revision;
			}
			treeLease = treeEntry.tree.retain(treeEntry.id);
		}
		pinAtlas();
	}

	public function dispose():Void {
		var tree = owningTree;
		if (tree != null && onTreeChange != null) tree.removeEventListener(TextureTreeEvent.CHANGE,onTreeChange);
		onTreeChange = null;
		for (subTexture in subTextures) {
			if (subTexture != null) {
				subTexture.dispose();
			}
		}

		subTextures = new IntMap();
		if (baseTexture != null) {
			if (treeEntry == null) baseTexture.dispose();
			baseTexture = null;
		}
		if (treeLease != null) {
			treeLease.release();
			treeLease = null;
		}
		if (treeEntry != null && treeEntry.available && tree != null) tree.evict(treeEntry.id);
		treeEntry = null;
		owningTree = null;
		bitmapData = null;
		unpinAtlas();
		if (atlas != null) atlas.releaseBacking();
		atlas = null;
	}
}

@:access(gx.text.Font)
@:access(gx.text.RichTextFormat)
final class GraphaxeTextRenderer {
	// Glyph atlases are shared across fields. Their GPU payload must be shared too:
	// assigning a new per-field copy to an existing array layer evicts its peers.
	// Live fields hold backing/placement leases. Idle pages are bounded and reclaimable,
	// including the default independent path (no TextureTree or GXE required).
	private static var _sharedTilesetTextures:ObjectMap<TextTileset, GraphaxeTilesetTextureCacheEntry> = new ObjectMap();
	private static var _idlePages:Array<{tileset:TextTileset,entry:GraphaxeTilesetTextureCacheEntry}> = [];
	private static var _idleBytes:Int = 0;
	private static var _maxIdleBytes:Int = 8 * 1024 * 1024;
	private static var _independentPagePacks:Int = 0;
	private static var _independentPageReuses:Int = 0;
	private static var _treePagePacks:Int = 0;
	private static var _treePageReuses:Int = 0;
	private static var _treePageUpdates:Int = 0;
	private static var _treeUpdatedPixels:Float = 0;
	public static var maxIdleGlyphBytes(get,set):Int;
	private static function get_maxIdleGlyphBytes():Int return _maxIdleBytes;
	private static function set_maxIdleGlyphBytes(value:Int):Int { _maxIdleBytes = Std.int(Math.max(0,value)); trimIdlePages(); return _maxIdleBytes; }
	public static function sharedGlyphTextureStats():Dynamic return {idleBytes:_idleBytes,idlePages:_idlePages.length,
		idleBudget:_maxIdleBytes,packs:_treePagePacks,reuses:_treePageReuses,updates:_treePageUpdates,updatedPixels:_treeUpdatedPixels,
		independentPacks:_independentPagePacks,independentReuses:_independentPageReuses};
	public static function clearIdleSharedGlyphTextures():Void {
		for (idle in _idlePages.copy()) retireIdlePage(idle.tileset,idle.entry);
	}
	public static function releaseCachedAtlas(atlas:FontAtlas.AtlasObject):Void {
		var entry = _sharedTilesetTextures.get(atlas);
		if (entry != null && entry.references == 0) retireIdlePage(atlas,entry);
	}
	private static function removeIdlePage(entry:GraphaxeTilesetTextureCacheEntry):Void {
		for (idle in _idlePages) if (idle.entry == entry) {
			_idlePages.remove(idle); _idleBytes -= entry.idleByteSize; return;
		}
	}
	private static function retireIdlePage(tileset:TextTileset,entry:GraphaxeTilesetTextureCacheEntry):Void {
		removeIdlePage(entry); _sharedTilesetTextures.remove(tileset); entry.dispose();
	}
	private static function trimIdlePages():Void {
		while (_idleBytes > _maxIdleBytes && _idlePages.length > 0) {
			var oldest = _idlePages[0]; retireIdlePage(oldest.tileset,oldest.entry);
		}
	}
	private static var _nextTreeGlyphPageId:Int = 0;
	private static inline var HORIZONTAL_CULL_PADDING:Float = 16.0;
	private static inline var VERTICAL_GUTTER:Float = 2.0;
	private static inline var BULLET_LEFT_INSET:Float = 36.0;
	private static inline var BULLET_CHAR:String = "\u2022";
	/** Two scales nearer than this are one. */
	private static inline var SCALE_EPSILON:Float = 1.0 / 4096.0;
	/** How many times in a row the text is drawn at a scale before its glyphs are rasterized at it. */
	private static inline var SETTLING_DRAWS:Int = 3;
	/** The least of its size that a glyph is rasterized at. */
	private static inline var MIN_RASTER_SCALE:Float = 0.05;
	/** The largest a glyph is rasterized because it's drawn larger than its size, in pixels. */
	private static inline var MAX_RASTER_SIZE:Float = 256.0;
	/** The scale that text was last drawn at: likely that of new text, which is laid out before it's anywhere. */
	private static var _usualScale:Float = 1.0;

	public var view(default, null):Sprite;
	public var contentOffsetX:Float = 0.0;
	public var pixelSnapping(get, set):Bool;
	public var viewportWidth(default, null):Float;
	public var viewportHeight(default, null):Float;

	private var _backgroundLayer:Sprite;
	private var _borderLayer:Sprite;
	private var _selectionLayer:Sprite;
	private var _underlineLayer:Sprite;
	private var _underTextExtensionLayer:Sprite;
	private var _textMeshLayer:GraphaxeTextMeshRenderer;
	private var _textLayer:Sprite;
	private var _overTextExtensionLayer:Sprite;
	private var _backgroundQuad:Null<Image>;
	private var _borderQuads:Array<Image>;
	private var _selectionQuads:Array<Image>;
	private var _underlineQuads:Array<Image>;
	private var _underTextExtensionQuads:Array<Image>;
	private var _overTextExtensionQuads:Array<Image>;
	// Glyph decorations (outlines and glyph copies) under and over the text: quads in meshes of their own, made on
	// first use, so a stroke adds one batch rather than a display object per copy
	private var _underTextDecorationMesh:Null<GraphaxeTextMeshRenderer>;
	private var _overTextDecorationMesh:Null<GraphaxeTextMeshRenderer>;
	// Glyph copies of MSDF glyphs, and MSDF outlines by threshold (in 1/4096): the field's MSDF material, so they
	// decode the atlas as the text does
	private var _msdfCopyMaterial:Null<SDFMaterial>;
	private var _msdfOutlineMaterials:Null<IntMap<SDFMaterial>>;
	private var _textImages:Array<Image>;
	private var _placeholderTexture:Texture;
	private var _textColor:Int;
	private var _hasAttachments:Bool = false;
	/** Mixed inline images have fixed filtering and cannot be patched as one glyph sampler. */
	public var textureSmoothingRequiresRedraw(get, never):Bool;
	private inline function get_textureSmoothingRequiresRedraw():Bool { return _hasAttachments; }
	private var _displayAsPassword:Bool;
	private var _embeddedFontRenderMode:EmbeddedFontRenderMode;
	private var _embeddedMsdfMaterial:SDFMaterial;
	private var _embeddedMsdfRenderingActive:Bool = false;
	private var _pixelSnapping:Bool = false;
	// Where the text lands on the screen (setDevicePlacement). Its glyphs are rasterized at the size they're drawn
	// there, _rasterScale times what they're laid out at...
	private var _rasterScale:Float = _usualScale;
	// ...or were until just now: it has been drawn at another scale so many times, and may be growing or shrinking
	private var _passingScale:Float = 0.0;
	private var _passingDraws:Int = 0;
	private var _drawnBefore:Bool = false;
	// Whether each pixel of theirs is one of the screen's, which they're placed by: how much a unit of the layout is
	// there, less than 0 where it's drawn mirrored, and the part of a pixel that the view's origin is past a whole one
	private var _deviceAligned:Bool = true;
	private var _deviceScaleX:Float = _usualScale;
	private var _deviceScaleY:Float = _usualScale;
	private var _deviceOriginX:Float = 0.0;
	private var _deviceOriginY:Float = 0.0;
	private var _gridFitType:gx.text.GridFitType = gx.text.GridFitType.PIXEL;
	private var _textureSmoothing:TextureSmoothing;
	private var _passwordChar:String;
	private var _passwordGlyphCache:StringMap<GraphaxePasswordGlyphCacheEntry>;
	private var _tilesetTextures:ObjectMap<TextTileset, GraphaxeTilesetTextureCacheEntry>;
	private var _lineGeometry:Array<TextLineGeometry> = [];
	private var _drawnLayout:TextLayout;
	private var _geometryRevision:Int = 0;
	private var _drawnGeometryRevision:Int = -1;
	private var _drawnWidth:Float;
	private var _drawnHeight:Float;
	private var _drawnOffsetX:Float;
	private var _drawnSnapX:Float;
	private var _drawnSnapY:Float;
	private var _lastReusedLineCount:Int = 0;
	private var _lastEmittedQuadCount:Int = 0;
	private var _lastReusedSuffixLineCount:Int = 0;
	private var _suffixScratch:GraphaxeTextMeshRenderer;

	public function new(width:Float, height:Float) {
		view = new Sprite();
		viewportWidth = width;
		viewportHeight = height;
		_backgroundLayer = new Sprite();
		_borderLayer = new Sprite();
		_selectionLayer = new Sprite();
		_underlineLayer = new Sprite();
		_underTextExtensionLayer = new Sprite();
		_textMeshLayer = new GraphaxeTextMeshRenderer();
		_textMeshLayer.interactive = false;
		_textLayer = new Sprite();
		_overTextExtensionLayer = new Sprite();
		view.addChild(_backgroundLayer);
		view.addChild(_borderLayer);
		view.addChild(_selectionLayer);
		view.addChild(_underlineLayer);
		view.addChild(_underTextExtensionLayer);
		view.addChild(_textMeshLayer);
		view.addChild(_textLayer);
		view.addChild(_overTextExtensionLayer);

		_backgroundQuad = null;
		_borderQuads = [];
		_selectionQuads = [];
		_underlineQuads = [];
		_underTextExtensionQuads = [];
		_overTextExtensionQuads = [];
		_textImages = [];
		_placeholderTexture = Texture.sharedWhitePixel();
		_textColor = 0x000000;
		_displayAsPassword = false;
		_embeddedFontRenderMode = EmbeddedFontRenderMode.AUTO;
		_embeddedMsdfMaterial = new SDFMaterial();
		_embeddedMsdfMaterial.multiChannel = true;
		_textureSmoothing = TextureSmoothing.NONE;
		_passwordChar = "*";
		_passwordGlyphCache = new StringMap();
		_tilesetTextures = new ObjectMap();
	}

	public function setViewportSize(width:Float, height:Float):Void {
		viewportWidth = width;
		viewportHeight = height;
		updateBackground(_backgroundQuad != null ? _backgroundQuad.color : 0xFFFFFF);
		if (_borderQuads.length > 0) {
			updateBorder(_borderQuads[0].color);
		}
	}

	public function clearBorderTiles():Void {
		for (quad in _borderQuads) {
			if (quad.parent != null) {
				quad.removeFromParent(false);
			}
		}

		_borderQuads = [];
	}

	public function clearSelectionTiles():Void {
		_trimImages(_selectionQuads, _selectionLayer, 0);
	}

	public function clearUnderlineTiles():Void {
		_invalidateLineGeometry();
		_trimImages(_underlineQuads, _underlineLayer, 0);
	}

	public function clearExtensionTiles():Void {
		_trimImages(_underTextExtensionQuads, _underTextExtensionLayer, 0);
		_trimImages(_overTextExtensionQuads, _overTextExtensionLayer, 0);
		_clearDecorationMeshes();
		_purgeUnusedTilesetTextureEntries();
	}

	public function clearTextTiles():Void {
		_hasAttachments = false;
		_invalidateLineGeometry();
		if (_textMeshLayer != null) {
			_textMeshLayer.clear();
		}
		_trimImages(_textImages, _textLayer, 0);
		_purgeUnusedTilesetTextureEntries();
	}

	public inline function setTextColor(color:Int):Void {
		if (_textColor != color) _geometryRevision++;
		_textColor = color;
	}

	/** Recolors an already-drawn, single-color field without shaping or rebuilding glyph geometry. */
	public function recolorText(color:Int):Void {
		_geometryRevision++;
		_textColor = color;
		if (_textMeshLayer != null) _textMeshLayer.setTextColor(color);
		for (image in _textImages) image.color = color;
		for (quad in _underlineQuads) quad.color = color;
		for (i in 0..._paintColors.length) _paintColors[i] = color;
	}

	/**
		Where this renderer's view lands on the screen, or on what else it's being drawn into: `world` takes the view to its
		pixels, and is null where it's drawn in 3D. Glyphs are rasterized at the size they come out there. While the view
		isn't turned or stretched out of shape, they're placed on whole pixels and sampled 1:1, so each looks exactly as it
		was rasterized; otherwise they're sampled smoothly. Returns whether the caller is to draw the layout again.
	**/
	public function setDevicePlacement(world:Null<gx.math.Matrix>):Bool {
		var aligned:Bool = false, rasterized:Bool = false, isFirst:Bool = !_drawnBefore;
		var scaleX:Float = 0.0, scaleY:Float = 0.0;
		if (world != null) {
			scaleX = world.a;
			scaleY = world.d;
			var across:Float = Math.abs(scaleX), down:Float = Math.abs(scaleY);
			aligned = Math.abs(world.b) < 0.000001 && Math.abs(world.c) < 0.000001 && Math.abs(across - down) < SCALE_EPSILON;
			var scale:Float = aligned ? across : Math.max(Math.sqrt(world.a * world.a + world.b * world.b), Math.sqrt(world.c * world.c + world.d * world.d));
			rasterized = _settleRasterScale(scale);
			if (!_isSameScale(scale, _rasterScale)) {
				aligned = false;
			}
		}

		// What is first drawn is where it was taken to be, unless it's between pixels
		if (isFirst && aligned && !rasterized && _isSameScale(scaleX, _deviceScaleX) && _isSameScale(scaleY, _deviceScaleY)
			&& _devicePixelFraction(world.tx) == 0.0 && _devicePixelFraction(world.ty) == 0.0) {
			isFirst = false;
			_drawnBefore = true;
		}

		if (!rasterized && !isFirst && aligned == _deviceAligned && (!aligned || (_isSameScale(scaleX, _deviceScaleX) && _isSameScale(scaleY, _deviceScaleY)))) {
			if (aligned) {
				_followOrigin(world);
			}
			return false;
		}

		_drawnBefore = true;
		_deviceAligned = aligned;
		if (!aligned && !rasterized && !_hasAttachments) {
			// the glyphs there are, turned or stretched
			_resampleGlyphs();
			return false;
		}

		if (aligned) {
			_deviceScaleX = scaleX;
			_deviceScaleY = scaleY;
			_deviceOriginX = _devicePixelFraction(world.tx);
			_deviceOriginY = _devicePixelFraction(world.ty);
			view.x = 0.0;
			view.y = 0.0;
		}
		_geometryRevision++;
		_invalidateLineGeometry();
		return true;
	}

	/**
		Takes the scale that glyphs are to be rasterized at from the one the text is being drawn at, and returns whether
		it's another than it was. Text that's growing or shrinking is at each scale for a moment: the glyphs it has are
		stretched until it stops, or is twice the size they're for.
	**/
	private function _settleRasterScale(scale:Float):Bool {
		var isFirst:Bool = !_drawnBefore;
		if (scale < MIN_RASTER_SCALE) scale = MIN_RASTER_SCALE;
		if (_isSameScale(scale, _rasterScale)) {
			_passingDraws = 0;
			return false;
		}

		var change:Float = scale / _rasterScale;
		if (change < 2.0 && (!isFirst || change < 0.5)) {
			_passingDraws = _isSameScale(scale, _passingScale) ? _passingDraws + 1 : 1;
			_passingScale = scale;
			if (_passingDraws < SETTLING_DRAWS) {
				// it's to be drawn again, even if nothing else moves, to see whether it has stopped
				@:privateAccess view.invalidateRenderState();
				return false;
			}
		}

		_rasterScale = _usualScale = scale;
		_passingDraws = 0;
		return true;
	}

	private static inline function _isSameScale(left:Float, right:Float):Bool {
		return Math.abs(left - right) < SCALE_EPSILON * Math.abs(right);
	}

	/** Moves the view by less than a pixel, so that glyphs placed on whole pixels are on them wherever its origin is now. */
	private function _followOrigin(world:gx.math.Matrix):Void {
		var x:Float = (_deviceOriginX - _devicePixelFraction(world.tx));
		var y:Float = (_deviceOriginY - _devicePixelFraction(world.ty));
		x = (x - Math.round(x)) / _deviceScaleX;
		y = (y - Math.round(y)) / _deviceScaleY;
		// rounding noise is not a move
		if (Math.abs((x - view.x) * _deviceScaleX) > 1.0 / 128.0) view.x = x;
		if (Math.abs((y - view.y) * _deviceScaleY) > 1.0 / 128.0) view.y = y;
	}

	/** Samples the glyphs there are as they're now to be sampled. */
	private function _resampleGlyphs():Void {
		var smoothing:TextureSmoothing = _resolveGlyphTextureSmoothing();
		if (_textMeshLayer != null) _textMeshLayer.contentSmoothing = smoothing;
		if (_underTextDecorationMesh != null) _underTextDecorationMesh.contentSmoothing = smoothing;
		if (_overTextDecorationMesh != null) _overTextDecorationMesh.contentSmoothing = smoothing;
		for (image in _textImages) image.textureSmoothing = smoothing;
	}

	/** How glyphs are fitted to the pixel grid while device-aligned. Returns whether the layout must be drawn again. */
	public function setGridFitType(value:gx.text.GridFitType):Bool {
		if (value == _gridFitType) {
			return false;
		}

		_gridFitType = value;
		_geometryRevision++;
		_invalidateLineGeometry();
		return true;
	}

	/** Whether glyphs are drawn on whole pixels of the screen and sampled 1:1: aligned with them, and grid-fitted. */
	private inline function _placesOnDevicePixels():Bool {
		return _deviceAligned && _gridFitType != gx.text.GridFitType.NONE;
	}

	/** The fractional part of a device-pixel position. */
	private static inline function _devicePixelFraction(value:Float):Float {
		return value - Math.ffloor(value);
	}

	public function setPasswordMask(enabled:Bool, passwordChar:String):Void {
		if (_displayAsPassword != enabled) _geometryRevision++;
		var resolvedPasswordChar:String = (passwordChar == null || passwordChar.length == 0) ? "*" : passwordChar.substr(0, 1);
		if (_passwordChar != resolvedPasswordChar) {
			_geometryRevision++;
			_passwordChar = resolvedPasswordChar;
			_passwordGlyphCache = new StringMap();
		}

		_displayAsPassword = enabled;
	}

	public function setEmbeddedFontRenderMode(value:EmbeddedFontRenderMode):Void {
		var resolved = value == null ? EmbeddedFontRenderMode.AUTO : value;
		if (_embeddedFontRenderMode != resolved) _geometryRevision++;
		_embeddedFontRenderMode = resolved;
	}

	public function setTextureSmoothing(value:TextureSmoothing):Void {
		var resolved = TextureSmoothing.resolve(value);
		if (_textureSmoothing == resolved) return;
		_geometryRevision++;
		_textureSmoothing = resolved;
		if (!_hasAttachments) _resampleGlyphs();
	}

	private inline function get_pixelSnapping():Bool {
		return _pixelSnapping;
	}

	private inline function set_pixelSnapping(value:Bool):Bool {
		if (_pixelSnapping != value) _geometryRevision++;
		_pixelSnapping = value;
		return value;
	}

	public inline function getActiveEmbeddedFontRenderMode():EmbeddedFontRenderMode {
		return _embeddedMsdfRenderingActive ? EmbeddedFontRenderMode.ATLAS_MSDF : EmbeddedFontRenderMode.RUNTIME_ALPHA;
	}

	public function show(runs:Array<LayoutRun>):Void {
		_invalidateLineGeometry();
		if (_textMeshLayer != null) {
			_textMeshLayer.clear();
		}
		var runStartX:Float = 0.0;
		var imageIndex:Int = 0;

		for (run in runs) {
			if (run.hasAttachment) {
				var attachmentBaselineY:Float = run.format.__lineAscent;
				imageIndex = _drawAttachmentTile(imageIndex, run, runStartX, attachmentBaselineY);
				runStartX += run.width;
				continue;
			}

			var size:Int = run.format.__resolvedSize;
			@:privateAccess var font:Font = run.format.__font;
			var baselineY:Float = run.format.__lineAscent;
			for (glyphIndex in 0...run.glyphLength) {
				if (_shouldSkipRenderableGlyph(run, glyphIndex)) {
					continue;
				}

				var glyph:Glyph = run.getGlyphAt(glyphIndex);
				var shapingSettings = run.source != null ? run.source.shapingSettings : null;
				var baselineX:Float = runStartX + run.getLayoutGlyphPenXAt(glyphIndex) + run.getGlyphXOffsetAt(glyphIndex);
				var resolvedBaselineX:Float = _resolveGlyphBaselineX(baselineX, shapingSettings);
				var glyphTileInfo:GlyphRenderInfo = _getGlyphTileInfoForPosition(font, glyph, size, baselineX, shapingSettings);
				imageIndex = _drawGlyphImage(imageIndex, glyphTileInfo, resolvedBaselineX + glyphTileInfo.offsetX,
					baselineY - run.getGlyphYOffsetAt(glyphIndex) - glyphTileInfo.offsetY, _getRunColor(run), shapingSettings);
			}

			runStartX += run.width;
		}

		_trimImages(_textImages, _textLayer, imageIndex);
		_trimImages(_underlineQuads, _underlineLayer, 0);
		_trimImages(_underTextExtensionQuads, _underTextExtensionLayer, 0);
		_trimImages(_overTextExtensionQuads, _overTextExtensionLayer, 0);
		_purgeUnusedTilesetTextureEntries();
	}

	public function precacheTextLayout(layout:TextLayout, startLineIndex:Int = 0):Void {
		if (layout == null) {
			return;
		}

		_applyEmbeddedFontMaterialForLayout(layout);
		GlyphCacheManager.beginCacheBatch();
		try {
			if (_displayAsPassword) {
				_precachePasswordTextLayout(layout);
			} else {
				_precacheVisibleTextLayoutGlyphs(layout, _resolveReusableLinePrefix(layout, startLineIndex));
			}
		} catch (error:Dynamic) {
			GlyphCacheManager.endCacheBatch();
			throw error;
		}
		GlyphCacheManager.endCacheBatch();
	}

	public function precacheExtensionGlyphCommands(glyphCommands:Array<TextDecorationGlyphCommand>,
			?outlineCommands:Array<TextDecorationOutlineCommand>):Void {
		if ((glyphCommands == null || glyphCommands.length == 0) && (outlineCommands == null || outlineCommands.length == 0)) {
			return;
		}

		GlyphCacheManager.beginCacheBatch();
		try {
			if (glyphCommands != null) {
				for (command in glyphCommands) {
					_precacheGlyphDecorationCommand(command);
				}
			}
			if (outlineCommands != null) {
				for (command in outlineCommands) {
					_precacheGlyphOutlineCommand(command);
				}
			}
		} catch (error:Dynamic) {
			GlyphCacheManager.endCacheBatch();
			throw error;
		}
		GlyphCacheManager.endCacheBatch();
	}

	private var _paintFormats:Array<gx.text.RichTextFormat> = [];
	private var _paintColors:Array<Int> = [];
	private var _paintQuadEnds:Array<Int> = [];
	private var _paintUnderlineEnds:Array<Int> = [];
	private var _paintCacheValid:Bool = false;
	public function repaintTextLayout(layout:TextLayout):Void {
		_geometryRevision++;
		if (!_paintCacheValid || _hasAttachments || _displayAsPassword) { drawTextLayout(layout); return; }
		var firstQuad = 0, firstUnderline = 0;
		for (i in 0..._paintFormats.length) {
			var color = _paintFormats[i].__resolvedColor;
			if (_paintColors[i] != color) {
				_textMeshLayer.setContentQuadColors(firstQuad,_paintQuadEnds[i]-firstQuad,color);
				for (j in firstUnderline..._paintUnderlineEnds[i]) _underlineQuads[j].color = color;
				_paintColors[i] = color;
			}
			firstQuad = _paintQuadEnds[i]; firstUnderline = _paintUnderlineEnds[i];
		}
		_drawnGeometryRevision = _geometryRevision;
		_lastEmittedQuadCount = 0;
	}
	private function _recordPaint(format:gx.text.RichTextFormat, underlineEnd:Int):Void {
		_paintFormats.push(format); _paintColors.push(format.__resolvedColor);
		_paintQuadEnds.push(_textMeshLayer.contentQuadCount); _paintUnderlineEnds.push(underlineEnd);
	}

	public function drawTextLayout(layout:TextLayout, startLineIndex:Int = 0):Void {
		_paintCacheValid = false;
		_paintFormats.resize(0); _paintColors.resize(0); _paintQuadEnds.resize(0); _paintUnderlineEnds.resize(0);
		_applyEmbeddedFontMaterialForLayout(layout);
		if (_displayAsPassword) {
			_invalidateLineGeometry();
			_drawPasswordTextLayout(layout);
			return;
		}

		var lines:Array<LineBox> = layout.lineBoxes;
		if (lines.length == 0) {
			_invalidateLineGeometry();
			if (_textMeshLayer != null) {
				_textMeshLayer.clear();
			}
			_trimImages(_textImages, _textLayer, 0);
			_trimImages(_underlineQuads, _underlineLayer, 0);
			_trimImages(_underTextExtensionQuads, _underTextExtensionLayer, 0);
			_trimImages(_overTextExtensionQuads, _overTextExtensionLayer, 0);
			return;
		}

		var firstLine = _resolveReusableLinePrefix(layout, startLineIndex);
		var suffix = _captureReusableSuffix(layout, firstLine);
		var suffixCount = suffix != null ? suffix.length : 0;
		if (firstLine == 0) _hasAttachments = false;
		var retained = firstLine > 0 ? _lineGeometry[firstLine - 1] : null;
		var retainedQuads = retained != null ? retained.quadCount : 0;
		if (_textMeshLayer != null) {
			if (firstLine == 0) _textMeshLayer.clear();
			else _textMeshLayer.retainContentQuads(retainedQuads);
			if (!_hasAttachments) _textMeshLayer.contentSmoothing = _resolveGlyphTextureSmoothing();
		}
		_lineGeometry.resize(firstLine);
		_lastReusedLineCount = firstLine;
		_lastReusedSuffixLineCount = suffixCount;
		var suffixStart = lines.length - suffixCount;
		var suffixQuadOffset = 0;
		var suffixQuads = _suffixScratch != null ? _suffixScratch.contentQuadCount : 0;
		var underlineIndex:Int = retained != null ? retained.underlineCount : 0;
		var textIndex:Int = retained != null ? retained.imageCount : 0;
		// Single-line counters cannot retain a line prefix; avoid allocating checkpoints for them.
		var cacheLines = lines.length > 1;
		var recordPaint = firstLine == 0 && suffixCount == 0;
		for (lineIndex in firstLine...lines.length) {
			var line = lines[lineIndex];
			var reuse = suffixCount > 0 && lineIndex >= suffixStart;
			if (reuse && lineIndex == suffixStart) {
				// Saved counts are cumulative; the scratch starts at the old tail's first quad.
				suffixQuadOffset = _textMeshLayer.contentQuadCount - (suffix[suffixCount - 1].quadCount - suffixQuads);
				_suffixScratch.copyContentTailTo(_textMeshLayer, 0);
			}
			if (!_isLineVisible(line)) {
				if (cacheLines) _lineGeometry.push(new TextLineGeometry(line, reuse ? suffix[lineIndex - suffixStart].quadCount + suffixQuadOffset : _textMeshLayer.contentQuadCount, textIndex, underlineIndex, false));
				continue;
			}

			var runs:Array<LayoutRun> = line.runs;
			if (runs.length > 0 && !reuse) {
				textIndex = _drawBulletTile(textIndex, line, runs[0]);
				if (recordPaint) _recordPaint(runs[0].format,underlineIndex);
			}

			var runStartX:Float = line.x + contentOffsetX;
			for (run in runs) {
				var runEndX:Float = runStartX + run.width;
				var size:Int = run.format.__resolvedSize;
				var horizontalCullPadding:Float = _getHorizontalCullPadding(size);
				var horizontalCullLeft:Float = -horizontalCullPadding;
				var horizontalCullRight:Float = viewportWidth + horizontalCullPadding;
				if (!_isHorizontallyVisible(runStartX, runEndX, horizontalCullLeft, horizontalCullRight)) {
					runStartX = runEndX;
					if (runStartX >= horizontalCullRight) {
						break;
					}
					continue;
				}

				if (run.hasAttachment) {
					underlineIndex = _drawUnderlineSegment(underlineIndex, line, run, runStartX, runEndX);
					textIndex = _drawAttachmentTile(textIndex, run, runStartX, line.baselineY);
					runStartX += run.width;
					continue;
				}

				@:privateAccess var font:Font = run.format.__font;
				var firstVisibleGlyphIndex:Int = 0;
				var lastVisibleGlyphIndexExclusive:Int = run.glyphLength;
				if (runStartX < horizontalCullLeft || runEndX > horizontalCullRight) {
					firstVisibleGlyphIndex = _findFirstVisibleGlyphIndex(run, runStartX, runEndX, horizontalCullLeft);
					lastVisibleGlyphIndexExclusive = _findLastVisibleGlyphIndexExclusive(run, runStartX, horizontalCullRight);
					if (lastVisibleGlyphIndexExclusive <= firstVisibleGlyphIndex) {
						runStartX = runEndX;
						if (runStartX >= horizontalCullRight) {
							break;
						}
						continue;
					}
				}

				var underlineStartX:Float = firstVisibleGlyphIndex > 0 ? runStartX + run.getLayoutGlyphPenXAt(firstVisibleGlyphIndex) : runStartX;
				var underlineEndX:Float = lastVisibleGlyphIndexExclusive < run.glyphLength
					? runStartX + run.getLayoutGlyphPenXAt(lastVisibleGlyphIndexExclusive)
					: runEndX;
				underlineIndex = _drawUnderlineSegment(underlineIndex, line, run, underlineStartX, underlineEndX);
				if (reuse) { runStartX += run.width; continue; }

				for (glyphIndex in firstVisibleGlyphIndex...lastVisibleGlyphIndexExclusive) {
					if (_shouldSkipRenderableGlyph(run, glyphIndex)) {
						continue;
					}

					var glyph:Glyph = run.getGlyphAt(glyphIndex);
					var shapingSettings = run.source != null ? run.source.shapingSettings : null;
					var baselineX:Float = runStartX + run.getLayoutGlyphPenXAt(glyphIndex) + run.getGlyphXOffsetAt(glyphIndex);
					var resolvedBaselineX:Float = _resolveGlyphBaselineX(baselineX, shapingSettings);
					var glyphTileInfo:GlyphRenderInfo = _getGlyphTileInfoForPosition(font, glyph, size, baselineX, shapingSettings);
					textIndex = _drawGlyphImage(textIndex, glyphTileInfo, resolvedBaselineX + glyphTileInfo.offsetX,
						line.baselineY - run.getGlyphYOffsetAt(glyphIndex) - glyphTileInfo.offsetY, _getRunColor(run), shapingSettings);
				}
				if (recordPaint) _recordPaint(run.format,underlineIndex);

				runStartX += run.width;
			}
			if (cacheLines) _lineGeometry.push(new TextLineGeometry(line, reuse ? suffix[lineIndex - suffixStart].quadCount + suffixQuadOffset : _textMeshLayer.contentQuadCount, textIndex, underlineIndex));
		}
		_lastReusedLineCount += suffixCount;
		_lastEmittedQuadCount = _textMeshLayer.contentQuadCount - retainedQuads - suffixQuads;
		_paintCacheValid = recordPaint && !_hasAttachments;
		if (_suffixScratch != null) _suffixScratch.clear();
		_drawnLayout = cacheLines ? layout : null; _drawnGeometryRevision = _geometryRevision;
		_drawnWidth = viewportWidth; _drawnHeight = viewportHeight; _drawnOffsetX = contentOffsetX;
		_drawnSnapX = _getCoordinateSnapScaleX(); _drawnSnapY = _getCoordinateSnapScaleY();

		_trimImages(_underlineQuads, _underlineLayer, underlineIndex);
		_trimImages(_textImages, _textLayer, textIndex);
		_trimImages(_underTextExtensionQuads, _underTextExtensionLayer, 0);
		_trimImages(_overTextExtensionQuads, _overTextExtensionLayer, 0);
		_purgeUnusedTilesetTextureEntries();
	}

	private function _invalidateLineGeometry():Void {
		_paintCacheValid = false;
		_paintFormats.resize(0); _paintColors.resize(0); _paintQuadEnds.resize(0); _paintUnderlineEnds.resize(0);
		_lineGeometry.resize(0); _drawnLayout = null;
		_lastReusedLineCount = 0; _lastEmittedQuadCount = 0;
		_lastReusedSuffixLineCount = 0;
	}

	private function _captureReusableSuffix(layout:TextLayout, prefix:Int):Array<TextLineGeometry> {
		if (_suffixScratch != null) _suffixScratch.clear();
		if (!_canReuseLineGeometry(layout) || _hasAttachments) return null;
		for (line in layout.lineBoxes) for (run in line.runs) if (run.hasAttachment) return null;
		var oldIndex = _lineGeometry.length - 1, newIndex = layout.lineBoxes.length - 1, count = 0;
		var delta:Float = 0.0;
		while (oldIndex >= prefix && newIndex >= prefix) {
			var saved = _lineGeometry[oldIndex], line = layout.lineBoxes[newIndex];
			var dy = line.y - saved.y;
			// Vertical moves preserve horizontal raster phases. Where glyphs are on whole pixels, only moving
			// by whole ones keeps them there.
			if (!saved.matchesContent(line) || line.x != saved.x || line.baselineY - saved.baselineY != dy
				|| (_pixelSnapping && dy * _drawnSnapY != Math.round(dy * _drawnSnapY))
				|| (_placesOnDevicePixels() && Math.abs(dy * _deviceScaleY - Math.round(dy * _deviceScaleY)) > 0.001)
				|| saved.visible != _isLineVisible(line) || (count > 0 && dy != delta)) break;
			delta = dy; count++; oldIndex--; newIndex--;
		}
		if (count == 0) return null;
		var firstQuad = oldIndex >= 0 ? _lineGeometry[oldIndex].quadCount : 0;
		if (_suffixScratch == null) _suffixScratch = new GraphaxeTextMeshRenderer();
		if (!_textMeshLayer.copyContentTailTo(_suffixScratch, firstQuad, delta)) return null;
		return _lineGeometry.slice(oldIndex + 1);
	}

	private function _canReuseLineGeometry(layout:TextLayout):Bool {
		if (layout != _drawnLayout || _drawnGeometryRevision != _geometryRevision || _displayAsPassword
			|| _drawnWidth != viewportWidth || _drawnHeight != viewportHeight || _drawnOffsetX != contentOffsetX) return false;
		if (_drawnSnapX != _getCoordinateSnapScaleX() || _drawnSnapY != _getCoordinateSnapScaleY()) return false;
		return true;
	}

	private function _resolveReusableLinePrefix(layout:TextLayout, requested:Int):Int {
		if (requested <= 0 || !_canReuseLineGeometry(layout)) return 0;
		var count = Std.int(Math.min(requested, Math.min(_lineGeometry.length, layout.lineBoxes.length)));
		for (index in 0...count) if (!_lineGeometry[index].matches(layout.lineBoxes[index])) return index;
		return count;
	}

	/** The mesh glyph decorations on `layer` draw into, made (in its place in the view) on first use. */
	private function _getDecorationMesh(layer:TextDecorationLayer):GraphaxeTextMeshRenderer {
		var under:Bool = layer == TextDecorationLayer.UNDER_TEXT;
		var mesh:GraphaxeTextMeshRenderer = under ? _underTextDecorationMesh : _overTextDecorationMesh;
		if (mesh != null) {
			return mesh;
		}

		mesh = new GraphaxeTextMeshRenderer();
		mesh.interactive = false;
		mesh.contentSmoothing = _resolveGlyphTextureSmoothing();
		// under the text: above the under-text rectangles, below the glyphs; over it: above everything
		if (under) {
			view.addChildAt(mesh, view.getChildIndex(_textMeshLayer));
			_underTextDecorationMesh = mesh;
		} else {
			view.addChildAt(mesh, view.getChildIndex(_overTextExtensionLayer) + 1);
			_overTextDecorationMesh = mesh;
		}
		return mesh;
	}

	private function _clearDecorationMeshes():Void {
		if (_underTextDecorationMesh != null) _underTextDecorationMesh.clear();
		if (_overTextDecorationMesh != null) _overTextDecorationMesh.clear();
	}

	/** Quads in the glyph-decoration meshes (outlines and glyph copies), under and over the text together. */
	public var decorationQuadCount(get, never):Int;

	private function get_decorationQuadCount():Int {
		return (_underTextDecorationMesh != null ? _underTextDecorationMesh.contentQuadCount : 0)
			+ (_overTextDecorationMesh != null ? _overTextDecorationMesh.contentQuadCount : 0);
	}

	private function _drawGlyphDecorationCommand(command:TextDecorationGlyphCommand, mesh:GraphaxeTextMeshRenderer):Void {
		if (command == null || command.run == null || command.run.format == null || command.run.hasAttachment || command.run.isNewline || command.alpha <= 0.0
			|| command.offsets == null || command.offsets.length == 0) {
			return;
		}

		var run:LayoutRun = command.run;
		var shapingSettings = run.source != null ? run.source.shapingSettings : null;
		var size:Int = run.format.__resolvedSize;
		@:privateAccess var font:Font = run.format.__font;
		// on an MSDF atlas, copies are distance fields too, drawn through the field's MSDF material
		var msdfData:EmbeddedMsdfFontData = _embeddedMsdfRenderingActive && font != null ? font._getEmbeddedMsdfData() : null;
		for (glyphIndex in 0...run.glyphLength) {
			if (_shouldSkipRenderableGlyph(run, glyphIndex)) {
				continue;
			}

			var glyph:Glyph = run.getGlyphAt(glyphIndex);
			var baselineX:Float = command.runStartX + run.getLayoutGlyphPenXAt(glyphIndex) + run.getGlyphXOffsetAt(glyphIndex);
			for (offset in command.offsets) {
				var offsetBaselineX:Float = baselineX + offset.x;
				var resolvedBaselineX:Float = _resolveGlyphBaselineX(offsetBaselineX, shapingSettings);
				var glyphTileInfo:GlyphRenderInfo = _getGlyphTileInfoForPosition(font, glyph, size, offsetBaselineX, shapingSettings);
				if (glyphTileInfo == null || glyphTileInfo.tileset == null) {
					continue;
				}

				var texture:Texture = _getTextureForTile(glyphTileInfo.tileset, glyphTileInfo.tileIndex);
				if (texture == null) {
					continue;
				}

				var x:Float = _snapGlyphCoordinateX(resolvedBaselineX + glyphTileInfo.offsetX, shapingSettings);
				var y:Float = _snapGlyphCoordinateY(command.baselineY + offset.y - run.getGlyphYOffsetAt(glyphIndex) - glyphTileInfo.offsetY, shapingSettings);
				if (msdfData != null && glyphTileInfo.tileset == msdfData.tileset) {
					mesh.addGlyphWithMaterial(_getMsdfCopyMaterial(), texture, x, y, glyphTileInfo.renderScale, glyphTileInfo.renderScale, command.color,
						command.alpha, _resolveGlyphTextureSmoothing());
				} else {
					mesh.addGlyph(texture, x, y, glyphTileInfo.renderScale, glyphTileInfo.renderScale, command.color, command.alpha,
						_resolveGlyphSmoothing(glyphTileInfo));
				}
			}
		}
	}

	/**
	 * A run's outline, one quad per glyph: on an MSDF atlas, the glyph's own tile through a material whose threshold
	 * is lowered by the thickness (the distance field filled further out); otherwise the glyph's outline tile, its
	 * raster grown by the thickness and cached beside it. Either way the corners come out round.
	 */
	private function _drawGlyphOutlineCommand(command:TextDecorationOutlineCommand, mesh:GraphaxeTextMeshRenderer):Void {
		if (command == null || command.run == null || command.run.format == null || command.run.hasAttachment || command.run.isNewline || command.alpha <= 0.0
			|| command.thickness <= 0) {
			return;
		}

		var run:LayoutRun = command.run;
		var shapingSettings = run.source != null ? run.source.shapingSettings : null;
		var size:Int = run.format.__resolvedSize;
		@:privateAccess var font:Font = run.format.__font;
		if (font == null) {
			return;
		}

		var msdfMaterial:SDFMaterial = _embeddedMsdfRenderingActive ? _getMsdfOutlineMaterial(font, size, command.thickness) : null;
		for (glyphIndex in 0...run.glyphLength) {
			if (_shouldSkipRenderableGlyph(run, glyphIndex)) {
				continue;
			}

			var glyph:Glyph = run.getGlyphAt(glyphIndex);
			var baselineX:Float = command.runStartX + run.getLayoutGlyphPenXAt(glyphIndex) + run.getGlyphXOffsetAt(glyphIndex);
			var glyphTileInfo:GlyphRenderInfo = msdfMaterial != null ? font.getEmbeddedMsdfGlyphTileInfo(glyph, size) : null;
			var material:SDFMaterial = msdfMaterial;
			if (glyphTileInfo == null) {
				// a glyph the atlas lacks is drawn from its raster, as its fill is
				material = null;
				glyphTileInfo = _getGlyphTileInfoForPosition(font, glyph, size, baselineX, shapingSettings, command.thickness);
			}
			if (glyphTileInfo == null || glyphTileInfo.tileset == null) {
				continue;
			}

			var texture:Texture = _getTextureForTile(glyphTileInfo.tileset, glyphTileInfo.tileIndex);
			if (texture == null) {
				continue;
			}

			var resolvedBaselineX:Float = _resolveGlyphBaselineX(baselineX, shapingSettings);
			var x:Float = _snapGlyphCoordinateX(resolvedBaselineX + glyphTileInfo.offsetX, shapingSettings);
			var y:Float = _snapGlyphCoordinateY(command.baselineY - run.getGlyphYOffsetAt(glyphIndex) - glyphTileInfo.offsetY, shapingSettings);
			if (material != null) {
				mesh.addGlyphWithMaterial(material, texture, x, y, glyphTileInfo.renderScale, glyphTileInfo.renderScale, command.color, command.alpha,
					_resolveGlyphTextureSmoothing());
			} else {
				mesh.addGlyph(texture, x, y, glyphTileInfo.renderScale, glyphTileInfo.renderScale, command.color, command.alpha,
					_resolveGlyphSmoothing(glyphTileInfo));
			}
		}
	}

	private function _getMsdfCopyMaterial():SDFMaterial {
		if (_msdfCopyMaterial == null) {
			_msdfCopyMaterial = cast _embeddedMsdfMaterial.clone();
		}
		return _msdfCopyMaterial;
	}

	/**
	 * The material that draws an outline `thickness` pixels wide from a font's MSDF atlas at `size`: the field's MSDF
	 * material with its threshold lowered by the thickness in distance units, so each glyph's distance field is filled
	 * that much further out. One per width, shared by every run drawn at it (the color comes from the quads). `null`
	 * when the font has no atlas.
	 */
	private function _getMsdfOutlineMaterial(font:Font, size:Int, thickness:Int):SDFMaterial {
		var data:EmbeddedMsdfFontData = font._getEmbeddedMsdfData();
		if (data == null || data.atlasSize <= 0.0 || data.distanceRange <= 0.0 || size <= 0) {
			return null;
		}

		var base:SDFMaterial = _embeddedMsdfMaterial;
		// atlas pixels per layout pixel, over the distance range: distance units per layout pixel
		var width:Float = thickness * data.atlasSize / (size * data.distanceRange);
		// the field ends at 0: keep the outline's anti-aliased edge inside it
		var widest:Float = base.threshold - base.softness;
		if (width > widest) width = widest;
		var threshold:Float = base.threshold - width;
		var key:Int = Math.round(threshold * 4096.0);
		if (_msdfOutlineMaterials == null) {
			_msdfOutlineMaterials = new IntMap();
		}

		var material:SDFMaterial = _msdfOutlineMaterials.get(key);
		if (material == null) {
			material = cast base.clone();
			material.setupBasic();
			material.threshold = threshold;
			_msdfOutlineMaterials.set(key, material);
		}
		return material;
	}

	/**
	 * Whether a run's stroke fits inside its MSDF atlas at the run's size: an atlas reaches half its distance range past
	 * a glyph's edge. A layout with a wider stroke renders from glyph rasters, whose outline tiles have no such limit.
	 */
	private function _canOutlineRunWithEmbeddedMsdf(run:LayoutRun):Bool {
		var thickness:Null<Int> = TextStrokeFormatExtension.getStrokeThickness(run.format);
		if (thickness == null || thickness <= 0) {
			return true;
		}

		@:privateAccess var font:Font = run.format.__font;
		var data:EmbeddedMsdfFontData = font != null ? font._getEmbeddedMsdfData() : null;
		if (data == null) {
			return false;
		}

		var resolvedThickness:Float = Math.min(thickness, TextGlyphRasterizer.MAX_STROKE_RADIUS);
		return resolvedThickness <= data.getOutlineReach(run.format.__resolvedSize, _embeddedMsdfMaterial.softness) + 0.0001;
	}

	public function drawExtensionVisuals(rectangles:Array<TextDecorationRect>, glyphCommands:Array<TextDecorationGlyphCommand>,
			?outlineCommands:Array<TextDecorationOutlineCommand>):Void {
		_clearDecorationMeshes();
		if (_underTextDecorationMesh != null) _underTextDecorationMesh.contentSmoothing = _resolveGlyphTextureSmoothing();
		if (_overTextDecorationMesh != null) _overTextDecorationMesh.contentSmoothing = _resolveGlyphTextureSmoothing();
		if ((rectangles == null || rectangles.length == 0) && (glyphCommands == null || glyphCommands.length == 0)
			&& (outlineCommands == null || outlineCommands.length == 0)) {
			_trimImages(_underTextExtensionQuads, _underTextExtensionLayer, 0);
			_trimImages(_overTextExtensionQuads, _overTextExtensionLayer, 0);
			return;
		}

		var underIndex:Int = 0;
		var overIndex:Int = 0;
		if (rectangles != null) {
			for (rect in rectangles) {
				if (rect == null || rect.width <= 0.0 || rect.height <= 0.0 || rect.alpha <= 0.0) {
					continue;
				}

				if (rect.layer == TextDecorationLayer.UNDER_TEXT) {
					var underQuad:Image = _getOrCreateSolidImage(_underTextExtensionQuads, _underTextExtensionLayer, underIndex++, rect.color);
					_applySolidImage(underQuad, rect.x, rect.y, rect.width, rect.height, rect.color, rect.alpha);
				} else {
					var overQuad:Image = _getOrCreateSolidImage(_overTextExtensionQuads, _overTextExtensionLayer, overIndex++, rect.color);
					_applySolidImage(overQuad, rect.x, rect.y, rect.width, rect.height, rect.color, rect.alpha);
				}
			}
		}

		_trimImages(_underTextExtensionQuads, _underTextExtensionLayer, underIndex);
		_trimImages(_overTextExtensionQuads, _overTextExtensionLayer, overIndex);

		// glyph copies (a shadow, say) first, then outlines over them
		if (glyphCommands != null) {
			for (command in glyphCommands) {
				if (command != null) {
					_drawGlyphDecorationCommand(command, _getDecorationMesh(command.layer));
				}
			}
		}
		if (outlineCommands != null) {
			for (command in outlineCommands) {
				if (command != null) {
					_drawGlyphOutlineCommand(command, _getDecorationMesh(command.layer));
				}
			}
		}
	}

	public function drawSelectionRects(rectangles:Array<Rectangle>, color:Int = 0xB5D5FF, alpha:Float = 0.35):Void {
		if (rectangles == null || rectangles.length == 0) {
			_trimImages(_selectionQuads, _selectionLayer, 0);
			return;
		}

		var quadIndex:Int = 0;
		for (rect in rectangles) {
			if (rect == null || rect.width <= 0.0 || rect.height <= 0.0) {
				continue;
			}

			var quad:Image = _getOrCreateSolidImage(_selectionQuads, _selectionLayer, quadIndex++, color);
			_applySolidImage(quad, rect.x + contentOffsetX, rect.y, rect.width, rect.height, color, alpha);
		}

		_trimImages(_selectionQuads, _selectionLayer, quadIndex);
	}

	public function showBackground(width:Float, height:Float, color:Int):Void {
		setViewportSize(width, height);
		if (_backgroundQuad == null) {
			_backgroundQuad = new Image(_placeholderTexture);
			_backgroundQuad.interactive = false;
		}

		if (_backgroundQuad.parent != _backgroundLayer) {
			_backgroundLayer.addChild(_backgroundQuad);
		}
		updateBackground(color);
	}

	public function showBorder(width:Float, height:Float, color:Int):Void {
		setViewportSize(width, height);
		if (_borderQuads.length == 0) {
			for (i in 0...4) {
				var quad:Image = new Image(_placeholderTexture);
				quad.interactive = false;
				_borderQuads.push(quad);
			}
		}

		for (quad in _borderQuads) {
			if (quad.parent != _borderLayer) {
				_borderLayer.addChild(quad);
			}
		}
		updateBorder(color);
	}

	public function updateBackground(color:Int):Void {
		if (_backgroundQuad == null) {
			return;
		}

		_applySolidImage(_backgroundQuad, 0.0, 0.0, viewportWidth, viewportHeight, color, 1.0);
	}

	public function updateBorder(color:Int):Void {
		if (_borderQuads.length == 0) {
			return;
		}

		var rightX:Float = viewportWidth > 0.0 ? viewportWidth - 1.0 : 0.0;
		var bottomY:Float = viewportHeight > 0.0 ? viewportHeight - 1.0 : 0.0;
		_applySolidImage(_borderQuads[0], 0.0, 0.0, viewportWidth, 1.0, color, 1.0);
		_applySolidImage(_borderQuads[1], 0.0, bottomY, viewportWidth, 1.0, color, 1.0);
		_applySolidImage(_borderQuads[2], 0.0, 0.0, 1.0, viewportHeight, color, 1.0);
		_applySolidImage(_borderQuads[3], rightX, 0.0, 1.0, viewportHeight, color, 1.0);
	}

	public function hideBackground():Void {
		if (_backgroundQuad != null && _backgroundQuad.parent != null) {
			_backgroundQuad.removeFromParent(false);
		}
	}

	public function hideBorder():Void {
		for (quad in _borderQuads) {
			if (quad.parent != null) {
				quad.removeFromParent(false);
			}
		}
	}

	public function disposeOwnedResources():Void {
		hideBackground();
		clearBorderTiles();
		clearSelectionTiles();
		clearUnderlineTiles();
		clearExtensionTiles();
		clearTextTiles();

		if (_backgroundQuad != null) {
			_backgroundQuad.dispose();
			_backgroundQuad = null;
		}

		for (tileset in _tilesetTextures.keys()) {
			_releaseTilesetTexture(tileset, _tilesetTextures.get(tileset));
		}
		_tilesetTextures = new ObjectMap();

		_placeholderTexture = null;

		if (_backgroundLayer != null) {
			_backgroundLayer.removeFromParent(true);
			_backgroundLayer = null;
		}
		if (_borderLayer != null) {
			_borderLayer.removeFromParent(true);
			_borderLayer = null;
		}
		if (_selectionLayer != null) {
			_selectionLayer.removeFromParent(true);
			_selectionLayer = null;
		}
		if (_underlineLayer != null) {
			_underlineLayer.removeFromParent(true);
			_underlineLayer = null;
		}
		if (_underTextExtensionLayer != null) {
			_underTextExtensionLayer.removeFromParent(true);
			_underTextExtensionLayer = null;
		}
		if (_textMeshLayer != null) {
			_textMeshLayer.removeFromParent(true);
			_textMeshLayer = null;
		}
		if (_suffixScratch != null) { _suffixScratch.dispose(); _suffixScratch = null; }
		if (_textLayer != null) {
			_textLayer.removeFromParent(true);
			_textLayer = null;
		}
		if (_overTextExtensionLayer != null) {
			_overTextExtensionLayer.removeFromParent(true);
			_overTextExtensionLayer = null;
		}
		if (_underTextDecorationMesh != null) {
			_underTextDecorationMesh.removeFromParent(true);
			_underTextDecorationMesh = null;
		}
		if (_overTextDecorationMesh != null) {
			_overTextDecorationMesh.removeFromParent(true);
			_overTextDecorationMesh = null;
		}
		_msdfCopyMaterial = null;
		_msdfOutlineMaterials = null;
		if (view != null) {
			view.removeFromParent(true);
			view = null;
		}
	}

	private inline function _applySolidImage(image:Image, x:Float, y:Float, width:Float, height:Float, color:Int, alpha:Float):Void {
		image.x = _snapCoordinateX(x);
		image.y = _snapCoordinateY(y);
		image.width = width;
		image.height = height;
		image.color = color;
		image.alpha = alpha;
		image.visible = width > 0.0 && height > 0.0 && alpha > 0.0;
	}

	private function _getOrCreateSolidImage(images:Array<Image>, layer:Sprite, index:Int, color:Int):Image {
		var image:Image;
		if (index < images.length) {
			image = images[index];
		} else {
			image = new Image(_placeholderTexture);
			image.interactive = false;
			images.push(image);
		}

		if (image.parent != layer) {
			if (index >= layer.numChildren) {
				layer.addChild(image);
			} else {
				layer.addChildAt(image, index);
			}
		}
		image.color = color;
		return image;
	}

	private function _getOrCreateImage(index:Int):Image {
		var image:Image;
		if (index < _textImages.length) {
			image = _textImages[index];
		} else {
			image = new Image(_placeholderTexture);
			image.interactive = false;
			_textImages.push(image);
		}

		if (image.parent != _textLayer) {
			if (index >= _textLayer.numChildren) {
				_textLayer.addChild(image);
			} else {
				_textLayer.addChildAt(image, index);
			}
		}
		return image;
	}

	private function _trimImages(images:Array<Image>, layer:Sprite, count:Int):Void {
		for (i in count...images.length) {
			var image:Image = images[i];
			if (image != null && image.parent == layer) {
				image.removeFromParent(false);
			}
		}
	}

	private function _purgeUnusedTilesetTextureEntries():Void {
		var unusedTilesets:Array<TextTileset> = [];
		for (tileset in _tilesetTextures.keys()) {
			if (tileset != null) {
				var entry:GraphaxeTilesetTextureCacheEntry = _tilesetTextures.get(tileset);
				if (entry != null && !_isTextureCacheEntryInUse(entry)) {
					unusedTilesets.push(tileset);
				}
			}
		}

		for (tileset in unusedTilesets) {
			var entry:GraphaxeTilesetTextureCacheEntry = _tilesetTextures.get(tileset);
			_releaseTilesetTexture(tileset, entry);
			_tilesetTextures.remove(tileset);
		}
	}

	private function _isTextureCacheEntryInUse(entry:GraphaxeTilesetTextureCacheEntry):Bool {
		if (entry == null) {
			return false;
		}

		return _imageArrayUsesTextureCacheEntry(_textImages, entry)
			|| _meshRendererUsesTextureCacheEntry(_textMeshLayer, entry)
			|| _meshRendererUsesTextureCacheEntry(_underTextDecorationMesh, entry)
			|| _meshRendererUsesTextureCacheEntry(_overTextDecorationMesh, entry);
	}

	private function _meshRendererUsesTextureCacheEntry(renderer:GraphaxeTextMeshRenderer, entry:GraphaxeTilesetTextureCacheEntry):Bool {
		if (renderer == null || entry == null) {
			return false;
		}
		if (entry.treeEntry != null) {
			// Several font pages can share one sprite payload; match the actual glyph handles.
			for (texture in entry.subTextures) if (renderer.usesContentTexture(texture)) return true;
			return false;
		}

		if (entry.baseTexture != null && renderer.usesContentTexture(entry.baseTexture)) {
			return true;
		}

		return entry.baseTexture != null && renderer.usesContentTextureData(entry.baseTexture.data);
	}

	private function _imageArrayUsesTextureCacheEntry(images:Array<Image>, entry:GraphaxeTilesetTextureCacheEntry):Bool {
		if (images == null) {
			return false;
		}

		for (image in images) {
			if (image != null && image.parent != null && _textureBelongsToCacheEntry(image.texture, entry)) {
				return true;
			}
		}

		return false;
	}

	private function _textureBelongsToCacheEntry(texture:Texture, entry:GraphaxeTilesetTextureCacheEntry):Bool {
		if (texture == null || entry == null) {
			return false;
		}
		if (entry.treeEntry != null) {
			if (texture == entry.baseTexture) return true;
			for (glyph in entry.subTextures) if (glyph == texture) return true;
			return false;
		}

		return entry.baseTexture != null && texture.data == entry.baseTexture.data;
	}

	private function _getRunColor(run:LayoutRun):Int {
		if (run == null || run.format == null) {
			return _textColor;
		}

		return run.format.__resolvedColor;
	}

	private function _applyEmbeddedFontMaterialForLayout(layout:TextLayout):Void {
		var useMsdf = _shouldUseEmbeddedMsdfForLayout(layout);
		if (_embeddedMsdfRenderingActive == useMsdf) return;
		_embeddedMsdfRenderingActive = useMsdf;
		_geometryRevision++;
		if (_textMeshLayer == null) {
			return;
		}

		if (_embeddedMsdfRenderingActive) {
			_textMeshLayer.contentMaterial = _embeddedMsdfMaterial;
		} else {
			_textMeshLayer.contentMaterial = null;
		}
	}

	private function _shouldUseEmbeddedMsdfForLayout(layout:TextLayout):Bool {
		if (_embeddedFontRenderMode != EmbeddedFontRenderMode.ATLAS_MSDF || layout == null || layout.lineBoxes == null || layout.lineBoxes.length == 0) {
			return false;
		}

		var sawRenderableRun:Bool = false;
		for (line in layout.lineBoxes) {
			if (!_isLineVisible(line)) {
				continue;
			}

			for (run in line.runs) {
				if (run == null) {
					continue;
				}

				if (run.hasAttachment) {
					return false;
				}

				if (_canRenderRunWithEmbeddedMsdf(run)) {
					if (!_canOutlineRunWithEmbeddedMsdf(run)) {
						return false;
					}
					sawRenderableRun = true;
					continue;
				}

				if (_runHasRenderableGlyphs(run)) {
					return false;
				}
			}
		}

		return sawRenderableRun;
	}

	private inline function _canRenderRunWithEmbeddedMsdf(run:LayoutRun):Bool {
		if (!_runHasRenderableGlyphs(run) || run == null || run.format == null) {
			return false;
		}

		@:privateAccess var font:Font = run.format.__font;
		return font != null && font.canUseEmbeddedMsdf();
	}

	private function _runHasRenderableGlyphs(run:LayoutRun):Bool {
		if (run == null || run.hasAttachment || run.glyphLength <= 0) {
			return false;
		}

		for (glyphIndex in 0...run.glyphLength) {
			if (!_shouldSkipRenderableGlyph(run, glyphIndex)) {
				return true;
			}
		}

		return false;
	}

	private function _getPasswordGlyphKey(run:LayoutRun):String {
		return run.format.__fontCacheKey + "|" + run.format.__resolvedSize + "|" + _passwordChar;
	}

	private function _getPasswordGlyphEntry(run:LayoutRun):GraphaxePasswordGlyphCacheEntry {
		var key:String = _getPasswordGlyphKey(run);
		var cachedEntry:GraphaxePasswordGlyphCacheEntry = _passwordGlyphCache.get(key);
		if (cachedEntry != null) {
			return cachedEntry;
		}

		var passwordRun = TextShaper.shape(_passwordChar, run.format, run.source != null ? run.source.shapingSettings : null);
		var glyph:Null<Glyph> = passwordRun.glyphLength > 0 ? passwordRun.getGlyphAt(0) : null;
		var entry = new GraphaxePasswordGlyphCacheEntry(
			glyph,
			passwordRun.length > 0 ? passwordRun.getCharWidthAt(0) : 0.0,
			passwordRun.length > 0 ? passwordRun.compiledWidth : 0.0,
			passwordRun.glyphLength > 0 ? passwordRun.getGlyphXOffsetAt(0) : 0.0,
			passwordRun.glyphLength > 0 ? passwordRun.getGlyphYOffsetAt(0) : 0.0
		);
		_passwordGlyphCache.set(key, entry);
		return entry;
	}

	private inline function _usesCompiledPasswordMetrics(layout:TextLayout):Bool {
		return layout != null && layout.usesCompiledLayoutMetrics();
	}

	private inline function _getPasswordAdvance(layout:TextLayout, run:LayoutRun, entry:GraphaxePasswordGlyphCacheEntry):Float {
		var advance:Float = _usesCompiledPasswordMetrics(layout) ? entry.compiledAdvance : entry.advance;
		if (advance <= 0.0) {
			advance = run.length > 0 ? run.getLayoutCharWidthAt(0) : 0.0;
		}

		return advance;
	}

	/** Phases per pixel: SUBPIXEL places glyphs to a quarter pixel, PIXEL to whole pixels. */
	private inline function _glyphPhases(?shapingSettings:TextShapingSettings):Int {
		return (_gridFitType == gx.text.GridFitType.SUBPIXEL || TextShapingSettings.resolve(shapingSettings).usesGlyphPhases()) && _deviceScaleX > 0.0
			? GlyphCacheManager.GLYPH_PHASES : 1;
	}

	/** Where a glyph is across the screen, in 1/_glyphPhases() pixel steps. */
	private inline function _glyphDeviceStep(logicalBaselineX:Float, ?shapingSettings:TextShapingSettings):Int {
		return Math.round((_deviceOriginX + logicalBaselineX * _deviceScaleX) * _glyphPhases(shapingSettings));
	}

	// On the screen's pixels, a glyph is drawn at the whole pixel at or left of its position, from a raster
	// shifted by the rest (its phase), so it is placed to half a phase step and sampled 1:1. With one
	// phase (PIXEL) that is the nearest whole pixel and an unshifted raster.
	private inline function _resolveGlyphBaselineX(logicalBaselineX:Float, ?shapingSettings:TextShapingSettings):Float {
		if (!_placesOnDevicePixels()) {
			return _snapGlyphCoordinateX(logicalBaselineX, shapingSettings);
		}

		var wholePixel:Int = Math.floor(_glyphDeviceStep(logicalBaselineX, shapingSettings) / _glyphPhases(shapingSettings));
		return (wholePixel - _deviceOriginX) / _deviceScaleX;
	}

	/** How many times its size a glyph is rasterized at: as large as it's drawn, unless that's huge. */
	private inline function _glyphRasterScale(size:Int):Float {
		var largest:Float = size < MAX_RASTER_SIZE ? MAX_RASTER_SIZE / size : 1.0;
		return _rasterScale < largest ? _rasterScale : largest;
	}

	/** A glyph's tile for where it lands; with `strokeRadius` > 0, its raster outline tile (never an MSDF tile). */
	private function _getGlyphTileInfoForPosition(font:Font, glyph:Glyph, size:Int, logicalBaselineX:Float,
			?shapingSettings:TextShapingSettings, strokeRadius:Int = 0):GlyphRenderInfo {
		if (_embeddedMsdfRenderingActive && font != null && strokeRadius <= 0) {
			var msdfGlyphInfo:GlyphRenderInfo = font.getEmbeddedMsdfGlyphTileInfo(glyph, size);
			if (msdfGlyphInfo != null) {
				return msdfGlyphInfo;
			}
		}
		if (!_placesOnDevicePixels()) {
			return font.getGlyphTileInfo(glyph, size, _glyphRasterScale(size), 0, 1, shapingSettings, strokeRadius);
		}

		var phases:Int = _glyphPhases(shapingSettings);
		var step:Int = _glyphDeviceStep(logicalBaselineX, shapingSettings);
		var phase:Int = step - Math.floor(step / phases) * phases;
		return font.getGlyphTileInfo(glyph, size, _glyphRasterScale(size), phase, phases, shapingSettings, strokeRadius);
	}

	private inline function _isLineVisible(line:LineBox):Bool {
		if (line == null || line.y < VERTICAL_GUTTER - 0.001) {
			return false;
		}

		if (line.y <= VERTICAL_GUTTER + 0.001) {
			return true;
		}

		return line.baselineY + line.descent <= viewportHeight + 0.001;
	}

	private inline function _getHorizontalCullPadding(fontSize:Int):Float {
		return fontSize > HORIZONTAL_CULL_PADDING ? fontSize : HORIZONTAL_CULL_PADDING;
	}

	private inline function _isHorizontallyVisible(startX:Float, endX:Float, left:Float, right:Float):Bool {
		if (endX < startX) {
			endX = startX;
		}

		return endX > left && startX < right;
	}

	private function _findFirstVisibleGlyphIndex(run:LayoutRun, runStartX:Float, runEndX:Float, left:Float):Int {
		var low:Int = 0;
		var high:Int = run.glyphLength;
		while (low < high) {
			var mid:Int = low + ((high - low) >> 1);
			var glyphEndX:Float = mid + 1 < run.glyphLength ? runStartX + run.getLayoutGlyphPenXAt(mid + 1) : runEndX;
			if (glyphEndX <= left) {
				low = mid + 1;
			} else {
				high = mid;
			}
		}

		return low;
	}

	private function _findLastVisibleGlyphIndexExclusive(run:LayoutRun, runStartX:Float, right:Float):Int {
		var low:Int = 0;
		var high:Int = run.glyphLength;
		while (low < high) {
			var mid:Int = low + ((high - low) >> 1);
			var glyphStartX:Float = runStartX + run.getLayoutGlyphPenXAt(mid);
			if (glyphStartX < right) {
				low = mid + 1;
			} else {
				high = mid;
			}
		}

		return low;
	}

	private inline function _isUnderlinedRun(run:LayoutRun):Bool {
		return run != null && run.format != null && run.format.__resolvedUnderlined && !run.isNewline;
	}

	private inline function _getUnderlineThickness(run:LayoutRun):Float {
		if (run == null || run.format == null) {
			return 1.0;
		}

		var thickness:Float = Math.round(run.format.__resolvedSize * 0.08);
		if (thickness < 1.0) {
			thickness = 1.0;
		} else if (thickness > 3.0) {
			thickness = 3.0;
		}

		return thickness;
	}

	private inline function _getUnderlineY(line:LineBox, run:LayoutRun, thickness:Float):Float {
		var descent:Float = (run != null && run.format != null) ? run.format.__lineDescent : line.descent;
		var offset:Float = Math.round(descent * 0.35);
		var minimumOffset:Float = thickness + 1.0;
		if (offset < minimumOffset) {
			offset = minimumOffset;
		}

		var underlineY:Float = line.baselineY + offset;
		var maxUnderlineY:Float = line.y + line.height - thickness;
		if (underlineY > maxUnderlineY) {
			underlineY = maxUnderlineY;
		}
		if (underlineY < line.y) {
			underlineY = line.y;
		}

		return underlineY;
	}

	private inline function _drawUnderlineSegment(quadIndex:Int, line:LineBox, run:LayoutRun, startX:Float, endX:Float):Int {
		if (!_isUnderlinedRun(run)) {
			return quadIndex;
		}

		var clippedStartX:Float = startX < 0.0 ? 0.0 : startX;
		var clippedEndX:Float = endX > viewportWidth ? viewportWidth : endX;
		if (clippedEndX <= clippedStartX) {
			return quadIndex;
		}

		var thickness:Float = _getUnderlineThickness(run);
		var quad:Image = _getOrCreateSolidImage(_underlineQuads, _underlineLayer, quadIndex++, _getRunColor(run));
		var y:Float = _getUnderlineY(line, run, thickness);
		if (_placesOnDevicePixels()) {
			var scale:Float = Math.abs(_deviceScaleY);
			y = _snapGlyphCoordinateY(y);
			thickness = Math.max(1.0, Math.round(thickness * scale)) / scale;
		}
		_applySolidImage(quad, clippedStartX, y, clippedEndX - clippedStartX, thickness, _getRunColor(run), 1.0);
		return quadIndex;
	}

	private function _precacheVisibleTextLayoutGlyphs(layout:TextLayout, startLineIndex:Int = 0):Void {
		var lines:Array<LineBox> = layout.lineBoxes;
		if (lines.length == 0) {
			return;
		}

		for (lineIndex in startLineIndex...lines.length) {
			var line = lines[lineIndex];
			if (!_isLineVisible(line)) {
				continue;
			}

			var runs:Array<LayoutRun> = line.runs;
			if (runs.length > 0) {
				_precacheBulletTile(line, runs[0]);
			}

			var runStartX:Float = line.x + contentOffsetX;
			for (run in runs) {
				var runEndX:Float = runStartX + run.width;
				var size:Int = run.format.__resolvedSize;
				var horizontalCullPadding:Float = _getHorizontalCullPadding(size);
				var horizontalCullLeft:Float = -horizontalCullPadding;
				var horizontalCullRight:Float = viewportWidth + horizontalCullPadding;
				if (!_isHorizontallyVisible(runStartX, runEndX, horizontalCullLeft, horizontalCullRight)) {
					runStartX = runEndX;
					if (runStartX >= horizontalCullRight) {
						break;
					}
					continue;
				}

				if (run.hasAttachment) {
					runStartX += run.width;
					continue;
				}

				var firstVisibleGlyphIndex:Int = 0;
				var lastVisibleGlyphIndexExclusive:Int = run.glyphLength;
				if (runStartX < horizontalCullLeft || runEndX > horizontalCullRight) {
					firstVisibleGlyphIndex = _findFirstVisibleGlyphIndex(run, runStartX, runEndX, horizontalCullLeft);
					lastVisibleGlyphIndexExclusive = _findLastVisibleGlyphIndexExclusive(run, runStartX, horizontalCullRight);
					if (lastVisibleGlyphIndexExclusive <= firstVisibleGlyphIndex) {
						runStartX = runEndX;
						if (runStartX >= horizontalCullRight) {
							break;
						}
						continue;
					}
				}

				_precacheVisibleRunGlyphs(run, runStartX, firstVisibleGlyphIndex, lastVisibleGlyphIndexExclusive);
				runStartX += run.width;
			}
		}
	}

	private function _precacheVisibleRunGlyphs(run:LayoutRun, runStartX:Float, firstVisibleGlyphIndex:Int, lastVisibleGlyphIndexExclusive:Int):Void {
		if (run == null || run.hasAttachment || run.format == null || firstVisibleGlyphIndex >= lastVisibleGlyphIndexExclusive) {
			return;
		}

		var size:Int = run.format.__resolvedSize;
		@:privateAccess var font:Font = run.format.__font;
		var shapingSettings = run.source != null ? run.source.shapingSettings : null;
		for (glyphIndex in firstVisibleGlyphIndex...lastVisibleGlyphIndexExclusive) {
			if (_shouldSkipRenderableGlyph(run, glyphIndex)) {
				continue;
			}

			var glyph:Glyph = run.getGlyphAt(glyphIndex);
			var baselineX:Float = runStartX + run.getLayoutGlyphPenXAt(glyphIndex) + run.getGlyphXOffsetAt(glyphIndex);
			_getGlyphTileInfoForPosition(font, glyph, size, baselineX, shapingSettings);
		}
	}

	private function _precacheGlyphDecorationCommand(command:TextDecorationGlyphCommand):Void {
		if (command == null || command.run == null || command.run.format == null || command.run.hasAttachment || command.run.isNewline || command.alpha <= 0.0
			|| command.offsets == null || command.offsets.length == 0) {
			return;
		}

		var run:LayoutRun = command.run;
		var shapingSettings = run.source != null ? run.source.shapingSettings : null;
		var size:Int = run.format.__resolvedSize;
		@:privateAccess var font:Font = run.format.__font;
		for (glyphIndex in 0...run.glyphLength) {
			if (_shouldSkipRenderableGlyph(run, glyphIndex)) {
				continue;
			}

			var glyph:Glyph = run.getGlyphAt(glyphIndex);
			var baselineX:Float = command.runStartX + run.getLayoutGlyphPenXAt(glyphIndex) + run.getGlyphXOffsetAt(glyphIndex);
			for (offset in command.offsets) {
				_getGlyphTileInfoForPosition(font, glyph, size, baselineX + offset.x, shapingSettings);
			}
		}
	}

	private function _precacheGlyphOutlineCommand(command:TextDecorationOutlineCommand):Void {
		if (command == null || command.run == null || command.run.format == null || command.run.hasAttachment || command.run.isNewline || command.alpha <= 0.0
			|| command.thickness <= 0) {
			return;
		}

		var run:LayoutRun = command.run;
		@:privateAccess var font:Font = run.format.__font;
		if (font == null) {
			return;
		}

		var size:Int = run.format.__resolvedSize;
		// an MSDF atlas is baked: only raster outline tiles are made
		var msdf:Bool = _embeddedMsdfRenderingActive && font.canUseEmbeddedMsdf();
		var shapingSettings = run.source != null ? run.source.shapingSettings : null;
		for (glyphIndex in 0...run.glyphLength) {
			if (_shouldSkipRenderableGlyph(run, glyphIndex)) {
				continue;
			}

			var glyph:Glyph = run.getGlyphAt(glyphIndex);
			if (msdf && font.getEmbeddedMsdfGlyphTileInfo(glyph, size) != null) {
				continue;
			}

			var baselineX:Float = command.runStartX + run.getLayoutGlyphPenXAt(glyphIndex) + run.getGlyphXOffsetAt(glyphIndex);
			_getGlyphTileInfoForPosition(font, glyph, size, baselineX, shapingSettings, command.thickness);
		}
	}

	private inline function _drawGlyphImage(imageIndex:Int, glyphTileInfo:GlyphRenderInfo, x:Float, y:Float, color:Int, ?shapingSettings:TextShapingSettings):Int {
		if (glyphTileInfo == null || glyphTileInfo.tileset == null) {
			return imageIndex;
		}

		var texture:Texture = _getTextureForTile(glyphTileInfo.tileset, glyphTileInfo.tileIndex);
		if (texture == null) {
			return imageIndex;
		}

		if (_textMeshLayer != null) {
			_textMeshLayer.addGlyph(texture, _snapGlyphCoordinateX(x, shapingSettings), _snapGlyphCoordinateY(y, shapingSettings), glyphTileInfo.renderScale,
				glyphTileInfo.renderScale, color, 1.0, _resolveGlyphSmoothing(glyphTileInfo));
		}
		return imageIndex;
	}

	private inline function _drawBulletFallback(imageIndex:Int, line:LineBox, run:LayoutRun, ?shapingSettings:TextShapingSettings):Int {
		var bulletSize:Float = Math.max(3.0, Math.min(6.0, Math.round((run != null && run.format != null ? run.format.__resolvedSize : line.height) * 0.24)));
		if (_textMeshLayer != null) {
			_textMeshLayer.addGlyph(_placeholderTexture, _snapGlyphCoordinateX(line.x + contentOffsetX - (BULLET_LEFT_INSET * 0.5), shapingSettings),
				_snapGlyphCoordinateY(line.baselineY - (line.ascent * 0.38), shapingSettings), bulletSize, bulletSize, _getRunColor(run), 1.0,
				_resolveGlyphTextureSmoothing());
		}
		return imageIndex;
	}

	private static inline function _resolveHtml5SpecialCharGlyph(charCode:Int, font:Font):Glyph {
		#if (js && html5)
		return charCode;
		#else
		@:privateAccess var limeFont = font != null ? font._font : null;
		return limeFont != null ? limeFont.getGlyph(String.fromCharCode(charCode)) : -1;
		#end
	}

	private inline function _precacheBulletTile(line:LineBox, run:LayoutRun):Void {
		if (!line.showsBullet || run == null || run.format == null) {
			return;
		}

		var shapingSettings = run.source != null ? run.source.shapingSettings : null;
		@:privateAccess var font:Font = run.format.__font;
		var bulletGlyph:Glyph = _resolveHtml5SpecialCharGlyph(BULLET_CHAR.charCodeAt(0), font);
		if (cast(bulletGlyph, Int) <= 0) {
			return;
		}

		var baselineX:Float = line.x + contentOffsetX - (BULLET_LEFT_INSET * 0.55);
		_getGlyphTileInfoForPosition(font, bulletGlyph, run.format.__resolvedSize, baselineX, shapingSettings);
	}

	private inline function _drawBulletTile(imageIndex:Int, line:LineBox, run:LayoutRun):Int {
		if (!line.showsBullet || run == null || run.format == null) {
			return imageIndex;
		}

		var shapingSettings = run.source != null ? run.source.shapingSettings : null;
		@:privateAccess var font:Font = run.format.__font;
		var bulletGlyph:Glyph = _resolveHtml5SpecialCharGlyph(BULLET_CHAR.charCodeAt(0), font);
		if (cast(bulletGlyph, Int) <= 0) {
			return _drawBulletFallback(imageIndex, line, run, shapingSettings);
		}

		var baselineX:Float = line.x + contentOffsetX - (BULLET_LEFT_INSET * 0.55);
		var resolvedBaselineX:Float = _resolveGlyphBaselineX(baselineX, shapingSettings);
		var glyphTileInfo:GlyphRenderInfo = _getGlyphTileInfoForPosition(font, bulletGlyph, run.format.__resolvedSize, baselineX, shapingSettings);
		return _drawGlyphImage(imageIndex, glyphTileInfo, resolvedBaselineX + glyphTileInfo.offsetX, line.baselineY - glyphTileInfo.offsetY, _getRunColor(run), shapingSettings);
	}

	private inline function _drawAttachmentTile(imageIndex:Int, run:LayoutRun, runStartX:Float, baselineY:Float):Int {
		if (run == null || !run.hasAttachment || run.attachment == null) {
			return imageIndex;
		}

		var attachment:TextInlineAttachment = run.attachment;
		_hasAttachments = true;
		var tileset:TextTileset = attachment.getTileset();
		if (tileset == null) {
			return imageIndex;
		}

		var texture:Texture = _getTextureForTile(tileset, 0);
		if (texture == null) {
			return imageIndex;
		}

		var scaleX:Float = texture.width > 0.0 ? attachment.width / texture.width : 1.0;
		var scaleY:Float = texture.height > 0.0 ? attachment.height / texture.height : 1.0;
		var shapingSettings = run.source != null ? run.source.shapingSettings : null;
		var attachmentAscent:Float = run.format != null ? run.format.__lineAscent : attachment.height;
		if (_textMeshLayer != null) {
			_textMeshLayer.addGlyph(texture, _snapGlyphCoordinateX(runStartX, shapingSettings), _snapGlyphCoordinateY(baselineY - attachmentAscent, shapingSettings), scaleX,
				scaleY, 0xFFFFFF, 1.0, TextureSmoothing.BILINEAR);
		}
		return imageIndex;
	}

	private static inline function _isRenderableGlyphCharCode(charCode:Int):Bool {
		return charCode > 32;
	}

	private inline function _resolveGlyphTextureSmoothing():TextureSmoothing {
		if (_embeddedMsdfRenderingActive) {
			return TextureSmoothing.BILINEAR;
		}
		// 1:1 sampling is exact only when the glyphs sit on whole pixels at the size they're drawn
		if (_textureSmoothing == TextureSmoothing.NONE && !_placesOnDevicePixels()) {
			return TextureSmoothing.BILINEAR;
		}

		return _textureSmoothing;
	}

	/** How one glyph is sampled: smoothly where it's rasterized at another size than it's drawn, as huge text is. */
	private inline function _resolveGlyphSmoothing(glyphTileInfo:GlyphRenderInfo):TextureSmoothing {
		var smoothing:TextureSmoothing = _resolveGlyphTextureSmoothing();
		return smoothing == TextureSmoothing.NONE && Math.abs(glyphTileInfo.renderScale * _rasterScale - 1.0) > 0.01 ? TextureSmoothing.BILINEAR : smoothing;
	}

	private inline function _snapCoordinateX(value:Float):Float {
		if (!_pixelSnapping) {
			return value;
		}

		var snapScale:Float = _getCoordinateSnapScaleX();
		if (snapScale <= 0.0) {
			return value;
		}

		return Math.round(value * snapScale) / snapScale;
	}

	private inline function _snapCoordinateY(value:Float):Float {
		if (!_pixelSnapping) {
			return value;
		}

		var snapScale:Float = _getCoordinateSnapScaleY();
		if (snapScale <= 0.0) {
			return value;
		}

		return Math.round(value * snapScale) / snapScale;
	}

	private inline function _snapGlyphCoordinateX(value:Float, ?shapingSettings:TextShapingSettings):Float {
		if (_placesOnDevicePixels()) {
			return (Math.round(_deviceOriginX + value * _deviceScaleX) - _deviceOriginX) / _deviceScaleX;
		}
		if (!_shouldSnapGlyphPlacement(shapingSettings)) {
			return value;
		}

		return _snapCoordinateX(value);
	}

	private inline function _snapGlyphCoordinateY(value:Float, ?shapingSettings:TextShapingSettings):Float {
		if (_placesOnDevicePixels()) {
			return (Math.round(_deviceOriginY + value * _deviceScaleY) - _deviceOriginY) / _deviceScaleY;
		}
		if (!_shouldSnapGlyphPlacement(shapingSettings)) {
			return value;
		}

		return _snapCoordinateY(value);
	}

	private inline function _shouldSnapGlyphPlacement(?shapingSettings:TextShapingSettings):Bool {
		return _pixelSnapping;
	}

	private function _getCoordinateSnapScaleX():Float {
		var runtime:GraphaxeRuntime = GraphaxeRuntime.current;
		var resolvedScaleX:Float = Math.NaN;
		#if (js && html5)
		if (runtime != null && runtime.window != null) {
			var snapScaleX:Float = runtime.window.scale * runtime.window.stageViewScaleX;
			if (snapScaleX > 0.0 && !Math.isNaN(snapScaleX)) {
				resolvedScaleX = snapScaleX;
			}
		}
		#end
		return !Math.isNaN(resolvedScaleX)
			? resolvedScaleX
			: (runtime != null && runtime.config != null && runtime.config.contentScaleFactor > 0.0 ? runtime.config.contentScaleFactor : 1.0);
	}

	private function _getCoordinateSnapScaleY():Float {
		var runtime:GraphaxeRuntime = GraphaxeRuntime.current;
		var resolvedScaleY:Float = Math.NaN;
		#if (js && html5)
		if (runtime != null && runtime.window != null) {
			var snapScaleY:Float = runtime.window.scale * runtime.window.stageViewScaleY;
			if (snapScaleY > 0.0 && !Math.isNaN(snapScaleY)) {
				resolvedScaleY = snapScaleY;
			}
		}
		#end
		return !Math.isNaN(resolvedScaleY)
			? resolvedScaleY
			: (runtime != null && runtime.config != null && runtime.config.contentScaleFactor > 0.0 ? runtime.config.contentScaleFactor : 1.0);
	}

	private static inline function _shouldSkipRenderableGlyph(run:LayoutRun, glyphIndex:Int):Bool {
		if (run == null || run.length <= 0) {
			return true;
		}

		var charOffset:Int = run.getCharOffsetForGlyphBoundary(glyphIndex);
		if (charOffset < 0 || charOffset >= run.length) {
			return true;
		}

		return !_isRenderableGlyphCharCode(run.chars.charCodeAt(charOffset));
	}

	private function _drawPasswordTextLayout(layout:TextLayout):Void {
		var lines:Array<LineBox> = layout.lineBoxes;
		if (lines.length == 0) {
			if (_textMeshLayer != null) {
				_textMeshLayer.clear();
			}
			_trimImages(_underlineQuads, _underlineLayer, 0);
			_trimImages(_textImages, _textLayer, 0);
			return;
		}

		if (_textMeshLayer != null) {
			_textMeshLayer.clear();
		}
		var underlineIndex:Int = 0;
		var textIndex:Int = 0;
		for (line in lines) {
			if (!_isLineVisible(line) || line.visibleLength <= 0) {
				continue;
			}

			var runs:Array<LayoutRun> = line.runs;
			if (runs.length > 0) {
				textIndex = _drawBulletTile(textIndex, line, runs[0]);
			}

			var currentX:Float = line.x + contentOffsetX;
			var currentIndex:Int = line.startIndex;
			var visibleEndIndex:Int = line.startIndex + line.visibleLength;
			var lastVisibleCharIndex:Int = visibleEndIndex - 1;
			var lineVisualEndX:Float = _getPasswordLineVisualEndX(layout, line) + contentOffsetX;
			for (run in runs) {
				var passwordGlyph:GraphaxePasswordGlyphCacheEntry = _getPasswordGlyphEntry(run);
				if (currentIndex >= visibleEndIndex) {
					break;
				}

				var runVisibleLength:Int = run.length;
				var remainingVisibleLength:Int = visibleEndIndex - currentIndex;
				if (runVisibleLength > remainingVisibleLength) {
					runVisibleLength = remainingVisibleLength;
				}

				if (runVisibleLength <= 0) {
					currentIndex += run.length;
					continue;
				}

				var passwordAdvance:Float = _getPasswordAdvance(layout, run, passwordGlyph);
				var horizontalCullPadding:Float = _getHorizontalCullPadding(run.format.__resolvedSize);
				var horizontalCullLeft:Float = -horizontalCullPadding;
				var horizontalCullRight:Float = viewportWidth + horizontalCullPadding;
				var runEndsAtLineEnd:Bool = currentIndex + runVisibleLength - 1 == lastVisibleCharIndex;
				var runEndX:Float = runEndsAtLineEnd ? lineVisualEndX : currentX + (passwordAdvance * runVisibleLength);
				if (runEndX < currentX) {
					runEndX = currentX;
				}
				if (!_isHorizontallyVisible(currentX, runEndX, horizontalCullLeft, horizontalCullRight)) {
					currentX = runEndX;
					currentIndex += run.length;
					if (currentX >= horizontalCullRight) {
						break;
					}
					continue;
				}

				var firstVisibleCharOffset:Int = 0;
				if (passwordAdvance > 0.0 && currentX < horizontalCullLeft) {
					firstVisibleCharOffset = Std.int(Math.floor((horizontalCullLeft - currentX) / passwordAdvance));
					if (firstVisibleCharOffset < 0) {
						firstVisibleCharOffset = 0;
					}
					if (firstVisibleCharOffset > runVisibleLength) {
						firstVisibleCharOffset = runVisibleLength;
					}
				}

				// start drawing at the first visible character, not at the run's scrolled-off start
				currentX += passwordAdvance * firstVisibleCharOffset;
				var underlineStartX:Float = currentX;
				var reachedHorizontalEnd:Bool = false;
				for (localCharIndex in firstVisibleCharOffset...runVisibleLength) {
					var globalCharIndex:Int = currentIndex + localCharIndex;
					var nextX:Float = globalCharIndex == lastVisibleCharIndex ? lineVisualEndX : currentX + passwordAdvance;
					if (nextX < currentX) {
						nextX = currentX;
					}
					if (!_isHorizontallyVisible(currentX, nextX, horizontalCullLeft, horizontalCullRight)) {
						currentX = nextX;
						if (currentX >= horizontalCullRight) {
							reachedHorizontalEnd = true;
							break;
						}
						continue;
					}

					if (passwordGlyph != null && passwordGlyph.glyph != null) {
						var shapingSettings = run.source != null ? run.source.shapingSettings : null;
						var baselineX:Float = currentX + passwordGlyph.xOffset;
						var resolvedBaselineX:Float = _resolveGlyphBaselineX(baselineX, shapingSettings);
						var glyphTileInfo:GlyphRenderInfo = _getGlyphTileInfoForPosition(run.format.__font, passwordGlyph.glyph, run.format.__resolvedSize,
							baselineX, shapingSettings);
						textIndex = _drawGlyphImage(textIndex, glyphTileInfo, resolvedBaselineX + glyphTileInfo.offsetX,
							line.baselineY - passwordGlyph.yOffset - glyphTileInfo.offsetY, _getRunColor(run), shapingSettings);
					}

					currentX = nextX;
				}

				underlineIndex = _drawUnderlineSegment(underlineIndex, line, run, underlineStartX, currentX);
				currentIndex += run.length;
				if (reachedHorizontalEnd) {
					break;
				}
			}
		}

		_trimImages(_underlineQuads, _underlineLayer, underlineIndex);
		_trimImages(_textImages, _textLayer, textIndex);
		_trimImages(_underTextExtensionQuads, _underTextExtensionLayer, 0);
		_trimImages(_overTextExtensionQuads, _overTextExtensionLayer, 0);
	}

	private function _precachePasswordTextLayout(layout:TextLayout):Void {
		var lines:Array<LineBox> = layout.lineBoxes;
		if (lines.length == 0) {
			return;
		}

		for (line in lines) {
			if (!_isLineVisible(line) || line.visibleLength <= 0) {
				continue;
			}

			var runs:Array<LayoutRun> = line.runs;
			if (runs.length > 0) {
				_precacheBulletTile(line, runs[0]);
			}

			var currentX:Float = line.x + contentOffsetX;
			var currentIndex:Int = line.startIndex;
			var visibleEndIndex:Int = line.startIndex + line.visibleLength;
			var lastVisibleCharIndex:Int = visibleEndIndex - 1;
			var lineVisualEndX:Float = _getPasswordLineVisualEndX(layout, line) + contentOffsetX;
			for (run in runs) {
				var passwordGlyph:GraphaxePasswordGlyphCacheEntry = _getPasswordGlyphEntry(run);
				if (currentIndex >= visibleEndIndex) {
					break;
				}

				var runVisibleLength:Int = run.length;
				var remainingVisibleLength:Int = visibleEndIndex - currentIndex;
				if (runVisibleLength > remainingVisibleLength) {
					runVisibleLength = remainingVisibleLength;
				}

				if (runVisibleLength <= 0) {
					currentIndex += run.length;
					continue;
				}

				var passwordAdvance:Float = _getPasswordAdvance(layout, run, passwordGlyph);
				var horizontalCullPadding:Float = _getHorizontalCullPadding(run.format.__resolvedSize);
				var horizontalCullLeft:Float = -horizontalCullPadding;
				var horizontalCullRight:Float = viewportWidth + horizontalCullPadding;
				var runEndsAtLineEnd:Bool = currentIndex + runVisibleLength - 1 == lastVisibleCharIndex;
				var runEndX:Float = runEndsAtLineEnd ? lineVisualEndX : currentX + (passwordAdvance * runVisibleLength);
				if (runEndX < currentX) {
					runEndX = currentX;
				}
				if (!_isHorizontallyVisible(currentX, runEndX, horizontalCullLeft, horizontalCullRight)) {
					currentX = runEndX;
					currentIndex += run.length;
					if (currentX >= horizontalCullRight) {
						break;
					}
					continue;
				}

				var firstVisibleCharOffset:Int = 0;
				if (passwordAdvance > 0.0 && currentX < horizontalCullLeft) {
					firstVisibleCharOffset = Std.int(Math.floor((horizontalCullLeft - currentX) / passwordAdvance));
					if (firstVisibleCharOffset < 0) {
						firstVisibleCharOffset = 0;
					}
					if (firstVisibleCharOffset > runVisibleLength) {
						firstVisibleCharOffset = runVisibleLength;
					}
				}

				currentX += passwordAdvance * firstVisibleCharOffset;
				var reachedHorizontalEnd:Bool = false;
				for (localCharIndex in firstVisibleCharOffset...runVisibleLength) {
					var globalCharIndex:Int = currentIndex + localCharIndex;
					var nextX:Float = globalCharIndex == lastVisibleCharIndex ? lineVisualEndX : currentX + passwordAdvance;
					if (nextX < currentX) {
						nextX = currentX;
					}
					if (!_isHorizontallyVisible(currentX, nextX, horizontalCullLeft, horizontalCullRight)) {
						currentX = nextX;
						if (currentX >= horizontalCullRight) {
							reachedHorizontalEnd = true;
							break;
						}
						continue;
					}

					if (passwordGlyph != null && passwordGlyph.glyph != null) {
						var shapingSettings = run.source != null ? run.source.shapingSettings : null;
						var baselineX:Float = currentX + passwordGlyph.xOffset;
						_getGlyphTileInfoForPosition(run.format.__font, passwordGlyph.glyph, run.format.__resolvedSize, baselineX, shapingSettings);
					}

					currentX = nextX;
				}

				currentIndex += run.length;
				if (reachedHorizontalEnd) {
					break;
				}
			}
		}
	}

	private function _getPasswordLineVisualEndX(layout:TextLayout, line:LineBox):Float {
		if (layout == null || line == null || line.visibleLength <= 0) {
			return line != null ? line.x : 0.0;
		}

		var currentX:Float = line.x;
		var currentIndex:Int = line.startIndex;
		var visibleEndIndex:Int = line.startIndex + line.visibleLength;
		for (run in line.runs) {
			if (currentIndex >= visibleEndIndex) {
				break;
			}

			var runVisibleLength:Int = run.length;
			var remainingVisibleLength:Int = visibleEndIndex - currentIndex;
			if (runVisibleLength > remainingVisibleLength) {
				runVisibleLength = remainingVisibleLength;
			}

			if (runVisibleLength <= 0) {
				currentIndex += run.length;
				continue;
			}

			var passwordGlyph:GraphaxePasswordGlyphCacheEntry = _getPasswordGlyphEntry(run);
			var passwordAdvance:Float = _getPasswordAdvance(layout, run, passwordGlyph);
			currentX += passwordAdvance * runVisibleLength;
			currentIndex += run.length;
		}

		return currentX;
	}

	private function _getTextureForTile(tileset:TextTileset, tileIndex:Int):Null<Texture> {
		if (tileset == null || tileset.bitmapData == null) {
			return null;
		}

		var atlasRevision:Int = Std.isOfType(tileset, FontAtlas.AtlasObject) ? cast(tileset, FontAtlas.AtlasObject).revision : -1;
		var entry:GraphaxeTilesetTextureCacheEntry = _tilesetTextures.get(tileset);
		if (entry == null) {
			entry = _sharedTilesetTextures.get(tileset);
			if (entry == null) {
				var atlasObject:FontAtlas.AtlasObject = Std.isOfType(tileset, FontAtlas.AtlasObject) ? cast tileset : null;
				var tree = atlasObject != null ? atlasObject.textureTree : null;
				var treeLease:TextureTreeLease = null;
				var baseTexture:Texture;
				if (tree != null) {
					tree.validateBitmapUpdates();
					var bitmap = tileset.bitmapData;
					if (bitmap.width + tree.options.padding*2 > tree.options.pageWidth
						|| bitmap.height + tree.options.padding*2 > tree.options.pageHeight)
						throw new gx.errors.ArgumentError("Glyph page does not fit the configured TextureTree; choose larger managed pages.");
					var id:String;
					do { id = "__gx/glyph-page/" + _nextTreeGlyphPageId++; } while (tree.hasTexture(id));
					tree.addBitmapData(id, bitmap);
					treeLease = tree.retain(id);
					baseTexture = treeLease.texture;
				} else {
					baseTexture = Texture.fromBitmapData(tileset.bitmapData, false, false, 1.0);
					_independentPagePacks++;
				}
				if (atlasObject != null && tree == null) {
					if (atlasObject.arrayFamily != null && atlasObject.arrayLayer >= 0) {
						baseTexture.assignArrayFamily(atlasObject.arrayFamily, atlasObject.arrayLayer);
					}
				}
				// Only our independent cache backing opts in. An explicitly supplied glyph
				// tree retains the user's batching/lease contract, including mixed assets.
				if (tree == null) baseTexture.data.allowFamilyPlacement=true;
				entry = new GraphaxeTilesetTextureCacheEntry(tileset.bitmapData, atlasRevision, baseTexture,
					atlasObject, treeLease);
				_sharedTilesetTextures.set(tileset, entry);
				if (entry.treeEntry != null) {
					_treePagePacks++;
					var cachedEntry = entry;
					entry.onTreeChange = function(event) {
						if (cachedEntry.references == 0 && cachedEntry.treeEntry != null &&
							(!cachedEntry.treeEntry.available || (event.entry == cachedEntry.treeEntry &&
						 event.changeType == gx.textures.TextureResourceChangeType.ENTRY_REMOVED))) retireIdlePage(tileset,cachedEntry);
					};
					tree.addEventListener(TextureTreeEvent.CHANGE,entry.onTreeChange);
				}
			} else if (entry.references == 0) {
				removeIdlePage(entry); entry.reacquire();
				if (entry.treeEntry != null) _treePageReuses++; else _independentPageReuses++;
			}
			entry.references++;
			_tilesetTextures.set(tileset, entry);
		}
		if (entry.bitmapData != tileset.bitmapData || entry.revision != atlasRevision) {
			_refreshTextureCacheEntry(entry, tileset.bitmapData, atlasRevision);
		}

		var cachedTexture:Texture = entry.subTextures.get(tileIndex);
		if (cachedTexture != null) {
			return cachedTexture;
		}

		var rect = tileset.getRect(tileIndex);
		if (rect == null) {
			if (tileIndex == 0) {
				rect = new Rectangle(0, 0, tileset.bitmapData.width, tileset.bitmapData.height);
			} else {
				return null;
			}
		}

		var texture:Texture = Texture.fromTexture(entry.baseTexture, new Rectangle(rect.x, rect.y, rect.width, rect.height));
		entry.subTextures.set(tileIndex, texture);
		return texture;
	}

	private static function _releaseTilesetTexture(tileset:TextTileset, entry:GraphaxeTilesetTextureCacheEntry):Void {
		if (entry == null) return;
		entry.references--;
		if (entry.references == 0) {
			if ((entry.treeEntry == null || entry.treeEntry.available) && entry.atlas != null && !entry.atlas.isRetired && _maxIdleBytes > 0) {
				entry.makeIdle(); _idlePages.push({tileset:tileset,entry:entry});
				_idleBytes += entry.idleByteSize; trimIdlePages();
			} else { _sharedTilesetTextures.remove(tileset); entry.dispose(); }
		}
	}

	private function _refreshTextureCacheEntry(entry:GraphaxeTilesetTextureCacheEntry, bitmapData:BitmapData, revision:Int):Void {
		if (entry == null || entry.baseTexture == null || entry.baseTexture.data == null || bitmapData == null) {
			return;
		}
		if (entry.treeEntry != null) {
			var dirty = entry.bitmapData == bitmapData && entry.atlas != null ? entry.atlas.dirtyPixelsSince(entry.revision) : null;
			if (dirty == null) dirty = bitmapData.rect;
			entry.treeEntry.tree.updateBitmapDataRegion(entry.treeEntry.id, bitmapData,dirty);
			_treePageUpdates++; _treeUpdatedPixels += dirty.width * dirty.height;
			entry.bitmapData = bitmapData;
			entry.revision = revision;
			return;
		}

		// Independent font pages use the same pixel-update journal as managed atlas pages.
		// Preserve storage and array membership when a tracked patch changes only pixels.
		var data = entry.baseTexture.data;
		var dirty = entry.bitmapData == bitmapData && entry.atlas != null ? entry.atlas.dirtyPixelsSince(entry.revision) : null;
		if (dirty != null && data.width == bitmapData.width && data.height == bitmapData.height
			&& data.premultipliedAlpha == bitmapData.premultipliedAlpha) {
			data.__updatePixelRegion(Std.int(dirty.x),Std.int(dirty.y),Std.int(dirty.width),Std.int(dirty.height),bitmapData.getPixels(dirty));
		} else {
			data.__replacePixels(bitmapData.width, bitmapData.height, bitmapData.getPixels(bitmapData.rect), bitmapData.premultipliedAlpha);
		}
		if (entry.baseTexture.region != null) {
			entry.baseTexture.region.setTo(0.0, 0.0, bitmapData.width, bitmapData.height);
		}
		entry.bitmapData = bitmapData;
		entry.revision = revision;
	}
}


