package gx.display;

import gx.errors.ArgumentError;
import gx.errors.LookupError;
import gx.errors.StateError;
import gx.events.EnterFrameEvent;
import gx.events.Event;
import gx.math.Matrix;
import gx.math.Point;
import gx.math.Rectangle;
import gx.rendering._internal.FloatPointer;
import gx.rendering.BatchEndReason;
import gx.rendering.BatchProcessor;
import gx.rendering.BatchTextureInfo;
import gx.rendering.Projection3D;
import gx.rendering.RenderContext;
import gx.rendering.SamplerState;
import gx.rendering.TextureBatchMode;
import gx.rendering.IndexData;
import gx.rendering.VertexData;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureData;
import gx.textures.TextureSmoothing;
import gx.textures.Tileset;
import gx.display.TileMapLayer.TileAnimatedCell;
import gx.display.TileMapLayer.TileMapChunk;
import gx.display.TileMapLayer.TileRenderPacket;

/**
 * Chunked multi-layer tilemap renderer with picking, parallax, and per-tile transforms.
 */
class TileMap extends DisplayObject
{
	private static var DEFAULT_SAMPLER_STATE:SamplerState = new SamplerState();
	private static inline var EDGE_INSET_EPSILON:Float = 0.0001;

	private static inline function getDefaultSamplerState():SamplerState
	{
		if (DEFAULT_SAMPLER_STATE.smoothing != TextureSmoothing.defaultTextureSmoothing)
		{
			DEFAULT_SAMPLER_STATE.smoothing = TextureSmoothing.defaultTextureSmoothing;
		}

		return DEFAULT_SAMPLER_STATE;
	}

	/** Number of tiles per chunk vertically. */
	public var chunkHeight(default, null):Int;
	/** Number of tiles per chunk horizontally. */
	public var chunkWidth(default, null):Int;
	/** Number of layers currently attached to the map. */
	public var numLayers(get, never):Int;
	/** Whether layer translations snap to whole pixels before rendering and picking. */
	public var pixelSnapping(get, set):Bool;
	/**
	 * Controls how this tilemap submits tile packets.
	 *
	 * Defaults to {@link TileMapRenderMode.AUTO}: the tiles share draws with one another and with the
	 * display objects round them, unless more are in view than one draw holds.
	 */
	public var renderMode(get, set):TileMapRenderMode;
	/** Global horizontal scroll offset applied to layers through parallax. */
	public var scrollX(get, set):Float;
	/** Global vertical scroll offset applied to layers through parallax. */
	public var scrollY(get, set):Float;
	/** Height of one tile in local coordinates. */
	public var tileHeight(default, null):Int;
	/** Texture smoothing applied when sampling tile textures. */
	public var textureSmoothing(get, set):TextureSmoothing;
	/** Optional inward UV inset, in source texels, applied only to subtexture tiles. */
	public var subTextureInset(get, set):Float;
	/** Width of one tile in local coordinates. */
	public var tileWidth(default, null):Int;

	private var boundsDirty:Bool = true;
	private var boundsHelper:Rectangle;
	private var buildGroups:Array<TilePacketBuildGroup>;
	private var cachedBounds:Rectangle;
	private var hitTestPoint:Point;
	private var inverseHelper:Matrix;
	private var layerLookup:Map<String, TileMapLayer>;
	private var layers:Array<TileMapLayer>;
	private var pickHelper:TileMapHit;
	private var projectedBoundsScratch:Rectangle;
	private var registeredViews:Array<TileMapView>;
	private var samplerStateOverride:SamplerState;
	private var tilePointHelper:Point;
	private var tempPoints:Array<Point>;
	private var tempRect:Rectangle;
	private var transformHelper:Matrix;
	private var visibilityEpoch:Int = 0;
	private var visibilityEpochEvent:EnterFrameEvent;
	private var visibleAnimatedChunksLastRender:Bool = false;
	private var _pixelSnapping:Bool = false;
	private var _renderMode:TileMapRenderMode = TileMapRenderMode.AUTO;
	private var minChunkX:Int = 0;
	private var minChunkY:Int = 0;
	private var maxChunkX:Int = 0;
	private var maxChunkY:Int = 0;
	private var _subTextureInset:Float = 0.0;

	/**
	 * Creates a tilemap.
	 *
	 * @param tileWidth Width of one tile in local coordinates.
	 * @param tileHeight Height of one tile in local coordinates.
	 * @param chunkWidth Number of tiles per chunk horizontally.
	 * @param chunkHeight Number of tiles per chunk vertically.
	 * @throws ArgumentError If tile or chunk dimensions are not positive.
	 */
	public function new(tileWidth:Int, tileHeight:Int, chunkWidth:Int = 32, chunkHeight:Int = 32)
	{
		super();

		if (tileWidth <= 0 || tileHeight <= 0) throw new ArgumentError("Tile dimensions must be positive.");
		if (chunkWidth <= 0 || chunkHeight <= 0) throw new ArgumentError("Chunk dimensions must be positive.");

		this.tileWidth = tileWidth;
		this.tileHeight = tileHeight;
		this.chunkWidth = chunkWidth;
		this.chunkHeight = chunkHeight;
		_renderKind = DisplayObject.KIND_TILE_MAP;

		layers = [];
		layerLookup = new Map();
		registeredViews = [];
		buildGroups = [];
		cachedBounds = new Rectangle();
		boundsHelper = new Rectangle();
		projectedBoundsScratch = new Rectangle();
		tempRect = new Rectangle();
		transformHelper = new Matrix();
		inverseHelper = new Matrix();
		hitTestPoint = new Point();
		pickHelper = new TileMapHit();
		tilePointHelper = new Point();
		tempPoints = [new Point(), new Point(), new Point(), new Point()];

		addEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
		addEventListener(Event.ENTER_FRAME, onEnterFrame);
		addEventListener(Event.REMOVED_FROM_STAGE, onRemovedFromStage);
	}

	/**
	 * Creates a view that renders a subset of layers from this tilemap.
	 *
	 * @param firstLayerIndex First visible layer index.
	 * @param lastLayerIndex Last visible layer index, or `-1` for the final layer.
	 * @param renderMode Optional render-mode override for the created view. Use `AUTO` to inherit this
	 * tilemap's effective behavior.
	 * @return Newly created tilemap view.
	 */
	public function createView(firstLayerIndex:Int = 0, lastLayerIndex:Int = -1, renderMode:TileMapRenderMode = TileMapRenderMode.AUTO):TileMapView
	{
		var view = new TileMapView(this, firstLayerIndex, lastLayerIndex, renderMode);
		if (registeredViews.indexOf(view) == -1)
		{
			registeredViews.push(view);
		}
		return view;
	}

	/** Disposes layers and detaches any registered tilemap views. */
	public override function dispose():Void
	{
		removeEventListener(Event.ADDED_TO_STAGE, onAddedToStage);
		removeEventListener(Event.ENTER_FRAME, onEnterFrame);
		removeEventListener(Event.REMOVED_FROM_STAGE, onRemovedFromStage);
		clearVisibleStreamBindings();

		for (view in registeredViews.copy())
		{
			if (view != null) view.__detachSource();
		}
		registeredViews.resize(0);

		for (layer in layers)
		{
			if (layer != null) layer.dispose();
		}

		layers = [];
		layerLookup = new Map();
		buildGroups.resize(0);
		super.dispose();
	}

