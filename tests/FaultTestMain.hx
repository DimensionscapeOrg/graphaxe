package;

import utest.Assert;
import utest.Runner;
import utest.Test;
import utest.ui.text.PrintReport;

/**
 * Tests of known faults: each fails until what it shows is mended, so they aren't in the normal run (`haxe test-faults.hxml`).
 * One that passes belongs with the others, under `cases`.
 */
class FaultTestMain {
	public static function main():Void {
		var runner = new Runner();
		runner.addCases(faults);
		// A run without any test fails
		if (runner.length == 0) runner.addCase(new NoKnownFault());
		new PrintReport(runner);
		runner.run();
	}
}

private class NoKnownFault extends Test {
	public function testThereIsNone():Void Assert.pass();
}
