package gx.display;

/**
 * Per-tile transform flags used by {@link TileMapLayer}.
 */
enum abstract TileFlags(Int) from Int to Int
{
	/** No transform flags. */
	public static inline var NONE:TileFlags = 0;
	/** Mirror the tile horizontally. */
	public static inline var FLIP_X:TileFlags = 1;
	/** Mirror the tile vertically. */
	public static inline var FLIP_Y:TileFlags = 1 << 1;
	/** Rotate the tile 90 degrees clockwise. */
	public static inline var ROTATE_90:TileFlags = 1 << 2;
	/** Rotate the tile 180 degrees. */
	public static inline var ROTATE_180:TileFlags = 1 << 3;
	/** Rotate the tile 270 degrees clockwise. */
	public static inline var ROTATE_270:TileFlags = 1 << 4;

	/**
	 * Normalizes a raw bitfield to the supported transform combination.
	 *
	 * Only one rotation flag is preserved at a time.
	 *
	 * @param value Raw flag bitfield.
	 * @return Normalized tile flags.
	 */
	public static function normalize(value:Int):TileFlags
	{
		var normalized = value & (FLIP_X | FLIP_Y);
		if ((value & ROTATE_270) != 0) normalized |= ROTATE_270;
		else if ((value & ROTATE_180) != 0) normalized |= ROTATE_180;
		else if ((value & ROTATE_90) != 0) normalized |= ROTATE_90;
		return cast normalized;
	}

	/**
	 * Checks whether this flag set contains a mask.
	 *
	 * @param mask Flags to test for.
	 * @return `true` when any bits from the mask are set.
	 */
	public inline function has(mask:TileFlags):Bool
	{
		return (this & mask) != 0;
	}
}
