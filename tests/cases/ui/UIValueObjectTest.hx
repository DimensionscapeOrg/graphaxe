package cases.ui;

import gx.ui.ControlState;
import gx.ui.DropDownOpenPolicy;
import gx.ui.Orientation;
import gx.ui.ThemeTextureMode;
import utest.Assert;
import utest.Test;

class UIValueObjectTest extends Test
{
	public function testOrientationAndDropDownPolicyValidateKnownValues():Void
	{
		Assert.equals("horizontal", Orientation.HORIZONTAL);
		Assert.equals("vertical", Orientation.VERTICAL);
		Assert.isTrue(Orientation.isValid(Orientation.HORIZONTAL));
		Assert.isTrue(Orientation.isValid(Orientation.VERTICAL));
		Assert.isFalse(Orientation.isValid(cast "diagonal"));

		Assert.equals("auto", DropDownOpenPolicy.AUTO);
		Assert.equals("top", DropDownOpenPolicy.TOP);
		Assert.equals("bottom", DropDownOpenPolicy.BOTTOM);
		Assert.isTrue(DropDownOpenPolicy.isValid(DropDownOpenPolicy.AUTO));
		Assert.isTrue(DropDownOpenPolicy.isValid(DropDownOpenPolicy.BOTTOM));
		Assert.isFalse(DropDownOpenPolicy.isValid(cast "sideways"));
	}

	public function testThemeTextureModeAndControlStateResolutionStayStable():Void
	{
		Assert.equals("ATLAS", Type.enumConstructor(ThemeTextureMode.ATLAS));
		Assert.equals("PAGED_ATLAS", Type.enumConstructor(ThemeTextureMode.PAGED_ATLAS));

		Assert.isFalse(ControlState.isSelected(ControlState.UP));
		Assert.isTrue(ControlState.isSelected(ControlState.SELECTED_UP));
		Assert.isTrue(ControlState.isSelected(ControlState.SELECTED_OVER));
		Assert.isTrue(ControlState.isSelected(ControlState.SELECTED_DOWN));
		Assert.isTrue(ControlState.isSelected(ControlState.SELECTED_DISABLED));

		Assert.equals(ControlState.UP, ControlState.resolve(false, true, false, false));
		Assert.equals(ControlState.OVER, ControlState.resolve(false, true, true, false));
		Assert.equals(ControlState.DOWN, ControlState.resolve(false, true, true, true));
		Assert.equals(ControlState.DISABLED, ControlState.resolve(false, false, true, true));
		Assert.equals(ControlState.SELECTED_UP, ControlState.resolve(true, true, false, false));
		Assert.equals(ControlState.SELECTED_OVER, ControlState.resolve(true, true, true, false));
		Assert.equals(ControlState.SELECTED_DOWN, ControlState.resolve(true, true, false, true));
		Assert.equals(ControlState.SELECTED_DISABLED, ControlState.resolve(true, false, false, false));
	}
}
