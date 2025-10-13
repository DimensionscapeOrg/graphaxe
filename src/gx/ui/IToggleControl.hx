package gx.ui;

/**
 * Minimal contract shared by toggle-style controls.
 */
interface IToggleControl
{
	/** Whether the control is enabled. */
	public var enabled(get, set):Bool;
	/** Whether the control is selected. */
	public var selected(get, set):Bool;
}
