package;

import utest.Runner;
import utest.ui.text.PrintReport;

/**
 * Runtime tests. They need a browser (canvas text measurement, Lime's html5 backend), so they compile to
 * JavaScript and run in headless Chrome through `tests/run-browser.js` (`haxe test-runtime.hxml`). Text tests
 * that need `sys` run in `ToolTestMain`.
 */
class RuntimeTestMain
{
	public static function main():Void
	{
		var runner = new Runner();
		runner.addCases(cases.assets);
		runner.addCases(cases.audio);
		runner.addCases(cases.display);
		runner.addCases(cases.errors);
		runner.addCases(cases.events);
		runner.addCases(cases.filters);
		runner.addCases(cases.geom);
		runner.addCases(cases.math);
		runner.addCases(cases.motion);
		runner.addCases(cases.rendering);
		runner.addCases(cases.runtime);
		runner.addCases(cases.system);
		runner.addCase(new cases.text.BitmapFontSmoothingTest());
		runner.addCase(new cases.text.FontTest());
		runner.addCase(new cases.text.GlyphPagesFillTest());
		runner.addCase(new cases.text.GlyphPrewarmTest());
		runner.addCase(new cases.text.GlyphBackingLifetimeTest());
		runner.addCase(new cases.text.GlyphTextureTreeTest());
		runner.addCase(new cases.text.MiniFontLettersTest());
		runner.addCase(new cases.text.SharedGlyphTextureTest());
		runner.addCase(new cases.text.StyleSheetTest());
		runner.addCase(new cases.text.TextAppearanceTest());
		runner.addCase(new cases.text.TextDevicePlacementTest());
		runner.addCase(new cases.text.TextEngineValueObjectTest());
		runner.addCase(new cases.text.TextExtensionValueObjectTest());
		runner.addCase(new cases.text.TextFieldInputTest());
		runner.addCase(new cases.text.TextFieldSizingTest());
		runner.addCase(new cases.text.TextIncrementalTest());
		runner.addCase(new cases.text.TextInputTypeTest());
		runner.addCase(new cases.text.TextModelValueObjectTest());
		runner.addCase(new cases.text.TextPresentationTest());
		runner.addCase(new cases.text.TextQuadEmissionTest());
		runner.addCase(new cases.text.TextRecompositionTest());
		runner.addCase(new cases.text.TextShapingAndEventTest());
		runner.addCase(new cases.text.TextStrokeTest());
		runner.addCases(cases.textures);
		runner.addCases(cases.ui);
		runner.addCases(cases.utils);
		// Else what follows a test that threw would be drawn by its renderer
		runner.onTestComplete.add(_ -> support.GlRig.closeLeft());
		// The report goes to the console; run-browser.js prints it and takes the exit code from its "(success: ...)" line.
		new PrintReport(runner);
		runner.run();
	}
}