	/**
	 * Adds a layer to the tilemap.
	 *
	 * @param name Unique layer name.
	 * @param tileset Tileset used by the layer.
	 * @return Newly created layer.
	 * @throws ArgumentError If the name is empty or the tileset is null.
	 * @throws LookupError If a layer with the same name already exists.
	 */
	public function addLayer(name:String, tileset:Tileset):TileMapLayer
	{
		if (name == null || name.length == 0) throw new ArgumentError("Layer name must not be empty.");
		if (tileset == null) throw new ArgumentError("Tileset must not be null.");
		if (layerLookup.exists(name)) throw new LookupError("A TileMap layer named '" + name + "' already exists.");

		var layer = new TileMapLayer(this, name, tileset);
		layers.push(layer);
		layerLookup.set(name, layer);
		__onLayerTilesChanged();
		return layer;
	}

	/**
	 * Returns a layer by name.
	 *
	 * @param name Layer name.
	 * @return Matching layer, or `null`.
	 */
	public function getLayer(name:String):TileMapLayer
	{
		return layerLookup.get(name);
	}

	/**
	 * Returns a layer by index.
	 *
	 * @param index Layer index.
	 * @return Matching layer, or `null`.
	 */
	public function getLayerAt(index:Int):TileMapLayer
	{
		return index >= 0 && index < layers.length ? layers[index] : null;
	}

	/**
	 * Removes a layer by instance.
	 *
	 * @param layer Layer to remove.
	 */
	public function removeLayer(layer:TileMapLayer):Void
	{
		if (layer == null) return;
		removeLayerAt(layers.indexOf(layer));
	}

	/**
	 * Removes a layer by index.
	 *
	 * @param index Layer index to remove.
	 */
	public function removeLayerAt(index:Int):Void
	{
		if (index < 0 || index >= layers.length) return;

		var layer = layers[index];
		layers.splice(index, 1);
		if (layerLookup.get(layer.name) == layer)
		{
			layerLookup.remove(layer.name);
		}

		__onLayerTilesChanged();
	}

	/**
	 * Returns the topmost tile id under a global point, optionally constrained to one layer.
	 *
	 * @param globalX Global x-coordinate.
	 * @param globalY Global y-coordinate.
	 * @param layer Optional layer to query directly.
	 * @return Tile identifier, or `-1`.
	 */
	public function getTileAtGlobal(globalX:Float, globalY:Float, ?layer:TileMapLayer):Int
	{
		globalToLocal(globalX, globalY, hitTestPoint);
		return getTileAtLocal(hitTestPoint.x, hitTestPoint.y, layer);
	}

	/**
	 * Returns the topmost tile id under a local point, optionally constrained to one layer.
	 *
	 * @param localX Local x-coordinate.
	 * @param localY Local y-coordinate.
	 * @param layer Optional layer to query directly.
	 * @return Tile identifier, or `-1`.
	 */
	public function getTileAtLocal(localX:Float, localY:Float, ?layer:TileMapLayer):Int
	{
		if (layer == null)
		{
			var hit = pickTileAtLocal(localX, localY, pickHelper);
			return hit != null ? hit.tileId : -1;
		}

		localToTile(localX, localY, layer, true, tilePointHelper);
		return layer.getTile(Std.int(tilePointHelper.x), Std.int(tilePointHelper.y));
	}

	/**
	 * Returns bounds for a tile cell.
	 *
	 * @param tileX Tile x-coordinate.
	 * @param tileY Tile y-coordinate.
	 * @param layer Optional layer whose offset and parallax should be applied.
	 * @param out Optional rectangle to reuse.
	 * @return Tile bounds in local coordinates.
	 */
	public function getTileBounds(tileX:Int, tileY:Int, ?layer:TileMapLayer, ?out:Rectangle):Rectangle
	{
		if (out == null) out = new Rectangle();
		var resolvedLayer = validateLayer(layer);
		var translationX = resolveLayerTranslationX(resolvedLayer);
		var translationY = resolveLayerTranslationY(resolvedLayer);
		return out.setTo(tileX * tileWidth + translationX, tileY * tileHeight + translationY, tileWidth, tileHeight);
	}

	/**
	 * Converts a global point into tile coordinates.
	 *
	 * @param globalX Global x-coordinate.
	 * @param globalY Global y-coordinate.
	 * @param layer Optional layer whose offset and parallax should be applied.
	 * @param snap If `true`, floors to integer tile coordinates.
	 * @param out Optional point to reuse.
	 * @return Tile coordinates.
	 */
	public function globalToTile(globalX:Float, globalY:Float, ?layer:TileMapLayer, snap:Bool = true, ?out:Point):Point
	{
		if (out == null) out = new Point();
		globalToLocal(globalX, globalY, hitTestPoint);
		return localToTile(hitTestPoint.x, hitTestPoint.y, layer, snap, out);
	}

	/**
	 * Converts a local point into tile coordinates.
	 *
	 * @param localX Local x-coordinate.
	 * @param localY Local y-coordinate.
	 * @param layer Optional layer whose offset and parallax should be applied.
	 * @param snap If `true`, floors to integer tile coordinates.
	 * @param out Optional point to reuse.
	 * @return Tile coordinates.
	 */
	public function localToTile(localX:Float, localY:Float, ?layer:TileMapLayer, snap:Bool = true, ?out:Point):Point
	{
		if (out == null) out = new Point();
		var resolvedLayer = validateLayer(layer);
		var translatedX = localX - resolveLayerTranslationX(resolvedLayer);
		var translatedY = localY - resolveLayerTranslationY(resolvedLayer);
		var tileX = translatedX / tileWidth;
		var tileY = translatedY / tileHeight;
		if (snap)
		{
			tileX = Math.floor(tileX);
			tileY = Math.floor(tileY);
		}
		return out.setTo(tileX, tileY);
	}

	/**
	 * Picks the topmost tile hit under a global point.
	 *
	 * @param globalX Global x-coordinate.
	 * @param globalY Global y-coordinate.
	 * @param out Optional hit object to reuse.
	 * @return Hit data, or `null`.
	 */
	public function pickTileAtGlobal(globalX:Float, globalY:Float, ?out:TileMapHit):TileMapHit
	{
		globalToLocal(globalX, globalY, hitTestPoint);
		return pickTileAtLocal(hitTestPoint.x, hitTestPoint.y, out);
	}

	/**
	 * Picks the topmost tile hit under a local point.
	 *
	 * @param localX Local x-coordinate.
	 * @param localY Local y-coordinate.
	 * @param out Optional hit object to reuse.
	 * @return Hit data, or `null`.
	 */
	public function pickTileAtLocal(localX:Float, localY:Float, ?out:TileMapHit):TileMapHit
	{
		if (out == null) out = new TileMapHit();
		else out.reset();

		var index = layers.length - 1;
		while (index >= 0)
		{
			var layer = layers[index];
			if (layer != null && layer.visible && layer.alpha > 0.0)
			{
				localToTile(localX, localY, layer, true, tilePointHelper);
				var tileX = Std.int(tilePointHelper.x);
				var tileY = Std.int(tilePointHelper.y);
				var tileId = layer.getTile(tileX, tileY);
				if (tileId >= 0)
				{
					return out.setTo(layer, tileX, tileY, tileId);
				}
			}
			index--;
		}

		return null;
	}

	/**
	 * Converts tile coordinates into a global point.
	 *
	 * @param tileX Tile x-coordinate.
	 * @param tileY Tile y-coordinate.
	 * @param layer Optional layer whose offset and parallax should be applied.
	 * @param out Optional point to reuse.
	 * @return Global point.
	 */
	public function tileToGlobal(tileX:Float, tileY:Float, ?layer:TileMapLayer, ?out:Point):Point
	{
		tileToLocal(tileX, tileY, layer, hitTestPoint);
		return localToGlobal(hitTestPoint.x, hitTestPoint.y, out);
	}

