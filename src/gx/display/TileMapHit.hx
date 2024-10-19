package gx.display;

/**
 * Result object returned by tile-picking APIs.
 */
class TileMapHit
{
	/** Layer that owns the hit tile. */
	public var layer:TileMapLayer;
	/** Tile identifier stored at the hit location. */
	public var tileId:Int;
	/** Tile x-coordinate in layer space. */
	public var tileX:Int;
	/** Tile y-coordinate in layer space. */
	public var tileY:Int;

	/**
	 * Creates a tile-hit result.
	 *
	 * @param layer Hit layer.
	 * @param tileX Tile x-coordinate.
	 * @param tileY Tile y-coordinate.
	 * @param tileId Tile identifier.
	 */
	public function new(?layer:TileMapLayer, tileX:Int = 0, tileY:Int = 0, tileId:Int = -1)
	{
		setTo(layer, tileX, tileY, tileId);
	}

	/**
	 * Resets the hit result to an empty state.
	 *
	 * @return This hit object for reuse.
	 */
	public function reset():TileMapHit
	{
		return setTo(null, 0, 0, -1);
	}

	/**
	 * Updates the hit result in place.
	 *
	 * @param layer Hit layer.
	 * @param tileX Tile x-coordinate.
	 * @param tileY Tile y-coordinate.
	 * @param tileId Tile identifier.
	 * @return This hit object for reuse.
	 */
	public function setTo(layer:TileMapLayer, tileX:Int, tileY:Int, tileId:Int):TileMapHit
	{
		this.layer = layer;
		this.tileX = tileX;
		this.tileY = tileY;
		this.tileId = tileId;
		return this;
	}
}
