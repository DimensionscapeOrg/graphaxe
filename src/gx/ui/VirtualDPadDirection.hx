package gx.ui;

/**
 * Where a `VirtualDPad` points: `NONE`, one of four directions, or, when the pad allows diagonals, two of them at
 * once (`UP | LEFT`). The values are bits, so `direction.has(UP)` asks whether up is part of it.
 */
enum abstract VirtualDPadDirection(Int) from Int to Int
{
	/** Not pressed, or the thumb is in the dead zone at the centre. */
	var NONE = 0;
	/** Up. */
	var UP = 1;
	/** Down. */
	var DOWN = 2;
	/** Left. */
	var LEFT = 4;
	/** Right. */
	var RIGHT = 8;

	/** The four directions, in the order up, down, left, right. */
	public static final ALL:Array<VirtualDPadDirection> = [UP, DOWN, LEFT, RIGHT];

	/** Whether this direction includes `direction` (for a diagonal, either of its two). */
	public inline function has(direction:VirtualDPadDirection):Bool
	{
		return direction != NONE && (this & (direction : Int)) == (direction : Int);
	}

	/** Horizontal component: -1 for left, 1 for right, else 0. */
	public inline function getX():Int
	{
		return (this & 8) != 0 ? 1 : ((this & 4) != 0 ? -1 : 0);
	}

	/** Vertical component, down positive as on screen: -1 for up, 1 for down, else 0. */
	public inline function getY():Int
	{
		return (this & 2) != 0 ? 1 : ((this & 1) != 0 ? -1 : 0);
	}

	@:op(A | B) private static function or(a:VirtualDPadDirection, b:VirtualDPadDirection):VirtualDPadDirection;

	/** A readable name, such as `"up"` or `"up+left"`. */
	public function toString():String
	{
		if (this == 0) return "none";
		var parts:Array<String> = [];
		if ((this & 1) != 0) parts.push("up");
		if ((this & 2) != 0) parts.push("down");
		if ((this & 4) != 0) parts.push("left");
		if ((this & 8) != 0) parts.push("right");
		return parts.join("+");
	}
}
