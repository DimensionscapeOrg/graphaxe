package;

import utest.Runner;
import utest.ui.Report;

class TestMain
{
	public static function main():Void
	{
		var runner = new Runner();
		runner.addCases(cases);
		Report.create(runner);
		runner.run();
	}
}