	/**
	 * Converts tile coordinates into a local point.
	 *
	 * @param tileX Tile x-coordinate.
	 * @param tileY Tile y-coordinate.
	 * @param layer Optional layer whose offset and parallax should be applied.
	 * @param out Optional point to reuse.
	 * @return Local point.
	 */
	public function tileToLocal(tileX:Float, tileY:Float, ?layer:TileMapLayer, ?out:Point):Point
	{
		if (out == null) out = new Point();
		var resolvedLayer = validateLayer(layer);
		return out.setTo(tileX * tileWidth + resolveLayerTranslationX(resolvedLayer), tileY * tileHeight + resolveLayerTranslationY(resolvedLayer));
	}

	public override function getLocalBounds(?out:Rectangle):Rectangle
	{
		if (out == null) out = new Rectangle();
		return out.copyFrom(getTileMapBounds());
	}

	public override function getLocalBoundsHeight():Float
	{
		return getTileMapBounds().height;
	}

	public override function getLocalBoundsWidth():Float
	{
		return getTileMapBounds().width;
	}

	/**
	 * Performs a bounds-based stage-space hit test against the tilemap.
	 *
	 * @param stageX Stage x-coordinate.
	 * @param stageY Stage y-coordinate.
	 * @return The tilemap when the point lies inside measured bounds, otherwise `null`.
	 */
	public override function hitTest(stageX:Float, stageY:Float):DisplayObject
	{
		if (!visible || !interactive) return null;
		var local = globalToLocal(stageX, stageY, hitTestPoint);
		return getTileMapBounds().contains(local.x, local.y) ? this : null;
	}

	private function get_numLayers():Int
	{
		return layers.length;
	}

	private function get_pixelSnapping():Bool
	{
		return _pixelSnapping;
	}

	private function get_renderMode():TileMapRenderMode
	{
		return _renderMode;
	}

	private function set_pixelSnapping(value:Bool):Bool
	{
		if (_pixelSnapping == value) return value;
		_pixelSnapping = value;
		boundsDirty = true;
		invalidateRenderState();
		notifyViewsChanged(true);
		return value;
	}

	private function set_renderMode(value:TileMapRenderMode):TileMapRenderMode
	{
		var resolved = value != null ? value : TileMapRenderMode.AUTO;
		if (_renderMode == resolved) return resolved;
		_renderMode = resolved;
		invalidateRenderState();
		notifyViewsChanged(false);
		return resolved;
	}

	private function get_scrollX():Float
	{
		return _scrollX;
	}

	private function set_scrollX(value:Float):Float
	{
		if (_scrollX == value) return value;
		_scrollX = value;
		boundsDirty = true;
		invalidateRenderState();
		notifyViewsChanged(true);
		return value;
	}

	private function get_scrollY():Float
	{
		return _scrollY;
	}

	private function set_scrollY(value:Float):Float
	{
		if (_scrollY == value) return value;
		_scrollY = value;
		boundsDirty = true;
		invalidateRenderState();
		notifyViewsChanged(true);
		return value;
	}

	private function get_textureSmoothing():TextureSmoothing
	{
		return getActiveSamplerState().smoothing;
	}

	private function set_textureSmoothing(value:TextureSmoothing):TextureSmoothing
	{
		var resolved = TextureSmoothing.resolve(value);
		if (samplerStateOverride == null)
		{
			samplerStateOverride = new SamplerState();
		}
		if (samplerStateOverride.smoothing == resolved) return resolved;
		samplerStateOverride.smoothing = resolved;
		invalidateRenderState();
		notifyViewsChanged(false);
		return resolved;
	}

	private function get_subTextureInset():Float
	{
		return _subTextureInset;
	}

	private function set_subTextureInset(value:Float):Float
	{
		var resolved = value > 0.0 ? value : 0.0;
		if (_subTextureInset == resolved) return resolved;
		_subTextureInset = resolved;
		invalidateRenderState();
		notifyViewsChanged(false);
		return resolved;
	}

	@:dox(hide)
	@:allow(gx.rendering.Painter)
	private function __render(context:RenderContext, world:Matrix, worldAlpha:Float, viewportRect:Rectangle, ?projection:Projection3D):Void
	{
		visibleAnimatedChunksLastRender = renderLayers(null, _renderMode, context, world, worldAlpha, viewportRect, 0, layers.length - 1, projection);
	}

	@:dox(hide)
	@:allow(gx.rendering.Painter)
	private function __enqueue(processor:BatchProcessor, context:RenderContext, world:Matrix, worldAlpha:Float, viewportRect:Rectangle, ?projection:Projection3D):Void
	{
		visibleAnimatedChunksLastRender = renderLayers(processor, _renderMode, context, world, worldAlpha, viewportRect, 0, layers.length - 1, projection);
	}

	@:allow(gx.display.TileMapLayer)
	private function __onLayerTilesChanged():Void
	{
		boundsDirty = true;
		invalidateRenderState();
		notifyViewsChanged(true);
	}

	@:allow(gx.display.TileMapLayer)
	private function __onLayerVisualChanged(boundsChanged:Bool):Void
	{
		if (boundsChanged) boundsDirty = true;
		invalidateRenderState();
		notifyViewsChanged(boundsChanged);
	}

	/** The `tileListing` each tile id was last listed in: a chunk lists each of its tiles' textures once. */
	private var listedTiles:Array<Int> = [];
	private var tileListing:Int = 0;
	/** The same for `TileMapChunk.usedTiles`. */
	private var notedTiles:Array<Int> = [];
	private var _scrollX:Float = 0.0;
	private var _scrollY:Float = 0.0;

	private function onEnterFrame(event:Event):Void
	{
		__prepareVisibilityFrame(cast event);
		if (visibleAnimatedChunksLastRender)
		{
			invalidateRenderState();
		}
	}

	private function onAddedToStage(event:Event):Void
	{
		visibilityEpochEvent = null;
	}

	private function onRemovedFromStage(event:Event):Void
	{
		visibilityEpochEvent = null;
		if (registeredViews.length == 0)
		{
			clearVisibleStreamBindings();
		}
	}

	@:allow(gx.display.TileMapView)
	private function __registerView(view:TileMapView):Void
	{
		if (registeredViews.indexOf(view) == -1)
		{
			registeredViews.push(view);
		}
	}

	@:allow(gx.display.TileMapView)
	private function __unregisterView(view:TileMapView):Void
	{
		registeredViews.remove(view);
		if (stage == null && registeredViews.length == 0)
		{
			clearVisibleStreamBindings();
		}
	}

	@:allow(gx.display.TileMapView)
	private function __prepareVisibilityFrame(event:EnterFrameEvent):Void
	{
		if (event == null || visibilityEpochEvent == event) return;
		visibilityEpochEvent = event;
		visibilityEpoch++;
		for (layer in layers)
		{
			if (layer != null) layer.__advanceStreamVisibilityEpoch(visibilityEpoch);
		}
	}

	@:allow(gx.display.TileMapView)
	private function __renderView(processor:BatchProcessor, mode:TileMapRenderMode, context:RenderContext, world:Matrix, worldAlpha:Float,
			viewportRect:Rectangle, firstLayerIndex:Int, lastLayerIndex:Int, ?projection:Projection3D):Bool
	{
		return renderLayers(processor, mode != TileMapRenderMode.AUTO ? mode : _renderMode, context, world, worldAlpha, viewportRect, firstLayerIndex,
			lastLayerIndex, projection);
	}

