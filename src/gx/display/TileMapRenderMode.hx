package gx.display;

/**
 * Controls how tilemap packets are submitted to the renderer.
 *
 * `AUTO` currently resolves to the tilemap's direct packet-submission path. Use `SHARED` when a
 * tilemap or tilemap view needs to merge with surrounding display-object batches.
 */
enum abstract TileMapRenderMode(String) from String to String
{
	/** Uses the engine default for the owning tilemap or view. */
	var AUTO = "auto";
	/** Submits tile packets directly without routing them through the shared scene batcher. */
	var DIRECT = "direct";
	/** Routes tile packets through the shared scene batcher so they may merge with surrounding draws. */
	var SHARED = "shared";
}
