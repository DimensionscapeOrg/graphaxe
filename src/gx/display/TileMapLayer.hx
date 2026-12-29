package gx.display;

import haxe.ds.IntMap;
import lime.utils.Float32Array;
import lime.utils.Float64Array;
import lime.utils.Int32Array;
import lime.utils.UInt16Array;
import lime.utils.UInt8Array;
import gx.display._internal.TileMapSight;
import gx.events.Event;
import gx.rendering.BatchTextureInfo;
import gx.rendering.IndexData;
import gx.rendering.Material;
import gx.rendering.ShaderEffect;
import gx.rendering.ShaderMaterial;
import gx.rendering.VertexData;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.Tileset;
import gx.textures.TilesetChange;

/**
 * One named tile layer inside a {@link TileMap}.
 */
class TileMapLayer
{
	@:allow(gx.display.TileMap)
	private var chunks:Array<TileMapChunk> = [];
	@:allow(gx.display.TileMap)
	private var owner:TileMap;
	private var chunkRows:IntMap<IntMap<TileMapChunk>> = new IntMap();

	/** Layer opacity multiplier. */
	public var alpha(get, set):Float;
	/** Unique layer name. */
	public var name(default, null):String;
	/** Local x-offset applied before rendering tiles. */
	public var offsetX(get, set):Float;
	/** Local y-offset applied before rendering tiles. */
	public var offsetY(get, set):Float;
	/** Horizontal parallax factor applied to {@link TileMap.scrollX}. */
	public var parallaxX(get, set):Float;
	/** Vertical parallax factor applied to {@link TileMap.scrollY}. */
	public var parallaxY(get, set):Float;
	/** Optional shader material applied while rendering the layer. */
	public var shaderMaterial(get, set):ShaderMaterial;
	/** Whether visible `TextureStream`-backed tile pages are requested automatically. */
	public var streamResidencyEnabled(get, set):Bool;
	/** Tileset used to resolve tile textures and animations. */
	public var tileset(get, set):Tileset;
	/** Layer tint color multiplied into all tiles. */
	public var tint(get, set):Int;
	/** Whether the layer is rendered and considered for picking. */
	public var visible(get, set):Bool;

	private var _alpha:Float = 1.0;
	private var _batchedEditChanged:Bool = false;
	private var _batchedEditDepth:Int = 0;
	private var _batchedEditNeedsPrune:Bool = false;
	private var _offsetX:Float = 0.0;
	private var _offsetY:Float = 0.0;
	private var _parallaxX:Float = 1.0;
	private var _parallaxY:Float = 1.0;
	private var _shaderMaterial:ShaderMaterial;
	private var _shaderMaterialOwner:TileMapLayerMaterialProxyMesh;
	private var _streamResidencyEnabled:Bool = true;
	private var _tileset:Tileset;
	private var seenTextureMoves:Int = 0;
	/**
	 * The tiles of the tileset that changed since the chunks were last looked at, by id, 32 to a number: any may have if
	 * `allTilesChanged`. A layer that isn't drawn keeps them until it is, and a tileset may have hundreds of thousands of tiles.
	 */
	private var changedTiles:Array<Int> = [];
	private var tilesChanged:Bool = false;
	private var allTilesChanged:Bool = false;
	private var _tint:Int = 0xFFFFFF;
	private var _visible:Bool = true;
	/** The streamed pages it has asked for, in no order, and by the index of their binding. */
	private var streamUses:Array<TileStreamUse> = [];
	private var streamUsesByBinding:IntMap<TileStreamUse> = new IntMap();

	/**
	 * Creates a tilemap layer.
	 *
	 * @param owner Owning tilemap.
	 * @param name Layer name.
	 * @param tileset Layer tileset.
	 */
	public function new(owner:TileMap, name:String, tileset:Tileset)
	{
		this.owner = owner;
		this.name = name;
		_tileset = tileset;
		_shaderMaterialOwner = new TileMapLayerMaterialProxyMesh(onShaderMaterialChanged);
		attachTilesetListener(_tileset);
	}

