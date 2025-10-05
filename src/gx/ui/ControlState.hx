package gx.ui;

/**
 * Visual state used by themeable interactive controls.
 */
abstract ControlState(String) from String to String
{
	/** Default enabled state. */
	public static inline final UP:ControlState = "up";
	/** Hovered state. */
	public static inline final OVER:ControlState = "over";
	/** Pressed state. */
	public static inline final DOWN:ControlState = "down";
	/** Disabled state. */
	public static inline final DISABLED:ControlState = "disabled";
	/** Selected default state. */
	public static inline final SELECTED_UP:ControlState = "selectedUp";
	/** Selected hovered state. */
	public static inline final SELECTED_OVER:ControlState = "selectedOver";
	/** Selected pressed state. */
	public static inline final SELECTED_DOWN:ControlState = "selectedDown";
	/** Selected disabled state. */
	public static inline final SELECTED_DISABLED:ControlState = "selectedDisabled";

	/** @return `true` when the state is one of the selected variants. */
	public static inline function isSelected(state:ControlState):Bool
	{
		return state == SELECTED_UP || state == SELECTED_OVER || state == SELECTED_DOWN || state == SELECTED_DISABLED;
	}

	/**
	 * Resolves a control state from interaction flags.
	 *
	 * @param selected Whether the control is selected.
	 * @param enabled Whether the control is enabled.
	 * @param over Whether the pointer is hovering.
	 * @param down Whether the pointer is pressed.
	 * @return Resolved visual state.
	 */
	public static inline function resolve(selected:Bool, enabled:Bool, over:Bool, down:Bool):ControlState
	{
		if (!enabled) return selected ? SELECTED_DISABLED : DISABLED;
		if (down) return selected ? SELECTED_DOWN : DOWN;
		if (over) return selected ? SELECTED_OVER : OVER;
		return selected ? SELECTED_UP : UP;
	}
}
