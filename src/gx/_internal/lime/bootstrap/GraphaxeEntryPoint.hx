package gx._internal.lime.bootstrap;

import lime.app.Application;
import gx.display.DisplayObject;
import gx.errors.ArgumentError;
import gx._internal.lime.GraphaxeApplication;

class GraphaxeEntryPoint
{
	public static function toApplication(created:Dynamic):Application
	{
		if (Std.isOfType(created, Application))
		{
			return cast created;
		}

		if (Std.isOfType(created, DisplayObject))
		{
			return new GraphaxeApplication(null, null, function() return cast created);
		}

		throw new ArgumentError("Graphaxe entry class must extend lime.app.Application or gx.display.DisplayObject.");
	}
}
