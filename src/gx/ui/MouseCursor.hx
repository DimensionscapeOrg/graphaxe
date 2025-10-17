package gx.ui;

import gx.display.BitmapData;

/**
 * Canonical Graphaxe mouse cursor values.
 *
 * `CUSTOM` is part of the public API surface so callers can describe a bitmap-backed
 * cursor in Graphaxe terms. The current Lime backend used by this repo only exposes
 * the generic native `CUSTOM` cursor slot, so bitmap payload application remains a
 * backend concern for future work.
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