	/** Disposes chunk data and layer-owned rendering helpers. */
	public function dispose():Void
	{
		clearActiveStreamBindings();
		detachTilesetListener(_tileset);
		for (chunk in chunks)
		{
			if (chunk == null) continue;
			chunk.animatedCells.resize(0);
			chunk.packets.resize(0);
			chunk.streamBindingIndices.resize(0);
		}

		chunks = [];
		chunkRows = new IntMap();
		_shaderMaterial = null;
		if (_shaderMaterialOwner != null)
		{
			_shaderMaterialOwner.dispose();
			_shaderMaterialOwner = null;
		}
		owner = null;
		_tileset = null;
	}

	/**
	 * Begins a batched edit session for many tile updates.
	 *
	 * While a batch is active, per-cell writes still update chunk state immediately but the owning
	 * tilemap is notified only once when the outermost batch ends.
	 */
	public function beginEdit():Void
	{
		_batchedEditDepth++;
	}

	/**
	 * Ends a batched edit session previously started with {@link beginEdit()}.
	 */
	public function endEdit():Void
	{
		if (_batchedEditDepth <= 0) return;
		_batchedEditDepth--;
		if (_batchedEditDepth > 0) return;
		flushBatchedEdit();
	}

	/**
	 * Clears a rectangular range of cells.
	 *
	 * @param tileX Starting tile x-coordinate.
	 * @param tileY Starting tile y-coordinate.
	 * @param width Width in tiles.
	 * @param height Height in tiles.
	 */
	public function clearRect(tileX:Int, tileY:Int, width:Int, height:Int):Void
	{
		if (width <= 0 || height <= 0) return;

		var changed = false;
		for (row in 0...height)
		{
			for (column in 0...width)
			{
				if (setTileInternal(tileX + column, tileY + row, -1, TileFlags.NONE, 0xFFFFFF, 1.0, false))
				{
					changed = true;
				}
			}
		}

		if (changed)
		{
			if (_batchedEditDepth > 0)
			{
				_batchedEditChanged = true;
				_batchedEditNeedsPrune = true;
			}
			else
			{
				pruneEmptyChunksInRect(tileX, tileY, width, height);
				owner.__onLayerTilesChanged();
			}
		}
	}

	/**
	 * Clears one tile cell.
	 *
	 * @param tileX Tile x-coordinate.
	 * @param tileY Tile y-coordinate.
	 */
	public function clearTile(tileX:Int, tileY:Int):Void
	{
		setTile(tileX, tileY, -1, TileFlags.NONE, 0xFFFFFF, 1.0);
	}

	/**
	 * Fills a rectangular range with one tile id and presentation state.
	 *
	 * @param tileX Starting tile x-coordinate.
	 * @param tileY Starting tile y-coordinate.
	 * @param width Width in tiles.
	 * @param height Height in tiles.
	 * @param tileId Tile identifier to assign.
	 * @param flags Per-tile transform flags.
	 * @param tint Per-tile tint color.
	 * @param alpha Per-tile alpha multiplier.
	 */
	public function fillRect(tileX:Int, tileY:Int, width:Int, height:Int, tileId:Int, flags:TileFlags = 0, tint:Int = 0xFFFFFF, alpha:Float = 1.0):Void
	{
		if (width <= 0 || height <= 0) return;

		var changed = false;
		for (row in 0...height)
		{
			for (column in 0...width)
			{
				if (setTileInternal(tileX + column, tileY + row, tileId, flags, tint, alpha, false))
				{
					changed = true;
				}
			}
		}

		if (!changed) return;
		if (_batchedEditDepth > 0)
		{
			_batchedEditChanged = true;
			if (tileId < 0) _batchedEditNeedsPrune = true;
		}
		else
		{
			owner.__onLayerTilesChanged();
		}
	}

	/**
	 * Returns the tile id stored at one cell.
	 *
	 * @param tileX Tile x-coordinate.
	 * @param tileY Tile y-coordinate.
	 * @return Tile identifier, or `-1`.
	 */
	public function getTile(tileX:Int, tileY:Int):Int
	{
		var chunk = getChunkForCell(tileX, tileY, false);
		if (chunk == null) return -1;
		return chunk.tileIds[getChunkCellIndex(tileX, tileY)];
	}

