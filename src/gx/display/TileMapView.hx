package gx.display;

import gx.errors.ArgumentError;
import gx.events.EnterFrameEvent;
import gx.events.Event;
import gx.math.Matrix;
import gx.math.Point;
import gx.math.Rectangle;
import gx.rendering.BatchEndReason;
import gx.rendering.BatchProcessor;
import gx.rendering.Projection3D;
import gx.rendering.RenderContext;

/**
 * Display object that renders a selected layer range from a {@link TileMap}.
 */
class TileMapView extends DisplayObject
{
	/** First rendered layer index. */
	public var firstLayerIndex(get, set):Int;
	/** Last rendered layer index, or `-1` for the final layer. */
	public var lastLayerIndex(get, set):Int;
	/**
	 * Controls how this view submits tile packets.
	 *
	 * Defaults to {@link TileMapRenderMode.AUTO}, which inherits the source tilemap's effective mode.
	 * Set {@link TileMapRenderMode.SHARED} when this layer slice should attempt to batch with
	 * surrounding display objects.
	 */
	public var renderMode(get, set):TileMapRenderMode;
	/** Source tilemap, or `null` after detachment. */
	public var source(default, null):TileMap;

	private var boundsDirty:Bool = true;
	private var cachedBounds:Rectangle = new Rectangle();
	private var hitTestPoint:Point = new Point();
	private var visibleAnimatedChunksLastRender:Bool = false;
	private var _firstLayerIndex:Int;
	private var _lastLayerIndex:Int;
	private var _renderMode:TileMapRenderMode = TileMapRenderMode.AUTO;

	/**
	 * Creates a tilemap view.
	 *
	 * @param source Source tilemap.
	 * @param firstLayerIndex First rendered layer index.
	 * @param lastLayerIndex Last rendered layer index, or `-1` for the final layer.
	 * @param renderMode Optional render-mode override for this view. Use `AUTO` to inherit the source
	 * tilemap's effective behavior.
	 * @throws ArgumentError If `source` is null.
	 */
	public function new(source:TileMap, firstLayerIndex:Int = 0, lastLayerIndex:Int = -1, renderMode:TileMapRenderMode = TileMapRenderMode.AUTO)
	{
		super();
		if (source == null) throw new ArgumentError("TileMapView source must not be null.");

		this.source = source;
		_firstLayerIndex = firstLayerIndex;
		_lastLayerIndex = lastLayerIndex;
		_renderMode = renderMode != null ? renderMode : TileMapRenderMode.AUTO;
		_renderKind = DisplayObject.KIND_TILE_MAP_VIEW;

		addEventListener(Event.ADDED, onAdded);
		addEventListener(Event.REMOVED, onRemoved);
		addEventListener(Event.ENTER_FRAME, onEnterFrame);
	}

	/** Disposes the view and unregisters it from the source tilemap. */
	public override function dispose():Void
	{
		removeEventListener(Event.ADDED, onAdded);
		removeEventListener(Event.REMOVED, onRemoved);
		removeEventListener(Event.ENTER_FRAME, onEnterFrame);
		if (source != null)
		{
			source.__unregisterView(this);
			source = null;
		}

		super.dispose();
	}

	public override function getLocalBounds(?out:Rectangle):Rectangle
	{
		if (out == null) out = new Rectangle();
		return out.copyFrom(getViewBounds());
	}

	public override function getLocalBoundsHeight():Float
	{
		return getViewBounds().height;
	}

	public override function getLocalBoundsWidth():Float
	{
		return getViewBounds().width;
	}

	/**
	 * Performs a bounds-based stage-space hit test against the view.
	 *
	 * @param stageX Stage x-coordinate.
	 * @param stageY Stage y-coordinate.
	 * @return The view when the point lies inside measured bounds, otherwise `null`.
	 */
	public override function hitTest(stageX:Float, stageY:Float):DisplayObject
	{
		if (!visible || !interactive) return null;
		var local = globalToLocal(stageX, stageY, hitTestPoint);
		return __hitTestLocal(local.x, local.y);
	}

	/**
	 * Returns the tile id under a global point, optionally constrained to one layer.
	 *
	 * @param globalX Global x-coordinate.
	 * @param globalY Global y-coordinate.
	 * @param layer Optional layer to query directly.
	 * @return Tile identifier, or `-1`.
	 */
	public function getTileAtGlobal(globalX:Float, globalY:Float, ?layer:TileMapLayer):Int
	{
		if (source == null) return -1;
		globalToLocal(globalX, globalY, hitTestPoint);
		return source.getTileAtLocal(hitTestPoint.x, hitTestPoint.y, layer);
	}