	@:allow(gx.display.TileMapView)
	private function __measureBoundsForView(firstLayerIndex:Int, lastLayerIndex:Int, out:Rectangle):Rectangle
	{
		return measureBoundsForRange(firstLayerIndex, lastLayerIndex, out);
	}

	private function notifyViewsChanged(boundsChanged:Bool):Void
	{
		for (view in registeredViews)
		{
			view.__onSourceChanged(boundsChanged);
		}
	}

	private function clearVisibleStreamBindings():Void
	{
		for (layer in layers)
		{
			if (layer != null) layer.__clearVisibleStreamBindings();
		}
	}

	private function getTileMapBounds():Rectangle
	{
		if (!boundsDirty) return cachedBounds;
		measureBoundsForRange(0, layers.length - 1, cachedBounds);
		boundsDirty = false;
		return cachedBounds;
	}

	/** Draws the layers through `processor` if `mode` has them share draws, and by themselves if not: it only counts them then. */
	private function renderLayers(processor:BatchProcessor, mode:TileMapRenderMode, context:RenderContext, world:Matrix, worldAlpha:Float,
			viewportRect:Rectangle, firstLayerIndex:Int, lastLayerIndex:Int, ?projection:Projection3D):Bool
	{
		if (worldAlpha <= 0.0 || layers.length == 0) return false;
		var renderBlendMode = __getRenderBlendMode();

		var resolvedFirst = resolveFirstLayerIndex(firstLayerIndex);
		var resolvedLast = resolveLastLayerIndex(lastLayerIndex);
		if (resolvedFirst > resolvedLast) return false;

		var visibleRect = computeVisibleLocalRect(world, viewportRect, tempRect, resolvedFirst, resolvedLast, projection);
		if (visibleRect.width <= 0.0 || visibleRect.height <= 0.0) return false;
		var shared = processor != null
			&& (mode == TileMapRenderMode.SHARED || mode != TileMapRenderMode.DIRECT && fitsOneDraw(visibleRect, resolvedFirst, resolvedLast));
		var drewItself = false;
		var timeSeconds = haxe.Timer.stamp();
		var visibleAnimatedChunks = false;
		var preferArrayFamilies = context.supportsTextureArrays();

		for (layerIndex in resolvedFirst...resolvedLast + 1)
		{
			var layer = layers[layerIndex];
			if (layer == null || !layer.visible || layer.alpha <= 0.0 || layer.tileset == null) continue;

			layer.__followTextures();
			layer.__followTileset();
			var layerTranslationX = resolveLayerTranslationX(layer);
			var layerTranslationY = resolveLayerTranslationY(layer);
			findChunksInView(visibleRect, layerTranslationX, layerTranslationY);
			var layerAlpha = worldAlpha * layer.alpha;
			if (layerAlpha <= 0.0) continue;

			appendTranslation(world, layerTranslationX, layerTranslationY, transformHelper);

			var layerTint = layer.tint;
			var tintRed = ((layerTint >> 16) & 0xFF) / 255.0;
			var tintGreen = ((layerTint >> 8) & 0xFF) / 255.0;
			var tintBlue = (layerTint & 0xFF) / 255.0;

			for (chunkY in minChunkY...maxChunkY + 1)
			{
				for (chunkX in minChunkX...maxChunkX + 1)
				{
					var chunk = layer.getChunk(chunkX, chunkY);
					if (chunk == null || chunk.nonEmptyCount <= 0) continue;

					if (chunk.dirty || chunk.prefersArrayPacking != preferArrayFamilies || chunkNeedsAnimationRefresh(layer, chunk, timeSeconds))
					{
						rebuildChunk(layer, chunk, timeSeconds, preferArrayFamilies);
					}

					layer.__markChunkStreamBindingsVisible(chunk, visibilityEpoch);
					if (chunk.packetCount == 0) continue;
					if (chunk.animatedCells.length > 0) visibleAnimatedChunks = true;

					for (packetIndex in 0...chunk.packetCount)
					{
						var packet = chunk.packets[packetIndex];
						if (projection != null) transformPacketProjected(packet, transformHelper, layerAlpha, tintRed, tintGreen, tintBlue, projection);
						else transformPacket(packet, transformHelper, layerAlpha, tintRed, tintGreen, tintBlue);
						if (shared)
						{
							processor.addRawBatch(packet.transformedVertices, packet.vertexCount, packet.indices, packet.indexCount, renderBlendMode, packet.textureInfo,
								packet.quadCount, true, context, packet.samplerState, layer.shaderMaterial);
						}
						else
						{
							if (!drewItself && processor != null) processor.finish(context, BatchEndReason.TILE_MAP);
							drewItself = true;
							context.drawMeshBatch(packet.transformedVertices, packet.vertexCount, packet.indices, packet.indexCount, renderBlendMode, packet.textureInfo,
								packet.quadCount, true, packet.samplerState, layer.shaderMaterial);
							if (processor != null) processor.noteDirectDraw(BatchEndReason.TILE_MAP, renderBlendMode, packet.quadCount, packet.vertexCount,
								packet.indexCount, packet.textureInfo);
						}
					}
				}
			}
		}

		return visibleAnimatedChunks;
	}

	/** Whether one draw holds every tile of the chunks in view. */
	private function fitsOneDraw(visibleRect:Rectangle, firstLayerIndex:Int, lastLayerIndex:Int):Bool
	{
		var tiles = 0;
		for (layerIndex in firstLayerIndex...lastLayerIndex + 1)
		{
			var layer = layers[layerIndex];
			if (layer == null || !layer.visible || layer.alpha <= 0.0 || layer.tileset == null) continue;

			findChunksInView(visibleRect, resolveLayerTranslationX(layer), resolveLayerTranslationY(layer));
			for (chunkY in minChunkY...maxChunkY + 1)
			{
				for (chunkX in minChunkX...maxChunkX + 1)
				{
					var chunk = layer.getChunk(chunkX, chunkY);
					if (chunk != null) tiles += chunk.nonEmptyCount;
					if (tiles > IndexData.MAX_QUADS) return false;
				}
			}
		}
		return true;
	}

	/** Sets `minChunkX` to `maxChunkY` to the chunks that a layer moved by this much has in `visibleRect`. */
	private function findChunksInView(visibleRect:Rectangle, layerTranslationX:Float, layerTranslationY:Float):Void
	{
		var left = visibleRect.x - layerTranslationX, top = visibleRect.y - layerTranslationY;
		minChunkX = floorDivFloat(left, chunkWidth * tileWidth);
		minChunkY = floorDivFloat(top, chunkHeight * tileHeight);
		maxChunkX = floorDivFloat(left + visibleRect.width - 0.0001, chunkWidth * tileWidth);
		maxChunkY = floorDivFloat(top + visibleRect.height - 0.0001, chunkHeight * tileHeight);
	}

	private function measureBoundsForRange(firstLayerIndex:Int, lastLayerIndex:Int, out:Rectangle):Rectangle
	{
		var resolvedFirst = resolveFirstLayerIndex(firstLayerIndex);
		var resolvedLast = resolveLastLayerIndex(lastLayerIndex);
		if (layers.length == 0 || resolvedFirst > resolvedLast)
		{
			return out.setTo(0.0, 0.0, 0.0, 0.0);
		}

		var hasBounds = false;
		out.setTo(0.0, 0.0, 0.0, 0.0);

		for (layerIndex in resolvedFirst...resolvedLast + 1)
		{
			var layer = layers[layerIndex];
			if (layer == null || !layer.visible || layer.alpha <= 0.0) continue;

			var layerTranslationX = resolveLayerTranslationX(layer);
			var layerTranslationY = resolveLayerTranslationY(layer);

			for (chunk in layer.chunks)
			{
				if (chunk == null || chunk.nonEmptyCount <= 0) continue;
				measureChunkBounds(chunk, boundsHelper);
				if (boundsHelper.width <= 0.0 || boundsHelper.height <= 0.0) continue;

				boundsHelper.x += layerTranslationX;
				boundsHelper.y += layerTranslationY;

				if (!hasBounds)
				{
					out.copyFrom(boundsHelper);
					hasBounds = true;
				}
				else
				{
					unionInto(out, boundsHelper);
				}
			}
		}

		if (!hasBounds) out.setTo(0.0, 0.0, 0.0, 0.0);
		return out;
	}

