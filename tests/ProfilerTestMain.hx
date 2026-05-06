package;

import utest.Runner;
import utest.ui.Report;

/**
 * Profiler unit tests. They live under `tests/profiler`, outside `tests/cases`, because they need
 * `-D telemetry` and must not touch Lime (see `test-profiler.hxml`).
 */
class ProfilerTestMain
{
	public static function main():Void
	{
		var runner = new Runner();
		runner.addCases(profiler);
		Report.create(runner);
		runner.run();
	}
}
