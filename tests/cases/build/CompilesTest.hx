package cases.build;

import sys.io.Process;
import utest.Assert;
import utest.Test;

/** What no other test builds: options of the renderer that leave parts of it out. */
class CompilesTest extends Test {
	static inline final OUT = "bin/test/compiles";

	/** Without the blend modes that read what is behind them, everything else is there still. */
	@:timeout(300000)
	public function testWithoutAdvancedCompositing():Void
		built(["-js", '$OUT/plain.js', "-D", "html5", "-D", "disable_advanced_compositing", "--no-output", "gx.runtime.GraphaxeRuntime"]);

	function built(how:Array<String>, ?pos:haxe.PosInfos):Bool {
		var haxe = new Process("haxe", ["-cp", "src", "-lib", "lime", "-lib", "emitter", "-D", "graphaxe_generated_project_runtime"].concat(how));
		// One after the other, or it would wait for whoever reads the second
		var errors = haxe.stderr.readAll().toString(), code = haxe.exitCode();
		haxe.close();
		return Assert.equals(0, code, errors, pos);
	}
}
