package cases.ui;

import gx.display.Stage;
import gx.events.Event;
import gx.events.KeyboardEvent;
import gx.events.MouseEvent;
import gx.events.PointerDeviceType;
import gx.events.PointerEvent;
import gx.events.PointerPhase;
import gx.events.PointerProcessor;
import gx.ui.ComponentGroup;
import gx.ui.Control;
import gx.ui.DataProvider;
import gx.ui.DropDown;
import gx.ui.List;
import gx.ui.ListItemRenderer;
import gx.ui.RadioButton;
import gx.ui.Slider;
import gx.ui.TabBar;
import lime.ui.KeyCode;
import utest.Assert;
import utest.Test;

/**
 * Regression coverage for selection in the UI controls.
 *
 * - List kept its selection by index, so inserting or removing rows moved it onto another item without a CHANGE.
 * - Each row click reached List listeners twice: the list's own TRIGGERED plus the renderer's, bubbling up.
 * - TabBar dropped an index set before its first draw, and every rebuild reset the selection to the first tab.
 * - Slider snapped before clamping, so 0 to 10 in steps of 3 could never reach 10.
 * - RadioButton kept a group that had dropped it, so assigning that group again did nothing.
 */
@:access(gx.ui.List)
@:access(gx.ui.DropDown)
class SelectionControlsTest extends Test
{
	public function testALabelFunctionIsOnlyAskedAboutItems():Void
	{
		var asked:Array<{name:String}> = [];
		var list = new List<{name:String}>(new DataProvider([]));
		list.labelFunction = function(item)
		{
			asked.push(item);
			return item.name;
		};
		list.setSize(200, 200);
		list.validate();
		list.dataProvider.replaceAll([{name: "Old Tom"}, {name: "Guard"}]);
		list.validate();
		Assert.isTrue(asked.length >= 2);
		Assert.isFalse(asked.contains(null));
		list.dispose();
	}

	public function testListSelectionFollowsItsItem():Void
	{
		var data = new DataProvider(["a", "b", "c"]);
		var list = new List(data);
		list.selectedIndex = 2;
		var changes = 0;
		list.addEventListener(Event.CHANGE, function(_) changes++);

		data.addItemAt("z", 0);
		Assert.equals(3, list.selectedIndex);
		Assert.equals("c", list.selectedItem);

		data.removeItemAt(0);
		Assert.equals(2, list.selectedIndex);
		Assert.equals("c", list.selectedItem);

		data.removeItemAt(2);
		Assert.equals(-1, list.selectedIndex);
		Assert.isNull(list.selectedItem);
		Assert.equals(3, changes);

		list.selectedIndex = 1;
		list.dataProvider = new DataProvider(["x"]);
		Assert.equals(-1, list.selectedIndex);
	}

	public function testUpOnTheFirstRowKeepsItSelected():Void
	{
		var stage = new Stage(400, 400);
		var list = new List(new DataProvider(["a", "b", "c"]));
		var picker = new DropDown(new DataProvider(["a", "b", "c"]));
		stage.addChild(list);
		stage.addChild(picker);
		var changes = 0;

		stage.focus = list;
		list.selectedIndex = 1;
		list.addEventListener(Event.CHANGE, function(_) changes++);
		press(list, KeyCode.UP);
		Assert.equals(0, list.selectedIndex);
		press(list, KeyCode.UP);
		Assert.equals(0, list.selectedIndex);
		Assert.equals(1, changes);

		changes = 0;
		stage.focus = picker;
		picker.selectedIndex = 1;
		picker.addEventListener(Event.CHANGE, function(_) changes++);
		press(picker, KeyCode.UP);
		press(picker, KeyCode.UP);
		Assert.equals(0, picker.selectedIndex);
		Assert.equals(1, changes);
		stage.dispose();
	}

	public function testADropDownsSelectionFollowsItsItem():Void
	{
		var data = new DataProvider(["a", "b", "c"]);
		var picker = new DropDown(data);
		picker.selectedIndex = 1;
		var changes = 0;
		picker.addEventListener(Event.CHANGE, function(_) changes++);

		data.addItemAt("z", 0);
		Assert.equals("b", picker.selectedItem);
		Assert.equals(2, picker.selectedIndex);
		Assert.equals("b", picker.button.text);
		data.setItemAt(2, "B");
		Assert.equals("B", picker.button.text);
		data.removeItemAt(2);
		Assert.equals(-1, picker.selectedIndex);
		Assert.equals(picker.prompt, picker.button.text);
		Assert.equals(3, changes);

		// It hears no more of a collection it no longer shows
		picker.dataProvider = new DataProvider(["x", "y"]);
		picker.selectedIndex = 1;
		changes = 0;
		data.addItemAt("first", 0);
		Assert.equals(1, picker.selectedIndex);
		var last = picker.dataProvider;
		picker.dispose();
		last.addItemAt("first", 0);
		Assert.equals(0, changes);
	}

