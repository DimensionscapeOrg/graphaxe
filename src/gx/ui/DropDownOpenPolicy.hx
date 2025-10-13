package gx.ui;

/**
 * Placement policy used when a {@link DropDown} opens its popup list.
 */
abstract DropDownOpenPolicy(String) from String to String
{
	/** Choose the side with the best available room. */
	public static inline final AUTO:DropDownOpenPolicy = "auto";
	/** Always open above the control when possible. */
	public static inline final TOP:DropDownOpenPolicy = "top";
	/** Always open below the control when possible. */
	public static inline final BOTTOM:DropDownOpenPolicy = "bottom";

	/**
	 * Validates a candidate dropdown open policy.
	 *
	 * @param value The value to test.
	 * @return `true` when the value is one of the built-in policies.
	 */
	public static inline function isValid(value:DropDownOpenPolicy):Bool
	{
		return value == AUTO || value == TOP || value == BOTTOM;
	}
}
