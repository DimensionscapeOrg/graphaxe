package gx._internal.nanovg._internal;

#if macro
import haxe.io.Path;
import haxe.macro.Context;
import haxe.macro.Expr;
import sys.FileSystem;

class NanoVGBuildMacro
{
	public static function build():Array<Field>
	{
		var pos = Context.currentPos();
		var file = Context.getPosInfos(pos).file;
		if (file.indexOf(":") == -1 && !StringTools.startsWith(file, "/"))
		{
			file = Path.join([Sys.getCwd(), file]);
		}

		var root = Path.normalize(Path.join([Path.directory(file), "..", "..", "..", "..", ".."]));
		root = StringTools.replace(root, "\\", "/");

		var required = [
			"project/nanovg/Build.xml",
			"project/nanovg/NanoVGBridge.cpp",
			"project/nanovg/NanoVGBridge.h",
			"dependencies/nanovg/src/nanovg.c",
			"dependencies/sdl/include/SDL_opengl_glext.h"
		];

		for (relative in required)
		{
			var absolute = Path.normalize(Path.join([root, relative]));
			if (!FileSystem.exists(absolute))
			{
				Context.fatalError("graphaxe NanoVG: missing required native file `" + relative
					+ "`. Make sure the haxelib package includes `project/` and `dependencies/`, and if this is a git checkout run `git submodule update --init --recursive`.", pos);
			}
		}

		Context.getLocalClass().get().meta.add(":buildXml", [macro $v{'<include name="' + root + '/project/nanovg/Build.xml"/>'}], pos);
		return Context.getBuildFields();
	}
}
#end
