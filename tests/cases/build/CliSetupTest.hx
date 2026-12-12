package cases.build;

import gx.tools.internal.CliSetup;
import utest.Assert;
import utest.Test;

/** Where `graphaxe setup` puts the command, on systems made up of a list of files. */
class CliSetupTest extends Test
{
	private static inline var HOME:String = "/home/me";

	public function testItGoesNextToHaxe():Void
	{
		Assert.equals("C:/haxe", choose(["C:/Windows", "C:/haxe"], true, ["C:/haxe/haxe.exe"], ["C:/haxe"]));
		Assert.equals("/opt/haxe", choose(["/usr/bin", "/opt/haxe"], false, ["/opt/haxe/haxe"], ["/opt/haxe"]));
	}

	public function testItGoesToTheUsersOwnFolderWhereHaxesIsTheSystems():Void
	{
		Assert.equals("/home/me/.local/bin", choose(["/usr/bin", "/bin"], false, ["/usr/bin/haxe"], []));
		// Another folder that could be written to is not Haxe's, so nothing is put there
		Assert.equals("/home/me/.local/bin", choose(["/opt/other", "/usr/bin"], false, ["/usr/bin/haxe"], ["/opt/other"]));
	}

	public function testItIsUpdatedWhereItIs():Void
	{
		Assert.equals("/home/me/bin", choose(["/home/me/bin", "/opt/haxe"], false, ["/home/me/bin/graphaxe", "/opt/haxe/haxe"], ["/home/me/bin", "/opt/haxe"]));
		// Installed there before the folder was on the PATH
		Assert.equals("/home/me/.local/bin", choose(["/opt/haxe"], false, ["/home/me/.local/bin/graphaxe", "/opt/haxe/haxe"],
			["/home/me/.local/bin", "/opt/haxe"]));
	}

	public function testWithoutHaxeOnWindowsThereIsNowhere():Void
	{
		Assert.isNull(choose(["C:/Windows"], true, [], ["C:/Windows"]));
	}

	private static function choose(path:Array<String>, windows:Bool, files:Array<String>, writable:Array<String>):String
	{
		return @:privateAccess CliSetup.chooseInstallDirectory(path, windows, windows ? null : HOME, file -> files.indexOf(file) >= 0,
			directory -> writable.indexOf(directory) >= 0);
	}
}
