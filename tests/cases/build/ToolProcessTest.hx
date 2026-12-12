package cases.build;

import gx.tools.build.ToolMain;
import gx.tools.build.internal.ProcessTools;
import sys.io.File;
import utest.Assert;
import utest.Test;

/** Programs the build tools run, and the lock that keeps two builds of one project apart. */
class ToolProcessTest extends Test
{
	private var directory:String;

	public function setup():Void
	{
		directory = support.TemporaryFolder.make("process");
	}

	public function teardown():Void
	{
		support.TemporaryFolder.delete(directory);
	}

	@:timeout(60000)
	public function testAProcessMayWriteAsManyErrorsAsItLikes():Void
	{
		// Far more than a pipe holds, before the first line of output
		File.saveContent(directory + "/Noise.hx", 'class Noise {
	static function main() {
		var line = StringTools.rpad("", "e", 1000);
		for (_ in 0...500) Sys.stderr().writeString(line + "\\n");
		Sys.println("out");
		Sys.exit(3);
	}
}');
		var result = ProcessTools.capture("haxe", ["-cp", directory, "--run", "Noise"]);
		Assert.equals("out", StringTools.trim(result.stdout));
		Assert.isTrue(result.stderr.length >= 500 * 1000);
		Assert.equals(3, result.code);
	}

	public function testALockIsKeptFreshWhileItsOwnerWorks():Void
	{
		var owner = directory + "/owner.txt";
		File.saveContent(owner, "at first");
		var stop = @:privateAccess ToolMain.keepAssetPreparationLock(directory, 0.1);
		Sys.sleep(0.5);
		stop();
		Assert.notEquals("at first", File.getContent(owner));

		File.saveContent(owner, "afterwards");
		Sys.sleep(0.2);
		Assert.equals("afterwards", File.getContent(owner));
	}
}