	private function computeVisibleLocalRect(world:Matrix, viewportRect:Rectangle, out:Rectangle, firstLayerIndex:Int, lastLayerIndex:Int,
			?projection:Projection3D):Rectangle
	{
		if (projection != null)
		{
			measureBoundsForRange(firstLayerIndex, lastLayerIndex, out);
			if (out.width <= 0.0 || out.height <= 0.0) return out;
			projection.transformRectangle(world, out, projectedBoundsScratch);
			if (!rectanglesIntersect(projectedBoundsScratch, viewportRect))
			{
				return out.setTo(0.0, 0.0, 0.0, 0.0);
			}
			return out;
		}

		if (world.b == 0.0 && world.c == 0.0 && world.a != 0.0 && world.d != 0.0)
		{
			var left = (viewportRect.x - world.tx) / world.a;
			var right = (viewportRect.right - world.tx) / world.a;
			var top = (viewportRect.y - world.ty) / world.d;
			var bottom = (viewportRect.bottom - world.ty) / world.d;
			var minX = left < right ? left : right;
			var maxX = left > right ? left : right;
			var minY = top < bottom ? top : bottom;
			var maxY = top > bottom ? top : bottom;
			return out.setTo(minX, minY, maxX - minX, maxY - minY);
		}

		inverseHelper.copyFrom(world).invert();
		var topLeft = inverseHelper.transformPoint(viewportRect.x, viewportRect.y, tempPoints[0]);
		var topRight = inverseHelper.transformPoint(viewportRect.right, viewportRect.y, tempPoints[1]);
		var bottomRight = inverseHelper.transformPoint(viewportRect.right, viewportRect.bottom, tempPoints[2]);
		var bottomLeft = inverseHelper.transformPoint(viewportRect.x, viewportRect.bottom, tempPoints[3]);

		var minX = Math.min(Math.min(topLeft.x, topRight.x), Math.min(bottomRight.x, bottomLeft.x));
		var minY = Math.min(Math.min(topLeft.y, topRight.y), Math.min(bottomRight.y, bottomLeft.y));
		var maxX = Math.max(Math.max(topLeft.x, topRight.x), Math.max(bottomRight.x, bottomLeft.x));
		var maxY = Math.max(Math.max(topLeft.y, topRight.y), Math.max(bottomRight.y, bottomLeft.y));
		return out.setTo(minX, minY, maxX - minX, maxY - minY);
	}

	private static inline function rectanglesIntersect(a:Rectangle, b:Rectangle):Bool
	{
		return a.right > b.x
			&& a.x < b.right
			&& a.bottom > b.y
			&& a.y < b.bottom;
	}

	private function chunkNeedsAnimationRefresh(layer:TileMapLayer, chunk:TileMapChunk, timeSeconds:Float):Bool
	{
		if (chunk.animatedCells.length == 0 || layer.tileset == null) return false;

		for (animatedCell in chunk.animatedCells)
		{
			var frameIndex = layer.tileset.resolveFrameIndex(animatedCell.tileId, animatedCell.animationId, timeSeconds, animatedCell.phaseOffset, animatedCell.speedScale);
			if (frameIndex != animatedCell.currentFrame)
			{
				return true;
			}
		}

		return false;
	}

	private function rebuildChunk(layer:TileMapLayer, chunk:TileMapChunk, timeSeconds:Float, preferArrayFamilies:Bool):Void
	{
		chunk.dirty = false;
		chunk.prefersArrayPacking = preferArrayFamilies;
		chunk.packetCount = 0;

		if (layer.tileset == null || chunk.nonEmptyCount <= 0)
		{
			chunk.animatedCells.resize(0);
			return;
		}

		var groups = buildGroups;
		var groupCount = 0;
		var animatedCellCount = 0;
		var cellCount = chunk.tileIds.length;
		chunk.streamBindingIndices.resize(0);
		chunk.usedTiles.resize(0);
		var movableCount = 0;
		tileListing++;
		for (cellIndex in 0...cellCount)
		{
			var tileId = chunk.tileIds[cellIndex];
			if (tileId < 0) continue;

			var overrideAnimationId = chunk.animationIds != null ? chunk.animationIds[cellIndex] : -1;
			var phaseOffset = chunk.animationPhaseOffsets != null ? chunk.animationPhaseOffsets[cellIndex] : 0.0;
			var speedScale = chunk.animationSpeedScales != null ? chunk.animationSpeedScales[cellIndex] : 1.0;
			noteUse(layer.tileset, chunk, tileId);
			if (overrideAnimationId >= 0) noteUse(layer.tileset, chunk, overrideAnimationId);
			var resolvedTileId = layer.tileset.resolveTileId(tileId, overrideAnimationId, timeSeconds, phaseOffset, speedScale);
			var texture = layer.tileset.getTexture(resolvedTileId);
			if (texture == null) continue;
			while (listedTiles.length <= resolvedTileId) listedTiles.push(0);
			if (texture.__movable && listedTiles[resolvedTileId] != tileListing)
			{
				listedTiles[resolvedTileId] = tileListing;
				chunk.textures[movableCount] = texture;
				chunk.placements[movableCount++] = texture.placementRevision;
			}
			if (texture.data == null) continue;

			var animationId = resolveAnimationId(layer.tileset, tileId, overrideAnimationId);
			if (animationId >= 0)
			{
				var frameIndex = layer.tileset.resolveFrameIndex(tileId, animationId, timeSeconds, phaseOffset, speedScale);
				animatedCellCount = recordAnimatedCell(chunk, animatedCellCount, cellIndex, tileId, animationId, phaseOffset, speedScale, frameIndex);
			}

			var streamBindingIndex = layer.tileset.__getTextureStreamBindingIndex(resolvedTileId);
			if (streamBindingIndex >= 0 && chunk.streamBindingIndices.indexOf(streamBindingIndex) == -1)
			{
				chunk.streamBindingIndices.push(streamBindingIndex);
			}

			groupCount = countGroupedQuad(groups, groupCount, texture, preferArrayFamilies);
		}

		chunk.animatedCells.resize(animatedCellCount);
		chunk.textures.resize(movableCount);
		chunk.placements.resize(movableCount);
		if (groupCount == 0) return;

		for (groupIndex in 0...groupCount)
		{
			var group = groups[groupIndex];
			group.packet = obtainPacket(chunk, groupIndex, group.textureInfo, group.samplerState, group.quadCount);
			fillCanonicalIndices(group.packet.indices, group.quadCount);
			group.writeQuadIndex = 0;
		}
		chunk.packetCount = groupCount;

		for (cellIndex in 0...cellCount)
		{
			var tileId = chunk.tileIds[cellIndex];
			if (tileId < 0) continue;

			var overrideAnimationId = chunk.animationIds != null ? chunk.animationIds[cellIndex] : -1;
			var phaseOffset = chunk.animationPhaseOffsets != null ? chunk.animationPhaseOffsets[cellIndex] : 0.0;
			var speedScale = chunk.animationSpeedScales != null ? chunk.animationSpeedScales[cellIndex] : 1.0;
			var resolvedTileId = layer.tileset.resolveTileId(tileId, overrideAnimationId, timeSeconds, phaseOffset, speedScale);
			var texture = layer.tileset.getTexture(resolvedTileId);
			if (texture == null || texture.data == null) continue;

			var group = getGroup(groups, groupCount, texture, preferArrayFamilies);
			var quadIndex = group.writeQuadIndex;
			group.writeQuadIndex = quadIndex + 1;
			writeTileQuad(group.packet, quadIndex, chunk, cellIndex, texture,
				chunk.flags != null ? chunk.flags[cellIndex] : 0,
				chunk.tints != null ? chunk.tints[cellIndex] : 0xFFFFFF,
				chunk.alphas != null ? chunk.alphas[cellIndex] : 1.0);
		}
	}