	/**
	 * Assigns an animation override for a tile cell.
	 *
	 * @param tileX Tile x-coordinate.
	 * @param tileY Tile y-coordinate.
	 * @param animationId Animation identifier to resolve in the tileset.
	 * @param phaseOffset Additional phase offset in seconds. Animations run by `haxe.Timer.stamp()`, so one that is played
	 *                    once begins now with an offset of `-haxe.Timer.stamp()`.
	 * @param speedScale Playback speed multiplier.
	 */
	public function setAnimationOverride(tileX:Int, tileY:Int, animationId:Int, phaseOffset:Float = 0.0, speedScale:Float = 1.0):Void
	{
		var chunk = getChunkForCell(tileX, tileY, false);
		if (chunk == null) return;

		var index = getChunkCellIndex(tileX, tileY);
		if (chunk.tileIds[index] < 0) return;

		ensureAnimationArrays(chunk);
		var changed = chunk.animationIds[index] != animationId
			|| chunk.animationPhaseOffsets[index] != phaseOffset
			|| chunk.animationSpeedScales[index] != speedScale;

		if (!changed) return;

		chunk.animationIds[index] = animationId;
		chunk.animationPhaseOffsets[index] = phaseOffset;
		chunk.animationSpeedScales[index] = speedScale;
		chunk.dirty = true;
		owner.__onLayerTilesChanged();
	}

	/**
	 * Clears any animation override for a tile cell.
	 *
	 * @param tileX Tile x-coordinate.
	 * @param tileY Tile y-coordinate.
	 */
	public function clearAnimationOverride(tileX:Int, tileY:Int):Void
	{
		var chunk = getChunkForCell(tileX, tileY, false);
		if (chunk == null || chunk.animationIds == null) return;

		var index = getChunkCellIndex(tileX, tileY);
		if (chunk.animationIds[index] == -1 && chunk.animationPhaseOffsets[index] == 0.0 && chunk.animationSpeedScales[index] == 1.0) return;

		chunk.animationIds[index] = -1;
		chunk.animationPhaseOffsets[index] = 0.0;
		chunk.animationSpeedScales[index] = 1.0;
		chunk.dirty = true;
		owner.__onLayerTilesChanged();
	}

	/**
	 * Sets one tile cell and its presentation state.
	 *
	 * @param tileX Tile x-coordinate.
	 * @param tileY Tile y-coordinate.
	 * @param tileId Tile identifier to assign, or `-1` to clear.
	 * @param flags Per-tile transform flags.
	 * @param tint Per-tile tint color.
	 * @param alpha Per-tile alpha multiplier.
	 */
	public function setTile(tileX:Int, tileY:Int, tileId:Int, flags:TileFlags = 0, tint:Int = 0xFFFFFF, alpha:Float = 1.0):Void
	{
		var batching:Bool = _batchedEditDepth > 0;
		if (setTileInternal(tileX, tileY, tileId, flags, tint, alpha, !batching))
		{
			if (batching)
			{
				_batchedEditChanged = true;
				if (tileId < 0) _batchedEditNeedsPrune = true;
			}
			else
			{
				owner.__onLayerTilesChanged();
			}
		}
	}

	/**
	 * Installs a shader effect on the layer by creating or updating a shader material.
	 *
	 * @param effect Shader effect to use.
	 * @return The resulting shader material.
	 */
	public function useShaderEffect(effect:ShaderEffect):ShaderMaterial
	{
		if (_shaderMaterial == null)
		{
			shaderMaterial = new ShaderMaterial(null, effect);
		}
		else
		{
			_shaderMaterial.effect = effect;
		}

		return _shaderMaterial;
	}

	/**
	 * Clears the layer shader material.
	 *
	 * @return Previous shader material, or `null`.
	 */
	public function clearShaderEffect():ShaderMaterial
	{
		var previous = _shaderMaterial;
		shaderMaterial = null;
		return previous;
	}

	private function get_alpha():Float
	{
		return _alpha;
	}

	private function set_alpha(value:Float):Float
	{
		var resolved = value < 0.0 ? 0.0 : (value > 1.0 ? 1.0 : value);
		if (_alpha == resolved) return resolved;
		_alpha = resolved;
		owner.__onLayerVisualChanged(true);
		return resolved;
	}

	private function get_offsetX():Float
	{
		return _offsetX;
	}

	private function set_offsetX(value:Float):Float
	{
		if (_offsetX == value) return value;
		_offsetX = value;
		owner.__onLayerVisualChanged(true);
		return value;
	}

