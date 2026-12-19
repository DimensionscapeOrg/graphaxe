package support;

import gx._internal.lime.rendering.GLRenderContext;
import gx.runtime.GraphaxeRuntime;
import gx.runtime.Window;
import lime.math.Rectangle;
import lime.ui.KeyCode;
import lime.ui.KeyModifier;
import lime.ui.TextInputReturnKey;
import lime.ui.TextInputType;

/** Stands in for Lime's own window, and keeps what it is told of the keyboard in the order it is told it. */
class KeyboardProbe
{
	public var enabled:Bool = false;
	public var type:TextInputType = TextInputType.TEXT;

	private var heard:Array<String> = [];
	private var native:lime.ui.Window;

	public function new() {}

	/** Gives the runtime a window with this for its keyboard. */
	@:access(gx.runtime.GraphaxeRuntime)
	@:access(gx.runtime.Window)
	@:access(lime.ui.Window)
	public function attach(runtime:GraphaxeRuntime):Void
	{
		native = Type.createEmptyInstance(lime.ui.Window);
		Reflect.setField(native, "__backend", this);
		native.__textInputType = TextInputType.TEXT;
		native.__textInputReturnKey = TextInputReturnKey.DEFAULT;
		native.onTextEdit = new lime.app.Event<String->Int->Int->Void>();
		native.onTextInput = new lime.app.Event<String->Void>();
		native.onKeyDown = new lime.app.Event<KeyCode->KeyModifier->Void>();

		var window:Window = Type.createEmptyInstance(Window);
		window.runtime = runtime;
		window.nativeWindow = native;
		runtime.__setWindow(window);
	}

	/** What was heard since this was last asked. */
	public function told():String
	{
		var result = heard.join(" ");
		heard = [];
		return result;
	}

	/** Types text, which reaches whatever listens for it. */
	public function enter(text:String):Void native.onTextInput.dispatch(text);

	public function press(key:KeyCode):Void native.onKeyDown.dispatch(key, KeyModifier.NONE);

	@:keep public function setTextInputEnabled(value:Bool):Bool
	{
		if (enabled != value) heard.push(value ? "on" : "off");
		return enabled = value;
	}

	@:keep public function getTextInputEnabled():Bool return enabled;

	@:keep public function setTextInputRect(value:Rectangle):Rectangle return value;

	@:keep public function setTextInputType(type:TextInputType, returnKey:TextInputReturnKey):Void
	{
		this.type = type;
		heard.push(type);
	}
}

/** Draws nothing, where there may be nothing to draw with. */
class KeyboardProbeContext extends GLRenderContext
{
	public function new() super();

	override public function flushCommands():Void {}
}
