#if crossbyte
package gx.telemetry._internal.link;

import crossbyte.core.Application;
import crossbyte.core.HostApplication;

/**
 * Shares the process's one Crossbyte application between the profiler link and the companion.
 *
 * A process can hold only one Crossbyte application (a second one throws), and the app may already have its
 * own. Graphaxe creates one only when none exists, and only then advances it.
 */
@:dox(hide)
class CrossbyteHost
{
	private static var ownHost:GraphaxeCrossbyteHost;
	private static var checked:Bool = false;
	private static var lastAdvanceSeconds:Float = 0.0;

	/** Makes sure a Crossbyte application exists. Creates Graphaxe's own only if the process has none. */
	public static function ensure():Void
	{
		if (checked) return;
		checked = true;
		if (Application.application == null) ownHost = new GraphaxeCrossbyteHost();
	}

	/** Advances Crossbyte if Graphaxe owns it. An application the app made itself is advanced by the app. */
	public static function advance():Void
	{
		ensure();
		if (ownHost == null) return;
		var now = gx.utils.TimeTools.nowSeconds();
		var delta = lastAdvanceSeconds > 0.0 ? now - lastAdvanceSeconds : 0.0;
		lastAdvanceSeconds = now;
		ownHost.advance(delta, 0.0);
	}

	/**
	 * Gives Crossbyte a few short polls to write out what was just sent. Used at shutdown, when the process would
	 * otherwise exit with the last records (session end) still in a socket's output buffer.
	 */
	public static function drain():Void
	{
		if (ownHost == null) return;
		for (_ in 0...5) ownHost.advance(0.0, 0.01);
	}
}

@:dox(hide)
private class GraphaxeCrossbyteHost extends HostApplication
{
	public function new()
	{
		super();
	}
}
#end
