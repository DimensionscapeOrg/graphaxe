package gx.textures;

/**
 * Change payload dispatched by {@link Tileset}.
 *
 * Tilesets broadcast these payloads through `Event.CHANGE` whenever tile textures, tile ranges,
 * animations, or bound source mappings change in a way that can affect `TileMap` rendering.
 */
class TilesetChange
{
	/** Tileset that emitted the change. */
	public var tileset(default, null):Tileset;
	/** Snapshot of the tileset content revision at dispatch time. */
	public var contentRevision(default, null):Int;
	/** First affected tile id, or `0` when the change is broad. */
	public var firstTileId(default, null):Int;
	/** Snapshot of the tileset layout revision at dispatch time. */
	public var layoutRevision(default, null):Int;
	/** Whether tile-id layout assumptions changed. */
	public var layoutChanged(default, null):Bool;
	/** Number of affected tile ids, or `0` when the change is broad. */
	public var tileCount(default, null):Int;

	/**
	 * Creates a tileset change payload.
	 *
	 * Higher-level code normally receives payloads from {@link Tileset} events rather than
	 * constructing them directly.
	 */
	@:allow(gx.textures.Tileset)
	private function new(tileset:Tileset, firstTileId:Int, tileCount:Int, layoutChanged:Bool)
	{
		this.tileset = tileset;
		this.firstTileId = firstTileId >= 0 ? firstTileId : 0;
		this.tileCount = tileCount > 0 ? tileCount : 0;
		this.layoutChanged = layoutChanged;
		this.contentRevision = tileset != null ? tileset.contentRevision : 0;
		this.layoutRevision = tileset != null ? tileset.layoutRevision : 0;
	}
}
