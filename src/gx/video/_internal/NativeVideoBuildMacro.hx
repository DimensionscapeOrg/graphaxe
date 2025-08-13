package gx.video._internal;

#if macro
import haxe.io.Path;
import haxe.macro.Context;
import haxe.macro.Expr;
import sys.FileSystem;

@:dox(hide)
class NativeVideoBuildMacro
{
	public static function build():Array<Field>
	{
		var pos = Context.currentPos();
		var file = Context.getPosInfos(pos).file;
		if (file.indexOf(":") == -1 && !StringTools.startsWith(file, "/"))
		{
			file = Path.join([Sys.getCwd(), file]);
		}

		var root = Path.normalize(Path.join([Path.directory(file), "..", "..", "..", ".."]));
		root = StringTools.replace(root, "\\", "/");

		var required = [
			"project/video/Build.xml",
			"project/video/NativeVideoBackend.h",
			"src/gx/video/_internal/NativeVideoBackend.cpp",
			"src/gx/video/_internal/NativeVideoBackendWindows.cpp",
			"src/gx/video/_internal/NativeVideoBackendApple.mm",
			"src/gx/video/_internal/NativeVideoBackendAndroid.cpp",
			"src/gx/video/_internal/NativeVideoBackendGStreamer.cpp"
		];

		for (relative in required)
		{
			var absolute = Path.normalize(Path.join([root, relative]));
			if (!FileSystem.exists(absolute))
			{
				Context.fatalError("graphaxe video: missing required native file `" + relative + "`.", pos);
			}
		}

		Context.getLocalClass().get().meta.add(":buildXml", [macro $v{'<include name="' + root + '/project/video/Build.xml"/>'}], pos);
		return Context.getBuildFields();
	}
}
#end