	/** Notes that a chunk shows a tile, and with it all that its animation shows. */
	private function noteUse(tileset:Tileset, chunk:TileMapChunk, tileId:Int):Void
	{
		while (notedTiles.length <= tileId) notedTiles.push(0);
		if (notedTiles[tileId] == tileListing) return;
		notedTiles[tileId] = tileListing;
		chunk.usedTiles.push(tileId);
		var frames = tileset.__getAnimationFrames(tileId);
		if (frames != null) for (frame in frames) if (frame >= 0) noteUse(tileset, chunk, frame);
	}

	private function writeTileQuad(packet:TileRenderPacket, quadIndex:Int, chunk:TileMapChunk, cellIndex:Int, texture:Texture, flags:Int, tint:Int, alpha:Float):Void
	{
		var localX = cellIndex % chunkWidth;
		var localY = Std.int(cellIndex / chunkWidth);
		var tileX = chunk.chunkX * chunkWidth + localX;
		var tileY = chunk.chunkY * chunkHeight + localY;

		var scaleX = texture.frameWidth != 0.0 ? tileWidth / texture.frameWidth : 1.0;
		var scaleY = texture.frameHeight != 0.0 ? tileHeight / texture.frameHeight : 1.0;
		var left = tileX * tileWidth - texture.frameX * scaleX;
		var top = tileY * tileHeight - texture.frameY * scaleY;
		var right = left + texture.trimmedWidth * scaleX;
		var bottom = top + texture.trimmedHeight * scaleY;

		var corner0 = 0;
		var corner1 = 1;
		var corner2 = 2;
		var corner3 = 3;
		var normalizedFlags = TileFlags.normalize(flags);

		if ((normalizedFlags & TileFlags.ROTATE_90) != 0)
		{
			corner0 = 3;
			corner1 = 0;
			corner2 = 1;
			corner3 = 2;
		}
		else if ((normalizedFlags & TileFlags.ROTATE_180) != 0)
		{
			corner0 = 2;
			corner1 = 3;
			corner2 = 0;
			corner3 = 1;
		}
		else if ((normalizedFlags & TileFlags.ROTATE_270) != 0)
		{
			corner0 = 1;
			corner1 = 2;
			corner2 = 3;
			corner3 = 0;
		}

		if ((normalizedFlags & TileFlags.FLIP_X) != 0)
		{
			var fx0 = corner0;
			var fx1 = corner1;
			var fx2 = corner2;
			var fx3 = corner3;
			corner0 = fx1;
			corner1 = fx0;
			corner2 = fx3;
			corner3 = fx2;
		}

		if ((normalizedFlags & TileFlags.FLIP_Y) != 0)
		{
			var fy0 = corner0;
			var fy1 = corner1;
			var fy2 = corner2;
			var fy3 = corner3;
			corner0 = fy3;
			corner1 = fy2;
			corner2 = fy1;
			corner3 = fy0;
		}

		var offset = quadIndex * 4 * VertexData.ELEMENTS_PER_VERTEX;
		var red = ((tint >> 16) & 0xFF) / 255.0;
		var green = ((tint >> 8) & 0xFF) / 255.0;
		var blue = (tint & 0xFF) / 255.0;
		var u1 = resolveTextureU1(texture);
		var v1 = resolveTextureV1(texture);
		var u2 = resolveTextureU2(texture);
		var v2 = resolveTextureV2(texture);

		writeQuadVertex(packet.localVertices, offset, left, top, selectU(corner0, u1, u2), selectV(corner0, v1, v2), red, green, blue, alpha);
		writeQuadVertex(packet.localVertices, offset + VertexData.ELEMENTS_PER_VERTEX, right, top, selectU(corner1, u1, u2), selectV(corner1, v1, v2), red, green, blue,
			alpha);
		writeQuadVertex(packet.localVertices, offset + VertexData.ELEMENTS_PER_VERTEX * 2, right, bottom, selectU(corner2, u1, u2), selectV(corner2, v1, v2), red, green,
			blue, alpha);
		writeQuadVertex(packet.localVertices, offset + VertexData.ELEMENTS_PER_VERTEX * 3, left, bottom, selectU(corner3, u1, u2), selectV(corner3, v1, v2), red, green,
			blue, alpha);

		var textureMode = packet.textureInfo != null ? packet.textureInfo.mode : TextureBatchMode.SINGLE;
		if (textureMode == TextureBatchMode.TEXTURE_ARRAY && packet.textureInfo.selectorData != null && texture.data != null)
		{
			var selectorOffset = quadIndex * 4;
			var layer = texture.data.arrayFamilyLayer >= 0 ? texture.data.arrayFamilyLayer : 0.0;
			packet.textureInfo.selectorData[selectorOffset] = layer;
			packet.textureInfo.selectorData[selectorOffset + 1] = layer;
			packet.textureInfo.selectorData[selectorOffset + 2] = layer;
			packet.textureInfo.selectorData[selectorOffset + 3] = layer;
		}
	}

	private function transformPacket(packet:TileRenderPacket, transform:Matrix, alpha:Float, tintRed:Float, tintGreen:Float, tintBlue:Float):Void
	{
		if (packet.vertexCount == 0) return;
		var source = new FloatPointer(packet.localVertices);
		var target = new FloatPointer(packet.transformedVertices);
		var a = transform.a, b = transform.b, c = transform.c, d = transform.d, tx = transform.tx, ty = transform.ty;
		var floatCount = packet.vertexCount * VertexData.ELEMENTS_PER_VERTEX;
		var offset = 0;

		while (offset < floatCount)
		{
			var localX = source[offset];
			var localY = source[offset + 1];
			var vertexAlpha = source[offset + 7] * alpha;

			target[offset] = a * localX + c * localY + tx;
			target[offset + 1] = b * localX + d * localY + ty;
			target[offset + 2] = source[offset + 2];
			target[offset + 3] = source[offset + 3];
			target[offset + 4] = source[offset + 4] * tintRed * vertexAlpha;
			target[offset + 5] = source[offset + 5] * tintGreen * vertexAlpha;
			target[offset + 6] = source[offset + 6] * tintBlue * vertexAlpha;
			target[offset + 7] = vertexAlpha;
			offset += VertexData.ELEMENTS_PER_VERTEX;
		}
	}

