package;

import cases.text.FontTest;
import utest.Runner;
import utest.ui.Report;

class FontResolutionTestMain
{
	public static function main():Void
	{
		var runner = new Runner();
		runner.addCase(new FontTest(), "setup", "teardown", "test", ~/testMissingExplicitSourceIsNeverCachedAsFallback$/);
		Report.create(runner);
		runner.run();
	}
}
