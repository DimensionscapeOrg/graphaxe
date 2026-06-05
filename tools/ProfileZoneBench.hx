package;

import gx.telemetry.Profile;
import gx.telemetry._internal.ZoneRecorder;

/**
 * Measures the cost of `Profile.begin` and `Profile.end` with recording on and off.
 *
 * Build and run with `haxe tools/profile-zone-bench.hxml`. Targets: 1,000,000 pairs in under 0.2 s with recording
 * on, and under 0.01 s with it off.
 */
class ProfileZoneBench
{
	static final ZONE:Int = Profile.zone("bench.zone");
	static inline final PAIRS:Int = 1000000;

	static function main():Void
	{
		ZoneRecorder.setActive(false);
		var off = run();
		ZoneRecorder.setActive(true);
		var on = run();
		Sys.println("Profile zones, " + PAIRS + " begin/end pairs:");
		Sys.println("  recording off: " + format(off) + " s (" + format(off / PAIRS * 1e9) + " ns per pair)");
		Sys.println("  recording on:  " + format(on) + " s (" + format(on / PAIRS * 1e9) + " ns per pair)");
	}

	static function run():Float
	{
		var start = haxe.Timer.stamp();
		for (index in 0...PAIRS)
		{
			Profile.begin(ZONE);
			Profile.end(ZONE);
			// The recorder keeps at most MAX_ZONES_PER_FRAME zones per frame; end a "frame" regularly.
			if (index & 1023 == 1023) ZoneRecorder.takeFramePayload();
		}
		return haxe.Timer.stamp() - start;
	}

	static function format(value:Float):String
	{
		return Std.string(Math.round(value * 1000) / 1000);
	}
}