	private function get_offsetY():Float
	{
		return _offsetY;
	}

	private function set_offsetY(value:Float):Float
	{
		if (_offsetY == value) return value;
		_offsetY = value;
		owner.__onLayerVisualChanged(true);
		return value;
	}

	private function get_parallaxX():Float
	{
		return _parallaxX;
	}

	private function set_parallaxX(value:Float):Float
	{
		if (_parallaxX == value) return value;
		_parallaxX = value;
		owner.__onLayerVisualChanged(true);
		return value;
	}

	private function get_parallaxY():Float
	{
		return _parallaxY;
	}

	private function set_parallaxY(value:Float):Float
	{
		if (_parallaxY == value) return value;
		_parallaxY = value;
		owner.__onLayerVisualChanged(true);
		return value;
	}

	private function get_streamResidencyEnabled():Bool
	{
		return _streamResidencyEnabled;
	}

	private function set_streamResidencyEnabled(value:Bool):Bool
	{
		if (_streamResidencyEnabled == value) return value;
		_streamResidencyEnabled = value;
		if (!_streamResidencyEnabled)
		{
			clearActiveStreamBindings();
		}
		return value;
	}

	private function get_tileset():Tileset
	{
		return _tileset;
	}

	private function set_tileset(value:Tileset):Tileset
	{
		if (_tileset == value) return value;
		clearActiveStreamBindings();
		detachTilesetListener(_tileset);
		_tileset = value;
		attachTilesetListener(_tileset);
		for (chunk in chunks)
		{
			chunk.dirty = true;
			chunk.streamBindingIndices.resize(0);
		}
		forgetTilesetChanges();
		owner.__onLayerTilesChanged();
		return value;
	}

	private function get_shaderMaterial():ShaderMaterial
	{
		return _shaderMaterial;
	}

	private function set_shaderMaterial(value:ShaderMaterial):ShaderMaterial
	{
		var previous = _shaderMaterial;
		if (value == null)
		{
			if (previous == null) return null;
			_shaderMaterial = null;
			if (_shaderMaterialOwner != null) _shaderMaterialOwner.material = null;
			if (owner != null) owner.__onLayerVisualChanged(false);
			return null;
		}

		var assigned:ShaderMaterial = cast value.clone();
		_shaderMaterial = assigned;
		if (_shaderMaterialOwner != null) _shaderMaterialOwner.material = assigned;
		if (owner != null) owner.__onLayerVisualChanged(false);
		return _shaderMaterial;
	}

	private function get_tint():Int
	{
		return _tint;
	}

	private function set_tint(value:Int):Int
	{
		if (_tint == value) return value;
		_tint = value;
		owner.__onLayerVisualChanged(false);
		return value;
	}

	private function get_visible():Bool
	{
		return _visible;
	}

	private function set_visible(value:Bool):Bool
	{
		if (_visible == value) return value;
		_visible = value;
		owner.__onLayerVisualChanged(true);
		return value;
	}

