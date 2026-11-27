package gx.build;

/**
 * Which ways up a phone or tablet may show an app. Desktop and browser builds take no notice of it.
 */
abstract WindowOrientation(String) from String to String
{
	/** Whatever the device's own default is. */
	public static inline final AUTO:WindowOrientation = "auto";
	/** Either, turning as the device is turned. */
	public static inline final ALL:WindowOrientation = "all";
	/** Wide only, either way up. */
	public static inline final LANDSCAPE:WindowOrientation = "landscape";
	/** Tall only. */
	public static inline final PORTRAIT:WindowOrientation = "portrait";
}
