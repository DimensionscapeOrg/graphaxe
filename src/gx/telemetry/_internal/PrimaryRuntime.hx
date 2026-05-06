#if telemetry
package gx.telemetry._internal;

/**
 * Picks the one runtime whose router sends process-wide data: zones, native samples and link statistics.
 *
 * The first router to claim the role while it has an active sink becomes the owner, and keeps it until it
 * closes, even through a link reconnect.
 */
@:dox(hide)
class PrimaryRuntime
{
	/** The owning router, or null. */
	public static var owner(default, null):TelemetryRouter = null;

	/** @return `true` when `router` is (or has just become) the owner. */
	public static function claim(router:TelemetryRouter):Bool
	{
		if (router == null) return false;
		if (owner == router) return true;
		if (owner == null && router.hasSinks())
		{
			owner = router;
			ZoneRecorder.resendNames();
			return true;
		}
		return false;
	}

	public static function release(router:TelemetryRouter):Void
	{
		if (router == null || owner != router) return;
		owner = null;
		ZoneRecorder.setActive(false);
	}
}
#end
