package gx.tools.build.internal;

/**
 * Lime's `test` starts a Windows build by its bare file name through cmd, from the
 * build's bin folder. cmd does not search the current folder wherever
 * `NoDefaultCurrentDirectoryInExePath` is set (coding agents' shells set it), so the
 * launch fails with "'<app>.exe' is not recognized". `graphaxe test windows` builds
 * with Lime instead and starts the executable by its full path.
 */
@:dox(hide)
class WindowsTestLaunch
{
	/** Lime flags that build something other than the native C++ executable. */
	private static final OTHER_TARGET_TYPES:Array<String> = ["-hl", "-hlc", "-neko", "-cppia", "-nodejs", "-java", "-uwp", "-winjs", "-air"];

	/** Whether `graphaxe test` should build and then start the executable itself. */
	public static function applies(target:String, passthrough:Array<String>, hostSystem:String):Bool
	{
		if (target == null || target.toLowerCase() != "windows" || hostSystem != "Windows") return false;
		for (argument in passthrough)
		{
			if (isArgumentsMarker(argument)) break;
			if (OTHER_TARGET_TYPES.indexOf(argument) >= 0) return false;
			// `--app-path=`, `--app-file=` and `--windows.output-directory=` move the executable; Lime knows where.
			if (StringTools.startsWith(argument, "--app-") || StringTools.startsWith(argument, "--windows.")) return false;
		}
		return true;
	}

	/** The arguments Lime would pass to the app: everything after `-args` or `--`. */
	public static function appArguments(passthrough:Array<String>):Array<String>
	{
		for (index in 0...passthrough.length)
		{
			if (isArgumentsMarker(passthrough[index])) return passthrough.slice(index + 1);
		}
		return [];
	}

	private static inline function isArgumentsMarker(argument:String):Bool
	{
		return argument == "-args" || argument == "--";
	}
}
