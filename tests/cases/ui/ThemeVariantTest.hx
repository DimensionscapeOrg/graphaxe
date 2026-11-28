package cases.ui;

import gx.GraphaxeConfig;
import gx._internal.lime.rendering.GLRenderContext;
import gx.display.DisplayObject;
import gx.display.DisplayObjectContainer;
import gx.display.Image;
import gx.display.Sprite;
import gx.display.Stage;
import gx.runtime.GraphaxeRuntime;
import gx.ui.Button;
import gx.ui.CheckBox;
import gx.ui.Control;
import gx.ui.DataProvider;
import gx.ui.List;
import gx.ui.ListItemRenderer;
import gx.ui.RadioButton;
import gx.ui.Theme;
import utest.Assert;
import utest.Test;

@:access(gx.runtime.GraphaxeRuntime)
class ThemeVariantTest extends Test
{
	public function testInheritedVariantAppliesAfterBaseStyleInOneValidation():Void
	{
		var stage = new Stage(240, 100);
		var parent = new Control();
		parent.theme = new VariantTheme();
		var child = new MeasuredControl();
		parent.addChild(child);
		stage.addChild(parent);
		Assert.equals(30.0, child.width);
		var draws = child.draws;

		child.styleName = "compact";
		Assert.equals(16.0, child.width);
		Assert.equals(12.0, child.height);
		Assert.equals(draws + 1, child.draws);

		child.styleName = null;
		Assert.equals(30.0, child.width);
		Assert.equals(24.0, child.height);
		Assert.equals(draws + 2, child.draws);
		stage.dispose();
	}

	public function testCheckBoxesTakeTheThemeRoundThem():Void
	{
		var stage = new Stage(240, 100);
		var parent = new Control();
		var theme = new NamingTheme();
		parent.theme = theme;
		var box = new CheckBox("Hidden"), radio = new RadioButton("Only this");
		parent.addChild(box);
		parent.addChild(radio);
		stage.addChild(parent);
		Assert.isTrue(theme.styled.contains(box));
		Assert.isTrue(theme.styled.contains(radio));
		stage.dispose();
	}

	public function testAControlMovedBetweenWindowsIsDrawnWithTheNewOnesPictures():Void
	{
		var previous = GraphaxeRuntime.current;
		var theme = new SkinTheme();
		var first = new GraphaxeRuntime(new GraphaxeConfig(64, 64), () -> new Sprite(), new IdleContext());
		var second = new GraphaxeRuntime(new GraphaxeConfig(64, 64), () -> new Sprite(), new IdleContext());
		var button = new MeasuredButton();
		button.theme = theme;
		var picture = () -> cast(cast(button.skin(), DisplayObjectContainer).getChildAt(0), Image).texture;

		first.stage.addChild(button);
		Assert.equals(theme.getSkinTexture(Theme.SOLID_TEXTURE_ENTRY, first), picture());
		var draws = button.draws;
		second.stage.addChild(button);
		Assert.equals(theme.getSkinTexture(Theme.SOLID_TEXTURE_ENTRY, second), picture());
		Assert.notEquals(theme.getSkinTexture(Theme.SOLID_TEXTURE_ENTRY, first), picture());
		Assert.equals(draws + 1, button.draws);
		// Coming back to the same window isn't a move.
		button.removeFromParent();
		second.stage.addChild(button);
		Assert.equals(draws + 1, button.draws);

		button.dispose();
		second.dispose();
		first.dispose();
		GraphaxeRuntime.__setCurrentRuntime(previous);
	}

	public function testRowsAreStyledAsRowsNotButtons():Void
	{
		var stage = new Stage(240, 100);
		var parent = new Control();
		var theme = new NamingTheme();
		parent.theme = theme;
		var list = new List<String>(new DataProvider(["One", "Two"]));
		list.setSize(200, 80);
		parent.addChild(list);
		stage.addChild(parent);
		list.validate();
		Assert.equals(2, theme.rows);
		Assert.equals(0, theme.buttons);

		// A theme with no style for them has its buttons'.
		var plain = new PlainTheme();
		parent.theme = plain;
		Assert.equals(2, plain.buttons);
		stage.dispose();
	}
}

private class SkinTheme extends Theme
{
	override public function styleButton(button:Button):Void
	{
		button.skinFactory = _ -> createStretchSkin(Theme.SOLID_TEXTURE_ENTRY, null, null, 1, 1);
	}
}

/** A context that nothing is drawn with. */
private class IdleContext extends GLRenderContext
{
	override public function flushCommands():Void {}
}

private class PlainTheme extends Theme
{
	public var buttons:Int = 0;

	override public function styleButton(button:Button):Void
	{
		buttons++;
	}
}

private class NamingTheme extends Theme
{
	public final styled:Array<Control> = [];
	public var rows:Int = 0;
	public var buttons:Int = 0;

	override public function styleControl(control:Control):Void
	{
		styled.push(control);
	}

	override public function styleButton(button:Button):Void
	{
		buttons++;
	}

	override public function styleListItem(item:ListItemRenderer<Dynamic>):Void
	{
		rows++;
	}
}

private class MeasuredButton extends Button
{
	public var draws:Int = 0;

	override public function draw():Void
	{
		draws++;
		super.draw();
	}

	public function skin():DisplayObject
	{
		return currentSkin;
	}
}

private class MeasuredControl extends Control
{
	public var draws:Int = 0;

	override public function draw():Void
	{
		draws++;
		super.draw();
	}
}

private class VariantTheme extends Theme
{
	override public function styleControl(control:Control):Void
	{
		control.width = 30;
		control.height = 24;
	}

	override public function styleVariant(control:Control, styleName:String):Void
	{
		if (styleName == "compact") control.setSize(16, 12);
	}
}
