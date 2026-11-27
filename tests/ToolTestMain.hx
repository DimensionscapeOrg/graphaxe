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
		runner.addCase(new cases.text.FontFileNamesTest());
		// Writing ZLIB-supercompressed KTX2 needs zlib, which the browser runtime suite lacks
		runner.addCase(new cases.textures.Ktx2SupercompressionTest());
		Report.create(runner);
		runner.run();
	}
}
