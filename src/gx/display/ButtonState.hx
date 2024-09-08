package gx.display;

/**
 * Visual interaction state used by {@link Button} and button-like timelines.
 */
abstract ButtonState(String) from String to String
{
	/** Default idle state. */
	public static inline final UP:ButtonState = "up";

	/** Pressed state. */
	public static inline final DOWN:ButtonState = "down";

	/** Hovered state. */
	public static inline final OVER:ButtonState = "over";

	/** Disabled state. */
	public static inline final DISABLED:ButtonState = "disabled";

	/**
	 * Checks whether a button state value is part of the supported Graphaxe set.
	 *
	 * @param state Button state to validate.
	 * @return `true` when the state is supported.
	 */
	public static inline function isValid(state:ButtonState):Bool
	{
		return state == UP || state == DOWN || state == OVER || state == DISABLED;
	}
}
