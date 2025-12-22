package gx.tools;

import gx.tools.build.ToolMain;

@:dox(hide)
class Run
{
	public static function main():Void
	{
		Sys.exit(ToolMain.run(Sys.args()));
	}
}
