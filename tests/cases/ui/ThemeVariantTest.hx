package cases.ui;

import gx.display.Stage;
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