	private function setTileInternal(tileX:Int, tileY:Int, tileId:Int, flags:TileFlags, tint:Int, alpha:Float, pruneImmediately:Bool):Bool
	{
		var normalizedFlags = TileFlags.normalize(flags);
		var resolvedAlpha = alpha < 0.0 ? 0.0 : (alpha > 1.0 ? 1.0 : alpha);
		var chunk = getChunkForCell(tileX, tileY, tileId >= 0);
		if (chunk == null) return false;

		var index = getChunkCellIndex(tileX, tileY);
		var previousTileId = chunk.tileIds[index];
		var previousFlags = chunk.flags != null ? chunk.flags[index] : 0;
		var previousTint = chunk.tints != null ? chunk.tints[index] : 0xFFFFFF;
		var previousAlpha = chunk.alphas != null ? chunk.alphas[index] : 1.0;
		if (previousTileId == tileId && previousFlags == normalizedFlags && previousTint == tint && previousAlpha == resolvedAlpha)
		{
			return false;
		}

		chunk.tileIds[index] = tileId;
		if (previousTileId < 0 && tileId >= 0) chunk.nonEmptyCount++;
		else if (previousTileId >= 0 && tileId < 0) chunk.nonEmptyCount--;

		if (tileId < 0)
		{
			if (chunk.flags != null) chunk.flags[index] = 0;
			if (chunk.tints != null) chunk.tints[index] = 0xFFFFFF;
			if (chunk.alphas != null) chunk.alphas[index] = 1.0;
			if (chunk.animationIds != null) chunk.animationIds[index] = -1;
			if (chunk.animationPhaseOffsets != null) chunk.animationPhaseOffsets[index] = 0.0;
			if (chunk.animationSpeedScales != null) chunk.animationSpeedScales[index] = 1.0;
		}
		else
		{
			if (normalizedFlags != TileFlags.NONE)
			{
				ensureFlagsArray(chunk);
				chunk.flags[index] = normalizedFlags;
			}
			else if (chunk.flags != null)
			{
				chunk.flags[index] = 0;
			}

			if (tint != 0xFFFFFF)
			{
				ensureTintArray(chunk);
				chunk.tints[index] = tint;
			}
			else if (chunk.tints != null)
			{
				chunk.tints[index] = 0xFFFFFF;
			}

			if (resolvedAlpha != 1.0)
			{
				ensureAlphaArray(chunk);
				chunk.alphas[index] = resolvedAlpha;
			}
			else if (chunk.alphas != null)
			{
				chunk.alphas[index] = 1.0;
			}
		}

		chunk.dirty = true;
		if (chunk.nonEmptyCount <= 0 && pruneImmediately)
		{
			removeChunk(chunk.chunkX, chunk.chunkY);
		}
		return true;
	}

	private inline function getChunkForCell(tileX:Int, tileY:Int, create:Bool):TileMapChunk
	{
		var chunkX = floorDiv(tileX, owner.chunkWidth);
		var chunkY = floorDiv(tileY, owner.chunkHeight);
		var chunk = getChunk(chunkX, chunkY);
		if (chunk != null || !create) return chunk;

		chunk = new TileMapChunk(chunkX, chunkY, owner.chunkWidth * owner.chunkHeight);
		var row = chunkRows.get(chunkY);
		if (row == null)
		{
			row = new IntMap();
			chunkRows.set(chunkY, row);
		}
		row.set(chunkX, chunk);
		chunk.chunkListIndex = chunks.length;
		chunks.push(chunk);
		return chunk;
	}

	@:allow(gx.display.TileMap)
	private inline function getChunk(chunkX:Int, chunkY:Int):TileMapChunk
	{
		var row = chunkRows.get(chunkY);
		return row != null ? row.get(chunkX) : null;
	}

	private inline function removeChunk(chunkX:Int, chunkY:Int):Void
	{
		var row = chunkRows.get(chunkY);
		if (row == null) return;

		var chunk = row.get(chunkX);
		if (chunk == null) return;

		row.remove(chunkX);
		if (!row.iterator().hasNext())
		{
			chunkRows.remove(chunkY);
		}

		var removedIndex = chunk.chunkListIndex;
		var lastIndex = chunks.length - 1;
		if (removedIndex >= 0 && removedIndex <= lastIndex)
		{
			var lastChunk = chunks[lastIndex];
			chunks.pop();
			if (removedIndex < lastIndex)
			{
				chunks[removedIndex] = lastChunk;
				lastChunk.chunkListIndex = removedIndex;
			}
			chunk.chunkListIndex = -1;
		}
	}

	private function pruneEmptyChunksInRect(tileX:Int, tileY:Int, width:Int, height:Int):Void
	{
		var minChunkX = floorDiv(tileX, owner.chunkWidth);
		var minChunkY = floorDiv(tileY, owner.chunkHeight);
		var maxChunkX = floorDiv(tileX + width - 1, owner.chunkWidth);
		var maxChunkY = floorDiv(tileY + height - 1, owner.chunkHeight);

		for (chunkY in minChunkY...maxChunkY + 1)
		{
			for (chunkX in minChunkX...maxChunkX + 1)
			{
				var chunk = getChunk(chunkX, chunkY);
				if (chunk != null && chunk.nonEmptyCount <= 0)
				{
					removeChunk(chunkX, chunkY);
				}
			}
		}
	}

	private function pruneEmptyChunks():Void
	{
		var index:Int = chunks.length - 1;
		while (index >= 0)
		{
			var chunk = chunks[index];
			if (chunk != null && chunk.nonEmptyCount <= 0)
			{
				removeChunk(chunk.chunkX, chunk.chunkY);
			}
			index--;
		}
	}

