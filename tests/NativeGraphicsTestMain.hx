package;

import lime.app.Application;
import lime.ui.Window;
import support.NativeGl;
import utest.Runner;
import utest.ui.text.PrintReport;

/** The texture and rendering tests with a real graphics driver: `tests/native/graphics/project.xml`. */
class NativeGraphicsTestMain extends Application {
	var begun = false;

	override public function update(deltaTime:Int):Void {
		if (begun || window == null) return;
		begun = true;
		if (!NativeGl.begin(window)) {
			Sys.println("There is no " + #if vulkan "Vulkan" #else "OpenGL" #end + " here, so nothing was tested.");
			Sys.exit(2);
		}
		Sys.println(NativeGl.described());
		var runner = new Runner(), some = Sys.getEnv("TESTS"), began = 0.0;
		if (some != null && some != "") @:privateAccess runner.globalPattern = new EReg(some, "");
		#if faults
		runner.addCases(faults);
		#else
		runner.addCases(cases.textures);
		runner.addCases(cases.rendering);
		#end
		var failed = false;
		runner.onProgress.add(at -> for (one in at.result.assertations) switch (one) {
			case Success(_) | Ignore(_) | Warning(_):
			default: failed = true;
		});
		// The report comes at the end: this tells where it is, should it stop halfway
		runner.onTestStart.add(test -> {
			began = haxe.Timer.stamp();
			Sys.print(Type.getClassName(Type.getClass(test.fixture.target)) + "." + test.fixture.method);
			Sys.stdout().flush();
		});
		runner.onTestComplete.add(_ -> Sys.println(" " + Math.round((haxe.Timer.stamp() - began) * 10) / 10 + " s"));
		// Tests that are only for a browser assert nothing here, which isn't a failure
		new PrintReport(runner).setHandler(report -> {
			Sys.println(report.getResults());
			Sys.println(failed ? "Some tests failed." : "No test failed.");
			Sys.exit(failed ? 1 : 0);
		});
		runner.run();
	}
}