	private function transformPacketProjected(packet:TileRenderPacket, transform:Matrix, alpha:Float, tintRed:Float, tintGreen:Float, tintBlue:Float,
			projection:Projection3D):Void
	{
		var source = packet.localVertices;
		var target = packet.transformedVertices;
		var floatCount = packet.vertexCount * VertexData.ELEMENTS_PER_VERTEX;
		var offset = 0;

		while (offset < floatCount)
		{
			var localX = source[offset];
			var localY = source[offset + 1];
			var vertexAlpha = source[offset + 7] * alpha;

			projection.writeProjectedPosition(target, offset, transform, localX, localY);
			target[offset + 2] = source[offset + 2];
			target[offset + 3] = source[offset + 3];
			target[offset + 4] = source[offset + 4] * tintRed * vertexAlpha;
			target[offset + 5] = source[offset + 5] * tintGreen * vertexAlpha;
			target[offset + 6] = source[offset + 6] * tintBlue * vertexAlpha;
			target[offset + 7] = vertexAlpha;
			offset += VertexData.ELEMENTS_PER_VERTEX;
		}
	}

	private function measureChunkBounds(chunk:TileMapChunk, out:Rectangle):Rectangle
	{
		var minCellX = 0;
		var minCellY = 0;
		var maxCellX = 0;
		var maxCellY = 0;
		var found = false;
		var cellCount = chunk.tileIds.length;

		for (cellIndex in 0...cellCount)
		{
			if (chunk.tileIds[cellIndex] < 0) continue;

			var localCellX = cellIndex % chunkWidth;
			var localCellY = Std.int(cellIndex / chunkWidth);
			if (!found)
			{
				minCellX = localCellX;
				minCellY = localCellY;
				maxCellX = localCellX;
				maxCellY = localCellY;
				found = true;
			}
			else
			{
				if (localCellX < minCellX) minCellX = localCellX;
				if (localCellY < minCellY) minCellY = localCellY;
				if (localCellX > maxCellX) maxCellX = localCellX;
				if (localCellY > maxCellY) maxCellY = localCellY;
			}
		}

		if (!found)
		{
			return out.setTo(0.0, 0.0, 0.0, 0.0);
		}

		var worldCellX = chunk.chunkX * chunkWidth + minCellX;
		var worldCellY = chunk.chunkY * chunkHeight + minCellY;
		return out.setTo(worldCellX * tileWidth, worldCellY * tileHeight, (maxCellX - minCellX + 1) * tileWidth, (maxCellY - minCellY + 1) * tileHeight);
	}

	private function countGroupedQuad(groups:Array<TilePacketBuildGroup>, groupCount:Int, texture:Texture, preferArrayFamilies:Bool):Int
	{
		var textureData = texture.data;
		var arrayFamily = preferArrayFamilies && textureData != null ? textureData.arrayFamily : null;
		var group = findGroup(groups, groupCount, textureData, arrayFamily, false);
		if (group == null)
		{
			group = obtainBuildGroup(groups, groupCount, texture, textureData, arrayFamily);
			groupCount++;
		}

		group.quadCount++;
		return groupCount;
	}

	private function getGroup(groups:Array<TilePacketBuildGroup>, groupCount:Int, texture:Texture, preferArrayFamilies:Bool):TilePacketBuildGroup
	{
		var textureData = texture.data;
		var arrayFamily = preferArrayFamilies && textureData != null ? textureData.arrayFamily : null;
		return findGroup(groups, groupCount, textureData, arrayFamily, true);
	}

	/** The first group of these textures that has room: to count one more tile in, or, when `writing`, to write one of those that were counted. */
	private function findGroup(groups:Array<TilePacketBuildGroup>, groupCount:Int, textureData:TextureData, arrayFamily:TextureArrayFamily, writing:Bool):TilePacketBuildGroup
	{
		var activeSamplerState = getActiveSamplerState();
		for (groupIndex in 0...groupCount)
		{
			var group = groups[groupIndex];
			if (writing ? group.writeQuadIndex >= group.quadCount : group.quadCount >= IndexData.MAX_QUADS) continue;
			if (group.arrayFamily != null)
			{
				if (group.arrayFamily == arrayFamily && group.samplerState.equals(activeSamplerState))
				{
					return group;
				}
			}
			else if (group.textureData == textureData && group.samplerState.equals(activeSamplerState))
			{
				return group;
			}
		}

		return null;
	}

	private function obtainBuildGroup(groups:Array<TilePacketBuildGroup>, groupIndex:Int, texture:Texture, textureData:TextureData, arrayFamily:TextureArrayFamily):TilePacketBuildGroup
	{
		var activeSamplerState = getActiveSamplerState();
		var group = groupIndex < groups.length ? groups[groupIndex] : null;
		if (group == null)
		{
			group = new TilePacketBuildGroup();
			groups.push(group);
		}

		group.configure(texture, textureData, activeSamplerState, arrayFamily);
		return group;
	}

	private inline function obtainPacket(chunk:TileMapChunk, packetIndex:Int, textureInfo:BatchTextureInfo, samplerState:SamplerState, quadCount:Int):TileRenderPacket
	{
		var packet = packetIndex < chunk.packets.length ? chunk.packets[packetIndex] : null;
		if (packet == null)
		{
			packet = new TileRenderPacket(textureInfo, samplerState, quadCount);
			chunk.packets.push(packet);
		}
		else
		{
			packet.reset(textureInfo, samplerState, quadCount);
		}

		return packet;
	}

	private inline function recordAnimatedCell(chunk:TileMapChunk, animatedCellCount:Int, cellIndex:Int, tileId:Int, animationId:Int, phaseOffset:Float, speedScale:Float,
			currentFrame:Int):Int
	{
		var animatedCell = animatedCellCount < chunk.animatedCells.length ? chunk.animatedCells[animatedCellCount] : null;
		if (animatedCell == null)
		{
			animatedCell = new TileAnimatedCell(cellIndex, tileId, animationId, phaseOffset, speedScale, currentFrame);
			chunk.animatedCells.push(animatedCell);
		}
		else
		{
			animatedCell.setTo(cellIndex, tileId, animationId, phaseOffset, speedScale, currentFrame);
		}

		return animatedCellCount + 1;
	}

	private static inline function resolveAnimationId(tileset:Tileset, tileId:Int, overrideAnimationId:Int):Int
	{
		if (overrideAnimationId >= 0 && tileset.hasAnimation(overrideAnimationId)) return overrideAnimationId;
		return tileset.hasAnimation(tileId) ? tileId : -1;
	}

	private static inline function writeQuadVertex(vertices:lime.utils.Float32Array, offset:Int, x:Float, y:Float, u:Float, v:Float, red:Float, green:Float, blue:Float,
			alpha:Float):Void
	{
		vertices[offset] = x;
		vertices[offset + 1] = y;
		vertices[offset + 2] = u;
		vertices[offset + 3] = v;
		vertices[offset + 4] = red;
		vertices[offset + 5] = green;
		vertices[offset + 6] = blue;
		vertices[offset + 7] = alpha;
	}

	private static inline function fillCanonicalIndices(indices:lime.utils.UInt16Array, quadCount:Int):Void
	{
		var vertexOffset = 0;
		var indexOffset = 0;
		for (_ in 0...quadCount)
		{
			indices[indexOffset] = vertexOffset;
			indices[indexOffset + 1] = vertexOffset + 1;
			indices[indexOffset + 2] = vertexOffset + 2;
			indices[indexOffset + 3] = vertexOffset;
			indices[indexOffset + 4] = vertexOffset + 2;
			indices[indexOffset + 5] = vertexOffset + 3;
			vertexOffset += 4;
			indexOffset += 6;
		}
	}

	private static inline function appendTranslation(source:Matrix, x:Float, y:Float, out:Matrix):Matrix
	{
		return out.setTo(source.a, source.b, source.c, source.d, source.tx + source.a * x + source.c * y, source.ty + source.b * x + source.d * y);
	}

	private static inline function selectU(corner:Int, u1:Float, u2:Float):Float
	{
		return (corner == 0 || corner == 3) ? u1 : u2;
	}

