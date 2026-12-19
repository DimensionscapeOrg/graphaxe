package cases.text;

import gx.GraphaxeConfig;
import gx.display.Sprite;
import gx.events.FocusEvent;
import gx.events.KeyboardEvent;
import gx.events.PointerDeviceType;
import gx.events.PointerPhase;
import gx.runtime.GraphaxeRuntime;
import gx.text.TextField;
import gx.text.TextFieldType;
import lime.ui.KeyCode;
import support.KeyboardProbe;
import utest.Assert;
import utest.Test;

/** A plain text field one can type in: it hands the typing to a rich one in it, which is nobody else's business. */
@:access(gx.runtime.GraphaxeRuntime)
class TextFieldInputTest extends Test
{
	private var keyboard:KeyboardProbe;
	private var root:Sprite;
	private var runtime:GraphaxeRuntime;
	private var previousRuntime:GraphaxeRuntime;

	public function setup():Void
	{
		previousRuntime = GraphaxeRuntime.current;
		keyboard = new KeyboardProbe();
		root = new Sprite();
		runtime = new GraphaxeRuntime(new GraphaxeConfig(400, 400), function() return root, new KeyboardProbeContext());
		keyboard.attach(runtime);
		runtime.root = root;
	}

	public function teardown():Void
	{
		runtime.stage.focus = null;
		root.removeChildren(0, -1, true);
		runtime.dispose();
		GraphaxeRuntime.__setCurrentRuntime(previousRuntime);
	}

	public function testAFieldThatIsGivenTheFocusTakesWhatIsTyped():Void
	{
		var first = field(0), second = field(50), heard = [];
		first.addEventListener(FocusEvent.FOCUS_IN, function(_) heard.push("in " + first.isFocused));
		first.addEventListener(FocusEvent.FOCUS_OUT, function(_) heard.push("out " + first.isFocused));
		first.addEventListener(KeyboardEvent.KEY_DOWN, function(_) heard.push("key"));

		runtime.stage.focus = first;
		Assert.isTrue(first.isFocused);
		Assert.equals("on", keyboard.told());
		keyboard.enter("one");
		runtime.handleKey(KeyCode.A, true);
		// Again is no change
		runtime.stage.focus = first;
		runtime.stage.focus = second;
		keyboard.enter("two");
		Assert.isFalse(first.isFocused);
		Assert.isTrue(second.isFocused);
		Assert.equals("one", first.text);
		Assert.equals("two", second.text);
		Assert.same(["in true", "key", "out false"], heard);

		runtime.stage.focus = null;
		Assert.isFalse(second.isFocused);
		Assert.isFalse(keyboard.enabled);
	}

	public function testAClickedFieldHasTheFocus():Void
	{
		for (tabEnabled in [false, true])
		{
			var field = field(0);
			field.tabEnabled = tabEnabled;
			click(20, 10);
			Assert.isTrue(field.isFocused);
			keyboard.enter("typed");
			Assert.equals("typed", field.text);
			field.removeFromParent(true);
		}
	}

	public function testTheTabKeyStopsOnceAtEachField():Void
	{
		var fields = [field(0), field(50), field(100)];
		// One that is only shown, with nothing in it to type with
		fields[1].type = TextFieldType.DYNAMIC;
		for (field in fields) field.tabEnabled = true;

		for (index in [0, 1, 2, 0])
		{
			runtime.handleKey(KeyCode.TAB, true);
			Assert.same([for (i in 0...3) i == index], [for (field in fields) field.isFocused], true, 'field $index');
		}
		runtime.handleKey(KeyCode.TAB, true, true);
		Assert.isTrue(fields[2].isFocused);
	}

	public function testAFieldWithTheFocusCanBeMadeOneToTypeIn():Void
	{
		var field = field(0);
		field.type = TextFieldType.DYNAMIC;
		field.tabEnabled = true;
		runtime.stage.focus = field;
		Assert.isFalse(keyboard.enabled);

		field.type = TextFieldType.INPUT;
		Assert.isTrue(field.isFocused);
		keyboard.enter("typed");
		Assert.equals("typed", field.text);
	}

	private function field(y:Float):TextField
	{
		var field = new TextField(200, 30);
		field.type = TextFieldType.INPUT;
		field.y = y;
		root.addChild(field);
		return field;
	}

	private function click(x:Float, y:Float):Void
	{
		pointer(PointerPhase.BEGAN, x, y);
		pointer(PointerPhase.ENDED, x, y);
	}

	private function pointer(phase:PointerPhase, x:Float, y:Float):Void
	{
		runtime.enqueuePointer(0, phase, x, y, PointerDeviceType.MOUSE, 1, 1, 1, 0);
		runtime.pointerProcessor.advanceTime(0.016);
	}
}