	private inline function getChunkCellIndex(tileX:Int, tileY:Int):Int
	{
		var chunkX = floorDiv(tileX, owner.chunkWidth);
		var chunkY = floorDiv(tileY, owner.chunkHeight);
		var localX = tileX - chunkX * owner.chunkWidth;
		var localY = tileY - chunkY * owner.chunkHeight;
		return localY * owner.chunkWidth + localX;
	}

	private inline function ensureFlagsArray(chunk:TileMapChunk):Void
	{
		if (chunk.flags != null) return;
		chunk.flags = new UInt8Array(chunk.tileIds.length);
	}

	private inline function ensureTintArray(chunk:TileMapChunk):Void
	{
		if (chunk.tints != null) return;
		var length = chunk.tileIds.length;
		chunk.tints = new Int32Array(length);
		for (index in 0...length)
		{
			chunk.tints[index] = 0xFFFFFF;
		}
	}

	private inline function ensureAlphaArray(chunk:TileMapChunk):Void
	{
		if (chunk.alphas != null) return;
		var length = chunk.tileIds.length;
		chunk.alphas = new Float32Array(length);
		for (index in 0...length)
		{
			chunk.alphas[index] = 1.0;
		}
	}

	private inline function ensureAnimationArrays(chunk:TileMapChunk):Void
	{
		if (chunk.animationIds == null)
		{
			var length = chunk.tileIds.length;
			chunk.animationIds = new Int32Array(length);
			chunk.animationPhaseOffsets = new Float64Array(length);
			chunk.animationSpeedScales = new Float64Array(length);
			for (index in 0...length)
			{
				chunk.animationIds[index] = -1;
				chunk.animationPhaseOffsets[index] = 0.0;
				chunk.animationSpeedScales[index] = 1.0;
			}
		}
	}

	private static inline function floorDiv(value:Int, divisor:Int):Int
	{
		return Std.int(Math.floor(value / divisor));
	}

	private function flushBatchedEdit():Void
	{
		if (!_batchedEditChanged)
		{
			_batchedEditNeedsPrune = false;
			return;
		}

		if (_batchedEditNeedsPrune)
		{
			pruneEmptyChunks();
		}
		_batchedEditChanged = false;
		_batchedEditNeedsPrune = false;
		if (owner != null) owner.__onLayerTilesChanged();
	}

	/** Lets go of the pages that `sight` hasn't seen in this look of its, but for those that others see. */
	@:allow(gx.display._internal.TileMapSight)
	private function __letGoOfUnseen(sight:TileMapSight):Void
	{
		var index = streamUses.length;
		while (--index >= 0)
		{
			var use = streamUses[index], place = use.sights.indexOf(sight);
			if (place < 0 || use.looks[place] == sight.look) continue;
			use.sights.splice(place, 1);
			use.looks.splice(place, 1);
			if (use.sights.length > 0) continue;
			var last = streamUses.pop();
			if (last != use) streamUses[index] = last;
			streamUsesByBinding.remove(use.binding);
			if (_tileset != null) _tileset.__releaseTextureStreamBinding(use.binding);
		}
	}

	/** `sight` sees `chunk`: the pages that its tiles stream from are asked for, each once however many see it. */
	@:allow(gx.display.TileMap)
	private function __showChunk(chunk:TileMapChunk, sight:TileMapSight):Void
	{
		if (!_streamResidencyEnabled || _tileset == null) return;
		for (binding in chunk.streamBindingIndices)
		{
			var use = streamUsesByBinding.get(binding);
			if (use == null)
			{
				use = new TileStreamUse(binding);
				streamUsesByBinding.set(binding, use);
				streamUses.push(use);
				_tileset.__requestTextureStreamBinding(binding);
			}
			var place = use.sights.indexOf(sight);
			if (place < 0) place = use.sights.push(sight) - 1;
			use.looks[place] = sight.look;
		}
	}

	/** The map has it no more. */
	@:allow(gx.display.TileMap)
	private function __leaveMap():Void
	{
		clearActiveStreamBindings();
		detachTilesetListener(_tileset);
	}

	private function attachTilesetListener(tileset:Tileset):Void
	{
		if (tileset != null)
		{
			tileset.addEventListener(Event.CHANGE, onTilesetChanged);
		}
	}

