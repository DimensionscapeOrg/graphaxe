package gx.system._internal;

#if (cpp && windows)
/** Host controls only: usable before assets, fonts or the renderer exist. */
@:include("NativeErrorDialog.h")
@:build(gx.system._internal.NativeErrorDialogBuild.build())
@:dox(hide)
extern class NativeErrorDialog {
	@:native("gx_show_error_dialog")
	public static function show(title:String, summary:String, details:String):Bool;
}
#end
