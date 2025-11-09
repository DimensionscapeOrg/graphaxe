package gx.ui._internal;

@:dox(hide)
abstract PressState(String) from String to String
{
	public static inline final UP:PressState = "up";
	public static inline final OVER:PressState = "over";
	public static inline final DOWN:PressState = "down";
	public static inline final DISABLED:PressState = "disabled";
}
