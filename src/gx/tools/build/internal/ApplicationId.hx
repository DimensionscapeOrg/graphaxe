package gx.tools.build.internal;

/**
 * The application id a mobile build is published under: Lime writes the project's
 * `packageName` into an Android manifest's `package` and an iOS bundle's identifier.
 *
 * A desktop or web build takes any name, so a project that never set one has its
 * main class there (`Main`). Android refuses that at its manifest merge, deep in
 * Gradle; this says so before anything is compiled, and says how to set one.
 */
@:dox(hide)
class ApplicationId
{
	/**
	 * Why `value` cannot be the application id for `target`, or null if it can, or
	 * if `target` does not need one.
	 *
	 * Android: two segments or more, separated by dots, each a letter followed by
	 * letters, digits or underscores. iOS: letters, digits, hyphens and dots.
	 */
	public static function problem(value:String, target:String):String
	{
		if (target == null) return null;
		switch (target.toLowerCase())
		{
			case "android":
				if (value == null || value.length == 0) return "it is empty";
				var segments = value.split(".");
				if (segments.length < 2) return "it needs at least two segments separated by a dot";
				var segment = ~/^[A-Za-z][A-Za-z0-9_]*$/;
				for (part in segments)
				{
					if (!segment.match(part))
					{
						return part.length == 0 ? "it has an empty segment" : "its segment \"" + part
							+ "\" does not start with a letter or holds characters other than letters, digits and underscores";
					}
				}
				return null;
			case "ios":
				if (value == null || value.length == 0) return "it is empty";
				if (!~/^[A-Za-z0-9.\-]+$/.match(value)) return "it holds characters other than letters, digits, hyphens and dots";
				return null;
			default:
				return null;
		}
	}

	/** Throws a `BuildError` naming the fix when `value` cannot be the application id for `target`. */
	public static function require(value:String, target:String):Void
	{
		var reason = problem(value, target);
		if (reason == null) return;
		throw new BuildError("A " + target + " build needs an application id such as \"com.example.game\", and this project's is \""
			+ (value != null ? value : "") + "\": " + reason + ". A project that sets none takes its main class's name. Set one in Graphaxe.hx with "
			+ "`.packageName(\"com.example.game\")`.");
	}
}
