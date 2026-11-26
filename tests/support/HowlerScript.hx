package support;

#if macro
import haxe.io.Path;
import haxe.macro.Compiler;
import haxe.macro.Context;

/** Puts Howler, which Lime plays sounds through on the web, into the tests' script, as Lime's tools put it into an app's page. **/
class HowlerScript {
	public static function include():Void {
		var media = Path.directory(Context.resolvePath("lime/media/AudioBuffer.hx"));
		Compiler.includeFile(Path.normalize(media + "/../../../dependencies/howler.min.js"));
	}
}
#end
