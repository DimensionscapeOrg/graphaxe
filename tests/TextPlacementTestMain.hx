package;

import utest.Runner;
import utest.ui.text.PrintReport;

/**
 * Native text placement (glyphs on device pixels), run in headless Chrome with
 * -D graphaxe_native_text_placement selecting the native branch: `haxe test-text-placement.hxml`.
 */
class TextPlacementTestMain
{
	public static function main():Void
	{
		var runner = new Runner();
		runner.addCase(new cases.text.TextDevicePlacementTest());
		new PrintReport(runner);
		runner.run();
	}
}
