package gx.system._internal;

#if macro
import haxe.io.Path;
import haxe.macro.Context;
import haxe.macro.Expr;

@:dox(hide)
class NativeErrorDialogBuild {
	public static function build():Array<Field> {
		var source = Context.resolvePath("gx/system/_internal/NativeErrorDialog.hx");
		var root = Path.normalize(Path.join([Path.directory(source), "../../../.."]));
		var xml = StringTools.replace(root, "\\", "/") + "/project/system/Build.xml";
		Context.getLocalClass().get().meta.add(":buildXml", [macro $v{'<include name="' + xml + '"/>'}], Context.currentPos());
		return Context.getBuildFields();
	}
}
#end
