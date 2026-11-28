package gx.ui;

import gx.display.BitmapData;

/**
 * Canonical Graphaxe mouse cursor values.
 *
 * `CUSTOM` is a picture: its pixels, and the point in it that clicks. Most platforms show one of up to 32 by 32 pixels
 * as it is. Where there is no mouse, or the picture can't be had, the default cursor shows.
 */
enum MouseCursor
{
	AUTO;
	DEFAULT;
	POINTER;
	CROSSHAIR;
	MOVE;
	RESIZE_NESW;
	RESIZE_NS;
	RESIZE_NWSE;
	RESIZE_WE;
	TEXT;
	WAIT;
	WAIT_ARROW;
	CUSTOM(bitmapData:BitmapData, hotSpotX:Int, hotSpotY:Int);
}