	private static inline function selectV(corner:Int, v1:Float, v2:Float):Float
	{
		return (corner == 0 || corner == 1) ? v1 : v2;
	}

	private inline function resolveTextureU1(texture:Texture):Float
	{
		if (_subTextureInset <= 0.0) return texture.u1;
		if (!shouldInsetTextureU(texture)) return texture.u1;
		var textureScale = texture.scale;
		var regionX = texture.region.x * textureScale;
		var regionWidth = texture.region.width * textureScale;
		return (texture.flipX ? getInsetRight(regionX, regionWidth, texture.data.width, _subTextureInset)
			: getInsetLeft(regionX, regionWidth, texture.data.width, _subTextureInset)) / texture.data.width;
	}

	private inline function resolveTextureV1(texture:Texture):Float
	{
		if (_subTextureInset <= 0.0) return texture.v1;
		if (!shouldInsetTextureV(texture)) return texture.v1;
		var textureScale = texture.scale;
		var regionY = texture.region.y * textureScale;
		var regionHeight = texture.region.height * textureScale;
		return (texture.flipY ? getInsetBottom(regionY, regionHeight, texture.data.height, _subTextureInset)
			: getInsetTop(regionY, regionHeight, texture.data.height, _subTextureInset)) / texture.data.height;
	}

	private inline function resolveTextureU2(texture:Texture):Float
	{
		if (_subTextureInset <= 0.0) return texture.u2;
		if (!shouldInsetTextureU(texture)) return texture.u2;
		var textureScale = texture.scale;
		var regionX = texture.region.x * textureScale;
		var regionWidth = texture.region.width * textureScale;
		return (texture.flipX ? getInsetLeft(regionX, regionWidth, texture.data.width, _subTextureInset)
			: getInsetRight(regionX, regionWidth, texture.data.width, _subTextureInset)) / texture.data.width;
	}

	private inline function resolveTextureV2(texture:Texture):Float
	{
		if (_subTextureInset <= 0.0) return texture.v2;
		if (!shouldInsetTextureV(texture)) return texture.v2;
		var textureScale = texture.scale;
		var regionY = texture.region.y * textureScale;
		var regionHeight = texture.region.height * textureScale;
		return (texture.flipY ? getInsetTop(regionY, regionHeight, texture.data.height, _subTextureInset)
			: getInsetBottom(regionY, regionHeight, texture.data.height, _subTextureInset)) / texture.data.height;
	}

	private static inline function shouldInsetTextureU(texture:Texture):Bool
	{
		return texture != null
			&& texture.data != null
			&& texture.region != null
			&& shouldInsetEdge(texture.region.x * texture.scale, texture.region.width * texture.scale, texture.data.width);
	}

	private static inline function shouldInsetTextureV(texture:Texture):Bool
	{
		return texture != null
			&& texture.data != null
			&& texture.region != null
			&& shouldInsetEdge(texture.region.y * texture.scale, texture.region.height * texture.scale, texture.data.height);
	}

	private static inline function shouldInsetEdge(regionStart:Float, regionSize:Float, textureSize:Int):Bool
	{
		return textureSize > 1
			&& (regionStart > EDGE_INSET_EPSILON || regionStart + regionSize < textureSize - EDGE_INSET_EPSILON);
	}

	private static inline function getInsetLeft(x:Float, width:Float, textureWidth:Int, insetTexels:Float):Float
	{
		var inset = getEdgeInset(width, textureWidth, insetTexels);
		return x + inset;
	}

	private static inline function getInsetRight(x:Float, width:Float, textureWidth:Int, insetTexels:Float):Float
	{
		var inset = getEdgeInset(width, textureWidth, insetTexels);
		return x + width - inset;
	}

	private static inline function getInsetTop(y:Float, height:Float, textureHeight:Int, insetTexels:Float):Float
	{
		var inset = getEdgeInset(height, textureHeight, insetTexels);
		return y + inset;
	}

	private static inline function getInsetBottom(y:Float, height:Float, textureHeight:Int, insetTexels:Float):Float
	{
		var inset = getEdgeInset(height, textureHeight, insetTexels);
		return y + height - inset;
	}

	private static inline function getEdgeInset(regionSize:Float, textureSize:Int, insetTexels:Float):Float
	{
		return regionSize > 1.0 && textureSize > 1 ? Math.min(insetTexels, 0.5) : 0.0;
	}

	private static inline function unionInto(target:Rectangle, other:Rectangle):Void
	{
		var minX = target.x < other.x ? target.x : other.x;
		var minY = target.y < other.y ? target.y : other.y;
		var maxX = target.right > other.right ? target.right : other.right;
		var maxY = target.bottom > other.bottom ? target.bottom : other.bottom;
		target.setTo(minX, minY, maxX - minX, maxY - minY);
	}

	private static inline function floorDivFloat(value:Float, divisor:Int):Int
	{
		return Std.int(Math.floor(value / divisor));
	}

	private inline function resolveFirstLayerIndex(value:Int):Int
	{
		if (layers.length == 0) return 0;
		return value < 0 ? 0 : (value >= layers.length ? layers.length : value);
	}

	private inline function resolveLastLayerIndex(value:Int):Int
	{
		if (layers.length == 0) return -1;
		if (value < 0) return layers.length - 1;
		return value >= layers.length ? layers.length - 1 : value;
	}

	private inline function resolveLayerTranslationX(layer:TileMapLayer):Float
	{
		return applyPixelSnapping(layer != null ? layer.offsetX - _scrollX * layer.parallaxX : -_scrollX);
	}

	private inline function resolveLayerTranslationY(layer:TileMapLayer):Float
	{
		return applyPixelSnapping(layer != null ? layer.offsetY - _scrollY * layer.parallaxY : -_scrollY);
	}

	private inline function getActiveSamplerState():SamplerState
	{
		return samplerStateOverride != null ? samplerStateOverride : getDefaultSamplerState();
	}

	private inline function applyPixelSnapping(value:Float):Float
	{
		return _pixelSnapping ? Math.round(value) : value;
	}

	private inline function validateLayer(layer:TileMapLayer):TileMapLayer
	{
		if (layer != null && layer.owner != this) throw new StateError("TileMapLayer does not belong to this TileMap.");
		return layer;
	}

}

private class TilePacketBuildGroup
{
	public var arrayFamily:TextureArrayFamily;
	public var packet:TileRenderPacket;
	public var quadCount:Int = 0;
	public var samplerState:SamplerState;
	public var texture:Texture;
	public var textureInfo:BatchTextureInfo;
	public var textureData:TextureData;
	public var writeQuadIndex:Int = 0;

	public function new()
	{
		samplerState = new SamplerState();
		textureInfo = new BatchTextureInfo(TextureBatchMode.SINGLE);
	}

	public function configure(texture:Texture, textureData:TextureData, samplerState:SamplerState, arrayFamily:TextureArrayFamily):Void
	{
		this.texture = texture;
		this.textureData = textureData;
		this.arrayFamily = arrayFamily;
		this.packet = null;
		this.quadCount = 0;
		this.writeQuadIndex = 0;
		this.samplerState.copyFrom(samplerState);
		textureInfo.selectorCount = 0;
		textureInfo.textures = null;

		if (arrayFamily != null)
		{
			textureInfo.mode = TextureBatchMode.TEXTURE_ARRAY;
			textureInfo.texture = null;
			textureInfo.arrayFamily = arrayFamily;
		}
		else
		{
			textureInfo.mode = TextureBatchMode.SINGLE;
			textureInfo.texture = texture;
			textureInfo.arrayFamily = null;
			textureInfo.selectorData = null;
		}
	}
}
