package gx.display;

/**
 * Controls how tilemap packets are submitted to the renderer.
 *
 * `AUTO` suits nearly every map. The others are for a map that was measured, and does better one way.
 */
enum abstract TileMapRenderMode(String) from String to String
{
	/**
	 * `SHARED`, unless more tiles are in view than one draw holds, which is 16,383. Then it is `DIRECT`, because so many take
	 * more time to copy than the draws do that sharing saves. A view does as its tilemap's mode says.
	 */
	var AUTO = "auto";
	/** The map draws itself: a draw for each chunk in view, layer and texture. What is before it and after it can't share one. */
	var DIRECT = "direct";
	/** The tiles share draws with one another and with what is round the map, as far as their textures let them. */
	var SHARED = "shared";
}
