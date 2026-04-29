package gx.build;

import lime.app.Application;

class ProjectBuildRuntimeGenerated
{
	public static var callCount:Int = 0;
	public static var lastApp:Application = null;
	public static var lastMainClassName:String = null;

	public static function reset():Void
	{
		callCount = 0;
		lastApp = null;
		lastMainClassName = null;
	}

	public static function tryApply(app:Application, mainClassName:String):Void
	{
		callCount++;
		lastApp = app;
		lastMainClassName = mainClassName;
	}
}
