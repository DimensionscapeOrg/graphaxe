package gx.tools;

import gx.tools.build.ToolMain;
import gx.tools.build.internal.ToolEnvironment;
import sys.FileSystem;

@:dox(hide)
class Run
{
	public static function main():Void
	{
		var args = Sys.args();
		// `haxelib run graphaxe` starts the tool in the library folder and passes the caller's folder last.
		// The `graphaxe` command runs in the caller's folder already and passes nothing extra.
		if (Sys.getEnv("HAXELIB_RUN") == "1" && Sys.getEnv("HAXELIB_RUN_NAME") == "graphaxe" && args.length > 0
			&& FileSystem.isDirectory(args[args.length - 1]))
		{
			var callerCwd = args.pop();
			// Resolve the library root while the working directory is still the library folder.
			ToolEnvironment.getGraphaxeRoot();
			Sys.setCwd(callerCwd);
		}
		Sys.exit(ToolMain.run(args));
	}
}
