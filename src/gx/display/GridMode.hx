package gx.display;

import gx.math.Rectangle;

/**
 * Image geometry mode used to build optional grid-based image meshes.
 */
enum GridMode
{
	/** Uses a normal four-vertex textured quad. */
	None;

	/**
	 * Uses scale-9 geometry.
	 *
	 * @param grid Scale-9 rectangle in the image's local unscaled frame space.
	 */
	Scale9(grid:Rectangle);

	/**
	 * Uses scale-9 geometry while repeating the scalable center bands instead of stretching them.
	 *
	 * `repeatCenterX` repeats the center column horizontally, affecting the top-center,
	 * middle-center, and bottom-center slices. `repeatCenterY` repeats the center row vertically,
	 * affecting the left-middle, middle-center, and right-middle slices.
	 *
	 * @param grid Scale-9 rectangle in the image's local unscaled frame space.
	 * @param repeatCenterX Whether the center column should repeat horizontally.
	 * @param repeatCenterY Whether the center row should repeat vertically.
	 */
	Scale9Tiled(grid:Rectangle, repeatCenterX:Bool, repeatCenterY:Bool);

	/**
	 * Repeats the texture over a tile grid anchored in local image space.
	 *
	 * @param tileGrid Tile anchor rectangle in local image space. `x`/`y` shift the repeat phase,
	 * and `width`/`height` define the repeated tile size before any parent transform scaling.
	 */
	Tile(tileGrid:Rectangle);
}
