package cases.build;

import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;
import sys.io.Process;
import utest.Assert;
import utest.Test;

/** What no other test builds: options of the renderer that leave parts of it out, and the C++ that Graphaxe brings along. */
class CompilesTest extends Test {
	static inline final OUT = "bin/test/compiles";

	/** Without the blend modes that read what is behind them, everything else is there still. */
	@:timeout(300000)
	public function testWithoutAdvancedCompositing():Void
		built(["-js", '$OUT/plain.js', "-D", "html5", "-D", "disable_advanced_compositing", "--no-output", "gx.runtime.GraphaxeRuntime"]);

	/** hxcpp runs in a folder of its own, so it has to be told where Graphaxe is from the root on, however `-cp` was written. */
	@:timeout(300000)
	public function testItsOwnCppIsFoundByARelativePath():Void {
		if (!built(["-cpp", '$OUT/cpp', "-D", "windows", "-D", "no-compilation", "gx.system.System"])) return;
		var includes = ~/<include name="([^"]*project\/(system|nanovg)\/Build\.xml)"/, xml = File.getContent('$OUT/cpp/Build.xml'), found = 0;
		while (includes.match(xml)) {
			var path = includes.matched(1);
			Assert.isTrue(Path.isAbsolute(path) && FileSystem.exists(path), path);
			found++;
			xml = includes.matchedRight();
		}
		Assert.isTrue(found > 0, "No C++ of its own is in it");
	}

	function built(how:Array<String>, ?pos:haxe.PosInfos):Bool {
		var haxe = new Process("haxe", ["-cp", "src", "-lib", "lime", "-lib", "emitter", "-D", "graphaxe_generated_project_runtime"].concat(how));
		// One after the other, or it would wait for whoever reads the second
		var errors = haxe.stderr.readAll().toString(), code = haxe.exitCode();
		haxe.close();
		return Assert.equals(0, code, errors, pos);
	}
}
