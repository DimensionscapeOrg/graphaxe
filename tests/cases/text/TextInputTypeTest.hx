package cases.text;

import gx.GraphaxeConfig;
import gx.display.Sprite;
import gx.runtime.GraphaxeRuntime;
import gx.text.RichTextField;
import gx.text.TextFieldType;
import lime.ui.TextInputType;
import support.KeyboardProbe;
import utest.Assert;
import utest.Test;

/**
 * What the keyboard on the screen is told of the text a field takes. A phone's keyboard offers words as a password is
 * typed, and can learn it, unless it is told before text input begins that it is one.
 */
@:access(gx.runtime.GraphaxeRuntime)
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
		backend.attach(runtime);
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
