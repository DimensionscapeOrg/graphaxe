package gx.runtime;

/**
 * Selects how a window should enter fullscreen.
 */
enum abstract FullScreenMode(String) from String to String
{
	/** Keep the window in normal windowed mode. */
	public var WINDOWED = "windowed";

	/** Use desktop or borderless fullscreen at the current desktop display mode. */
	public var DESKTOP = "desktop";

	/** Request exclusive monitor mode switching when the host platform supports it. */
	public var EXCLUSIVE = "exclusive";

	/**
	 * Returns `true` when the value is one of the supported fullscreen modes.
	 *
	 * @param value The candidate fullscreen mode.
	 * @return `true` when the value is valid.
	 */
	public static inline function isValid(value:FullScreenMode):Bool
	{
		return value == WINDOWED || value == DESKTOP || value == EXCLUSIVE;
	}
}
