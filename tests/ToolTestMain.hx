package;

import utest.Runner;
import utest.ui.Report;

/** Build-tool tests. They need `sys`, so they run on the interpreter (`haxe test-tools.hxml`). */
class ToolTestMain
{
	public static function main():Void
	{
		var runner = new Runner();
		runner.addCases(cases.build);
		runner.addCase(new cases.text.GlyphAccentEncodingTest());
		Report.create(runner);
		runner.run();
	}
}
