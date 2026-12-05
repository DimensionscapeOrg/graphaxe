package;

import utest.Runner;
import utest.ui.text.PrintReport;

/**
 * Tests of known faults: each fails until what it shows is mended, so they aren't in the normal run (`haxe test-faults.hxml`).
 * One that passes belongs with the others, under `cases`.
 */
class FaultTestMain {
	public static function main():Void {
		var runner = new Runner();
		runner.addCases(faults);
		new PrintReport(runner);
		runner.run();
	}
}
