package support;

#if !js
import lime.graphics.opengl.GL;
import lime.ui.Window;

/** The graphics driver of a program's window, for `GlRig`. **/
class NativeGl {
	public static var window(default, null):Null<Window> = null;

	/** Whether the window has OpenGL to draw with, or Vulkan in a build for that. **/
	public static function begin(window:Window):Bool {
		if (window.context == null || #if vulkan window.context.type != VULKAN #else window.context.type != OPENGL && window.context.type != OPENGLES #end) return false;
		NativeGl.window = window;
		return true;
	}

	public static function ready():Bool return window != null;

	public static function described():String return #if vulkan "Vulkan" #else GL.getString(GL.VERSION) + ", " + GL.getString(GL.RENDERER) #end;
}
#end