	private function clearActiveStreamBindings():Void
	{
		if (streamUses.length == 0) return;
		var uses = streamUses;
		streamUses = [];
		streamUsesByBinding = new IntMap();
		if (_tileset != null) for (use in uses) _tileset.__releaseTextureStreamBinding(use.binding);
	}

	private function detachTilesetListener(tileset:Tileset):Void
	{
		if (tileset != null)
		{
			tileset.removeEventListener(Event.CHANGE, onTilesetChanged);
		}
	}

	private function onShaderMaterialChanged():Void
	{
		if (owner != null) owner.__onLayerVisualChanged(false);
	}

	/** Has every chunk made again before it is drawn. */
	@:allow(gx.display.TileMap)
	private function __remakeChunks():Void
	{
		for (chunk in chunks) if (chunk != null) chunk.dirty = true;
	}

	/** Has the chunks that hold a tile whose texture was moved (`Texture.placementRevision`) made again. */
	@:allow(gx.display.TileMap)
	private function __followTextures():Void
	{
		if (_tileset == null || Texture.__moves == seenTextureMoves) return;
		seenTextureMoves = Texture.__moves;
		for (chunk in chunks)
		{
			if (chunk == null || chunk.dirty || chunk.nonEmptyCount <= 0) continue;
			var textures = chunk.textures, placements = chunk.placements;
			for (index in 0...textures.length)
			{
				if (textures[index].placementRevision == placements[index]) continue;
				chunk.dirty = true;
				break;
			}
		}
	}

	private function onTilesetChanged(event:Event):Void
	{
		var change:TilesetChange = Std.isOfType(event.data, TilesetChange) ? cast event.data : null;
		tilesChanged = true;
		if (change == null || change.tileCount == 0) allTilesChanged = true;
		else if (!allTilesChanged)
		{
			var first = change.firstTileId, last = first + change.tileCount - 1;
			while (changedTiles.length <= last >> 5) changedTiles.push(0);
			for (index in first >> 5...(last >> 5) + 1)
			{
				var tiles = -1;
				if (index == first >> 5) tiles &= -1 << (first & 31);
				if (index == last >> 5) tiles &= -1 >>> (31 - (last & 31));
				changedTiles[index] |= tiles;
			}
		}
		if (owner != null) owner.__onLayerTilesChanged();
	}

	/** Has the chunks that show a tile the tileset changed made again. However many changed, the chunks are looked at once a frame. */
	@:allow(gx.display.TileMap)
	private function __followTileset():Void
	{
		if (!tilesChanged) return;
		for (chunk in chunks)
		{
			if (chunk == null || chunk.dirty || chunk.nonEmptyCount <= 0) continue;
			if (!allTilesChanged && !usesChangedTile(chunk)) continue;
			chunk.dirty = true;
			chunk.streamBindingIndices.resize(0);
		}
		forgetTilesetChanges();
	}

	private function usesChangedTile(chunk:TileMapChunk):Bool
	{
		for (tileId in chunk.usedTiles)
		{
			var index = tileId >> 5;
			if (index < changedTiles.length && changedTiles[index] & (1 << (tileId & 31)) != 0) return true;
		}
		return false;
	}

	private function forgetTilesetChanges():Void
	{
		tilesChanged = allTilesChanged = false;
		changedTiles.resize(0);
	}
}

/** A streamed page that a layer has asked for. */
private class TileStreamUse
{
	public final binding:Int;
	/** Who sees it, and the look each last saw it in. */
	public final sights:Array<TileMapSight> = [];
	public final looks:Array<Int> = [];

	public function new(binding:Int)
	{
		this.binding = binding;
	}
}

@:dox(hide)
class TileMapChunk
{
	public var alphas:Float32Array;
	public var animatedCells:Array<TileAnimatedCell> = [];
	public var animationIds:Int32Array;
	public var animationPhaseOffsets:Float64Array;
	public var animationSpeedScales:Float64Array;
	public var chunkX:Int;
	public var chunkY:Int;
	public var dirty:Bool = true;
	public var flags:UInt8Array;
	public var chunkListIndex:Int = -1;
	public var nonEmptyCount:Int = 0;
	public var packetCount:Int = 0;
	public var prefersArrayPacking:Bool = false;
	public var packets:Array<TileRenderPacket> = [];
	/** The textures its tiles are drawn with that can be moved, and the `placementRevision` each had as it was laid out. */
	public var textures:Array<Texture> = [];
	public var placements:Array<Int> = [];
	public var streamBindingIndices:Array<Int> = [];
	/** Each tile it was made from, once, with all that its animations show, and those that have no picture yet. */
	public var usedTiles:Array<Int> = [];
	public var tileIds:Int32Array;
	public var tints:Int32Array;

