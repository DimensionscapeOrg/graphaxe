package;

import utest.Runner;
import utest.ui.Report;

/**
 * The runtime tests that need neither a browser nor a graphics card, on Neko (`haxe test-logic.hxml`). They are part of
 * `RuntimeTestMain` too. Here they take seconds, and so does each change hxmutate makes (`hxmutate-logic.json`).
 */
class LogicTestMain
{
	public static function main():Void
	{
		var runner = new Runner();
		runner.addCase(new cases.display.AnimationTest());
		runner.addCase(new cases.display.ChildListTest());
		runner.addCase(new cases.display.DisplayObjectSizeTest());
		runner.addCase(new cases.display.HitTestScaleTest());
		runner.addCase(new cases.assets.FileLoadErrorTest());
		runner.addCase(new cases.build.ToolProcessTest());
		runner.addCase(new cases.textures.TextureStreamBytesTest());
		runner.addCase(new cases.display.LocalMatrixTest());
		runner.addCases(cases.errors);
		runner.addCases(cases.events);
		runner.addCases(cases.geom);
		runner.addCases(cases.math);
		runner.addCases(cases.motion);
		runner.addCases(cases.utils);
		Report.create(runner);
		runner.run();
	}
}