	public function testAClickElsewhereClosesADropDownHoweverItOpened():Void
	{
		var stage = new Stage(400, 400);
		var picker = new DropDown(new DataProvider(["a", "b", "c"]));
		stage.addChild(picker);
		var processor = new PointerProcessor(stage);
		var move = function(phase:PointerPhase, x:Float, y:Float)
		{
			processor.enqueue(0, phase, x, y, PointerDeviceType.MOUSE, 1.0, 1.0, 1.0, 0);
			processor.advanceTime(0.016);
			stage.advanceEnterFrame(0.016);
		};

		// By a key, or a call of the program's
		stage.focus = picker;
		press(picker, KeyCode.SPACE);
		stage.advanceEnterFrame(0.016);
		Assert.isTrue(picker.isOpen);
		move(PointerPhase.BEGAN, 390, 390);
		Assert.isTrue(picker.isOpen);
		move(PointerPhase.ENDED, 390, 390);
		Assert.isFalse(picker.isOpen);

		// By a click on it
		move(PointerPhase.BEGAN, 20, 20);
		move(PointerPhase.ENDED, 20, 20);
		Assert.isTrue(picker.isOpen);
		move(PointerPhase.BEGAN, 390, 390);
		move(PointerPhase.ENDED, 390, 390);
		Assert.isFalse(picker.isOpen);

		// By a press or a click elsewhere, which isn't one to close it by
		var open = function(_) picker.open();
		for (type in ([PointerEvent.POINTER, MouseEvent.MOUSE_DOWN, MouseEvent.MOUSE_UP, MouseEvent.CLICK] : Array<String>))
		{
			var opener = new gx.display.Quad(20, 20);
			opener.x = opener.y = 300;
			stage.addChild(opener);
			opener.addEventListener(type, open);
			move(PointerPhase.BEGAN, 310, 310);
			move(PointerPhase.ENDED, 310, 310);
			Assert.isTrue(picker.isOpen, type);
			opener.removeFromParent(true);
			move(PointerPhase.BEGAN, 390, 390);
			move(PointerPhase.ENDED, 390, 390);
			Assert.isFalse(picker.isOpen, type);
		}
		processor.dispose();
		stage.dispose();
	}

	private static function press(control:Control, key:KeyCode):Void
	{
		control.dispatchEvent(new KeyboardEvent(KeyboardEvent.KEY_DOWN, key));
	}

	public function testListDispatchesOneTriggeredPerRowClick():Void
	{
		var list = new List(new DataProvider(["a", "b", "c"]));
		list.setSize(200.0, 200.0);
		list.validate();
		var triggered = 0;
		list.addEventListener(Event.TRIGGERED, function(_) triggered++);

		var renderer:ListItemRenderer<String> = null;
		for (candidate in list.activeRenderers)
		{
			if (candidate.index == 1) renderer = candidate;
		}
		Assert.notNull(renderer);
		// A row button reports a click this way: a bubbling TRIGGERED.
		renderer.dispatchEventWith(Event.TRIGGERED, true);

		Assert.equals(1, triggered);
		Assert.equals(1, list.selectedIndex);
	}

	public function testRecycledRowStillDispatchesOneTriggeredPerClick():Void
	{
		// A row taken back from the pool has its TRIGGERED listener added again; it must still run once.
		var list = new List(new DataProvider(["a", "b", "c"]));
		list.setSize(200.0, 200.0);
		list.validate();
		var firstRenderers:Array<ListItemRenderer<String>> = [for (renderer in list.activeRenderers) renderer];
		list.dataProvider = new DataProvider<String>([]);
		list.validate();
		list.dataProvider = new DataProvider(["x", "y", "z"]);
		list.validate();
		var triggered = 0;
		list.addEventListener(Event.TRIGGERED, function(_) triggered++);

		var renderer:ListItemRenderer<String> = null;
		for (candidate in list.activeRenderers)
		{
			if (candidate.index == 2) renderer = candidate;
		}
		Assert.notNull(renderer);
		Assert.isTrue(firstRenderers.indexOf(renderer) >= 0);
		renderer.dispatchEventWith(Event.TRIGGERED, true);

		Assert.equals(1, triggered);
		Assert.equals(2, list.selectedIndex);
	}

	public function testTabBarKeepsItsSelectionThroughDrawsAndRebuilds():Void
	{
		var tabs = new TabBar(new DataProvider(["A", "B", "C"]));
		tabs.selectedIndex = 2;
		Assert.equals(2, tabs.selectedIndex);
		tabs.validate();
		Assert.equals(2, tabs.selectedIndex);

		var changes = 0;
		tabs.addEventListener(Event.CHANGE, function(_) changes++);
		tabs.dataProvider.addItem("D");
		tabs.validate();
		Assert.equals(2, tabs.selectedIndex);
		tabs.applyCurrentTheme();
		tabs.validate();
		Assert.equals(2, tabs.selectedIndex);
		Assert.equals(0, changes);

		// Removing the selected tab selects the tab that takes its place.
		tabs.dataProvider.removeItemAt(2);
		tabs.validate();
		Assert.equals(2, tabs.selectedIndex);
		Assert.equals("D", tabs.selectedItem);
	}

	public function testSliderReachesItsEndsWithAnUnevenStep():Void
	{
		var slider = new Slider();
		slider.minimum = 0.0;
		slider.maximum = 10.0;
		slider.stepSize = 3.0;

		slider.value = 10.0;
		Assert.floatEquals(10.0, slider.value);
		slider.value = 7.6;
		Assert.floatEquals(9.0, slider.value);
		slider.value = 0.0;
		Assert.floatEquals(0.0, slider.value);
	}

	public function testRadioButtonCanRejoinTheGroupThatDroppedIt():Void
	{
		var group = new ComponentGroup<RadioButton>();
		var radio = new RadioButton("a");
		radio.group = group;

		group.removeItem(radio);
		Assert.isNull(radio.group);
		radio.group = group;
		Assert.isTrue(group.hasItem(radio));

		radio.dispose();
		Assert.isFalse(group.hasItem(radio));
	}
}
