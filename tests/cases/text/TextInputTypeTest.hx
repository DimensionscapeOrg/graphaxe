package cases.text;

import gx.GraphaxeConfig;
import gx._internal.lime.rendering.GLRenderContext;
import gx.display.Sprite;
import gx.runtime.GraphaxeRuntime;
import gx.runtime.Window;
import gx.text.RichTextField;
import gx.text.TextFieldType;
import lime.math.Rectangle;
import lime.ui.TextInputReturnKey;
import lime.ui.TextInputType;
import utest.Assert;
import utest.Test;

/**
 * What the keyboard on the screen is told of the text a field takes. A phone's keyboard offers words as a password is
 * typed, and can learn it, unless it is told before text input begins that it is one.
 */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx.runtime.Window)
@:access(lime.ui.Window)
class TextInputTypeTest extends Test
{
	private var backend:KeyboardProbe;
	private var root:Sprite;
	private var runtime:GraphaxeRuntime;
	private var previousRuntime:GraphaxeRuntime;

	public function setup():Void
	{
		previousRuntime = GraphaxeRuntime.current;
		backend = new KeyboardProbe();
		root = new Sprite();
		runtime = new GraphaxeRuntime(new GraphaxeConfig(400, 400), function() return root, new KeyboardProbeContext());

		var native:lime.ui.Window = Type.createEmptyInstance(lime.ui.Window);
		Reflect.setField(native, "__backend", backend);
		native.__textInputType = TextInputType.TEXT;
		native.__textInputReturnKey = TextInputReturnKey.DEFAULT;
		for (name in ["onTextEdit", "onTextInput", "onKeyDown"]) Reflect.setField(native, name, new lime.app.Event<Void->Void>());

		var window:Window = Type.createEmptyInstance(Window);
		window.runtime = runtime;
		window.nativeWindow = native;
		runtime.__setWindow(window);
		runtime.root = root;
	}

	public function teardown():Void
	{
		runtime.stage.focus = null;
		root.removeChildren();
		runtime.dispose();
		GraphaxeRuntime.__setCurrentRuntime(previousRuntime);
	}

	public function testAPasswordIsToldOfBeforeItsKeyboardIsShown():Void
	{
		var password = field(true);
		runtime.stage.focus = password;

		Assert.equals("password on", backend.told());
	}

	public function testOtherTextIsOrdinary():Void
	{
		runtime.stage.focus = field(false);

		Assert.equals("on", backend.told());
		Assert.equals(TextInputType.TEXT, backend.type);
	}

	public function testTheFieldAfterAPasswordIsOrdinaryAgain():Void
	{
		runtime.stage.focus = field(true);
		runtime.stage.focus = field(false);

		Assert.equals(TextInputType.TEXT, backend.type);
		Assert.isTrue(backend.enabled);
	}

	public function testThePasswordAfterAFieldIsToldOfBeforeItsKeyboardIsShown():Void
	{
		runtime.stage.focus = field(false);
		backend.told();
		runtime.stage.focus = field(true);

		Assert.equals("off password on", backend.told());
	}

	public function testNothingIsAPasswordOnceItsFieldIsLeft():Void
	{
		runtime.stage.focus = field(true);
		runtime.stage.focus = null;

		Assert.equals(TextInputType.TEXT, backend.type);
		Assert.isFalse(backend.enabled);
	}

	public function testAPasswordThatIsShownAndHiddenAsItIsTyped():Void
	{
		var password = field(true);
		runtime.stage.focus = password;
		backend.told();

		password.displayAsPassword = false;
		Assert.equals("text", backend.told(), "shown");
		password.displayAsPassword = true;
		Assert.equals("password", backend.told(), "hidden again, and the keyboard left up");
	}

	public function testAPasswordNobodyIsTypingInSaysNothing():Void
	{
		var password = field(false);
		runtime.stage.focus = field(false);
		backend.told();
		password.displayAsPassword = true;

		Assert.equals("", backend.told());
	}

	private function field(password:Bool):RichTextField
	{
		var field = new RichTextField();
		field.type = TextFieldType.INPUT;
		field.width = 200;
		field.height = 30;
		field.displayAsPassword = password;
		root.addChild(field);
		return field;
	}
}

/** Stands in for Lime's own window, and keeps what it is told in the order it is told it. */
private class KeyboardProbe
{
	public var enabled:Bool = false;
	public var type:TextInputType = TextInputType.TEXT;

	private var heard:Array<String> = [];

	public function new() {}

	/** What was heard since this was last asked. */
	public function told():String
	{
		var result = heard.join(" ");
		heard = [];
		return result;
	}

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

private class KeyboardProbeContext extends GLRenderContext
{
	public function new() super();

	override public function flushCommands():Void {}
}