	/**
	 * Returns the tile id under a local point, optionally constrained to one layer.
	 *
	 * @param localX Local x-coordinate.
	 * @param localY Local y-coordinate.
	 * @param layer Optional layer to query directly.
	 * @return Tile identifier, or `-1`.
	 */
	public function getTileAtLocal(localX:Float, localY:Float, ?layer:TileMapLayer):Int
	{
		return source != null ? source.getTileAtLocal(localX, localY, layer) : -1;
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
		if (source == null)
		{
			if (out == null) out = new Rectangle();
			return out.setTo(0.0, 0.0, 0.0, 0.0);
		}
		return source.getTileBounds(tileX, tileY, layer, out);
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
		if (source == null) return out.setTo(0.0, 0.0);
		globalToLocal(globalX, globalY, hitTestPoint);
		return source.localToTile(hitTestPoint.x, hitTestPoint.y, layer, snap, out);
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
		if (source == null)
		{
			if (out == null) out = new Point();
			return out.setTo(0.0, 0.0);
		}
		return source.localToTile(localX, localY, layer, snap, out);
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
		if (source == null) return null;
		globalToLocal(globalX, globalY, hitTestPoint);
		return source.pickTileAtLocal(hitTestPoint.x, hitTestPoint.y, out);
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
		return source != null ? source.pickTileAtLocal(localX, localY, out) : null;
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
		if (source == null)
		{
			if (out == null) out = new Point();
			return out.setTo(0.0, 0.0);
		}
		source.tileToLocal(tileX, tileY, layer, hitTestPoint);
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
		if (source == null)
		{
			if (out == null) out = new Point();
			return out.setTo(0.0, 0.0);
		}
		return source.tileToLocal(tileX, tileY, layer, out);
	}

	private function get_firstLayerIndex():Int
	{
		return _firstLayerIndex;
	}

	private function set_firstLayerIndex(value:Int):Int
	{
		if (_firstLayerIndex == value) return value;
		_firstLayerIndex = value;
		boundsDirty = true;
		invalidateRenderState();
		return value;
	}

	private function get_lastLayerIndex():Int
	{
		return _lastLayerIndex;
	}

	private function get_renderMode():TileMapRenderMode
	{
		return _renderMode;
	}

	private function set_lastLayerIndex(value:Int):Int
	{
		if (_lastLayerIndex == value) return value;
		_lastLayerIndex = value;
		boundsDirty = true;
		invalidateRenderState();
		return value;
	}

	private function set_renderMode(value:TileMapRenderMode):TileMapRenderMode
	{
		var resolved = value != null ? value : TileMapRenderMode.AUTO;
		if (_renderMode == resolved) return resolved;
		_renderMode = resolved;
		invalidateRenderState();
		return resolved;
	}

	@:dox(hide)
	@:allow(gx.rendering.Painter)
	private function __render(context:RenderContext, world:Matrix, worldAlpha:Float, viewportRect:Rectangle, ?projection:Projection3D):Void
	{
		if (source == null || worldAlpha <= 0.0) return;
		visibleAnimatedChunksLastRender = source.__renderView(context, world, worldAlpha, viewportRect, _firstLayerIndex, _lastLayerIndex, projection);
	}

	@:dox(hide)
	@:allow(gx.rendering.Painter)
	private function __enqueue(processor:BatchProcessor, context:RenderContext, world:Matrix, worldAlpha:Float, viewportRect:Rectangle, ?projection:Projection3D):Void
	{
		if (source == null || worldAlpha <= 0.0) return;
		if (__getEffectiveRenderMode() == TileMapRenderMode.SHARED)
		{
			visibleAnimatedChunksLastRender = source.__enqueueView(processor, context, world, worldAlpha, viewportRect, _firstLayerIndex, _lastLayerIndex,
				projection);
			return;
		}

		if (processor != null) processor.finish(context, BatchEndReason.TILE_MAP);
		var drawn = context.getDrawCallCount();
		visibleAnimatedChunksLastRender = source.__renderView(context, world, worldAlpha, viewportRect, _firstLayerIndex, _lastLayerIndex, projection);
		if (processor != null) processor.ends.add(BatchEndReason.TILE_MAP, context.getDrawCallCount() - drawn);
	}

	@:dox(hide)
	@:allow(gx.display.TileMap)
	private function __onSourceChanged(boundsChanged:Bool):Void
	{
		if (boundsChanged) boundsDirty = true;
		invalidateRenderState();
	}

	@:dox(hide)
	@:allow(gx.display.TileMap)
	private function __detachSource():Void
	{
		source = null;
		boundsDirty = true;
		visibleAnimatedChunksLastRender = false;
		invalidateRenderState();
	}

	private function onEnterFrame(event:Event):Void
	{
		if (source != null)
		{
			source.__prepareVisibilityFrame(cast event);
		}
		if (visibleAnimatedChunksLastRender)
		{
			invalidateRenderState();
		}
	}

	private function onAdded(event:Event):Void
	{
		if (source != null)
		{
			source.__registerView(this);
			boundsDirty = true;
			invalidateRenderState();
		}
	}

	private inline function __getEffectiveRenderMode():TileMapRenderMode
	{
		if (_renderMode != TileMapRenderMode.AUTO) return _renderMode;
		return source != null ? source.__getEffectiveRenderMode() : TileMapRenderMode.DIRECT;
	}

	private function onRemoved(event:Event):Void
	{
		if (source != null)
		{
			source.__unregisterView(this);
		}
	}

	private function getViewBounds():Rectangle
	{
		if (!boundsDirty) return cachedBounds;

		if (source == null)
		{
			cachedBounds.setTo(0.0, 0.0, 0.0, 0.0);
		}
		else
		{
			source.__measureBoundsForView(_firstLayerIndex, _lastLayerIndex, cachedBounds);
		}

		boundsDirty = false;
		return cachedBounds;
	}
}