	public function new(chunkX:Int, chunkY:Int, cellCount:Int)
	{
		this.chunkX = chunkX;
		this.chunkY = chunkY;
		tileIds = new Int32Array(cellCount);
		for (index in 0...cellCount)
		{
			tileIds[index] = -1;
		}
	}
}

@:dox(hide)
class TileAnimatedCell
{
	public var animationId:Int;
	public var cellIndex:Int;
	public var currentFrame:Int;
	public var phaseOffset:Float;
	public var speedScale:Float;
	public var tileId:Int;

	public function new(cellIndex:Int, tileId:Int, animationId:Int, phaseOffset:Float, speedScale:Float, currentFrame:Int)
	{
		setTo(cellIndex, tileId, animationId, phaseOffset, speedScale, currentFrame);
	}

	public function setTo(cellIndex:Int, tileId:Int, animationId:Int, phaseOffset:Float, speedScale:Float, currentFrame:Int):Void
	{
		this.cellIndex = cellIndex;
		this.tileId = tileId;
		this.animationId = animationId;
		this.phaseOffset = phaseOffset;
		this.speedScale = speedScale;
		this.currentFrame = currentFrame;
	}
}

@:dox(hide)
class TileRenderPacket
{
	public var indices:UInt16Array;
	public var indexCount:Int;
	public var localVertices:Float32Array;
	public var quadCount:Int;
	public var quadCapacity:Int;
	public var textureInfo:BatchTextureInfo;
	public var transformedVertices:Float32Array;
	public var vertexCount:Int;

	public function new(textureInfo:BatchTextureInfo, quadCount:Int)
	{
		this.textureInfo = new BatchTextureInfo(textureInfo.mode);
		quadCapacity = 0;
		reset(textureInfo, quadCount);
	}

	public function reset(textureInfo:BatchTextureInfo, quadCount:Int):Void
	{
		// Build groups are scratch objects reused across chunks. A cached packet must own its descriptor and selectors.
		this.textureInfo.mode = textureInfo.mode;
		this.textureInfo.texture = textureInfo.texture;
		this.textureInfo.arrayFamily = textureInfo.arrayFamily;
		this.quadCount = quadCount;
		vertexCount = quadCount * 4;
		indexCount = quadCount * 6;
		if (quadCapacity < quadCount)
		{
			quadCapacity = quadCount;
			var vertexCapacity = quadCapacity * 4;
			localVertices = new Float32Array(vertexCapacity * gx.rendering.VertexData.ELEMENTS_PER_VERTEX);
			transformedVertices = new Float32Array(vertexCapacity * gx.rendering.VertexData.ELEMENTS_PER_VERTEX);
			indices = new UInt16Array(quadCapacity * 6);
		}
		if (this.textureInfo.mode == gx.rendering.TextureBatchMode.TEXTURE_ARRAY)
		{
			if (this.textureInfo.selectorData == null || this.textureInfo.selectorData.length < vertexCount)
			{
				this.textureInfo.selectorData = new Float32Array(vertexCount);
			}
			this.textureInfo.selectorCount = vertexCount;
		}
		else
		{
			this.textureInfo.selectorData = null;
			this.textureInfo.selectorCount = 0;
		}
	}
}

private final class TileMapLayerMaterialProxyMesh extends Mesh
{
	private var onMaterialChanged:Void->Void;

	public function new(onMaterialChanged:Void->Void)
	{
		super(new VertexData(), new IndexData(), new Material());
		this.onMaterialChanged = onMaterialChanged;
		interactive = false;
		visible = false;
	}

	public override function dispose():Void
	{
		onMaterialChanged = null;
		super.dispose();
	}

	public override function setMaterialChanged():Void
	{
		if (onMaterialChanged != null) onMaterialChanged();
	}
}
