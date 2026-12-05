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
		var known = #if (vulkan && !faults) support.VulkanKnown.TESTS #else new Array<String>() #end;
		var ran = [], failed = [];
		runner.onProgress.add(at -> {
			var name = at.result.cls + "." + at.result.method;
			if (at.result.pack != "") name = at.result.pack + "." + name;
			ran.push(name);
			for (one in at.result.assertations) switch (one) {
				case Success(_) | Ignore(_) | Warning(_):
				default: if (!failed.contains(name)) failed.push(name);
			}
		});
		// The report comes at the end: this tells where it is, should it stop halfway
		runner.onTestStart.add(test -> {
			began = haxe.Timer.stamp();
			Sys.print(Type.getClassName(Type.getClass(test.fixture.target)) + "." + test.fixture.method);
			Sys.stdout().flush();
		});
		runner.onTestComplete.add(_ -> {
			Sys.println(" " + Math.round((haxe.Timer.stamp() - began) * 10) / 10 + " s");
			support.GlRig.closeLeft();
		});
		// Tests that are only for a browser assert nothing here, which isn't a failure
		new PrintReport(runner).setHandler(report -> {
			Sys.println(report.getResults());
			var others = failed.filter(name -> !known.contains(name)), mended = known.filter(name -> ran.contains(name) && !failed.contains(name));
			for (name in others) Sys.println("Failed: " + name);
			for (name in mended) Sys.println("Passes now, so take it out of VulkanKnown: " + name);
			if (failed.length > others.length) Sys.println((failed.length - others.length) + " that are known to fail did.");
			Sys.println(others.length > 0 ? "Some tests failed." : known.length > 0 ? "No other test failed." : "No test failed.");
			Sys.exit(others.length > 0 ? 1 : 0);
		});
		runner.run();
	}
}
