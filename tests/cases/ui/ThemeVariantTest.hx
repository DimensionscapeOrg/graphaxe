package cases.ui;

import gx.display.Stage;
import gx.ui.Control;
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
