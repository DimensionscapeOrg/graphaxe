package cases.filters;

import gx.filters.CompositeMode;
import gx.filters.FilterSettings;
import gx.filters.FilterUniform;
import gx.filters.FilterUniformType;
import utest.Assert;
import utest.Test;

class FilterValueObjectTest extends Test
{
	private var previousUseMultiPass:Bool;

	public function setup():Void
	{
		previousUseMultiPass = FilterSettings.useMultiPass;
	}

	public function teardown():Void
	{
		FilterSettings.useMultiPass = previousUseMultiPass;
	}

	public function testCompositeModeValidatesOnlyBuiltInModes():Void
	{
		Assert.equals("normal", CompositeMode.NORMAL);
		Assert.equals("inside", CompositeMode.INSIDE);
		Assert.equals("insideKnockout", CompositeMode.INSIDE_KNOCKOUT);
		Assert.equals("outside", CompositeMode.OUTSIDE);
		Assert.equals("outsideKnockout", CompositeMode.OUTSIDE_KNOCKOUT);

		Assert.isTrue(CompositeMode.isValid(CompositeMode.NORMAL));
		Assert.isTrue(CompositeMode.isValid(CompositeMode.OUTSIDE_KNOCKOUT));
		Assert.isFalse(CompositeMode.isValid("overlay"));
		Assert.isFalse(CompositeMode.isValid(""));
		Assert.isFalse(CompositeMode.isValid(null));
	}

	public function testFilterUniformCopiesInputValuesAndTypesStayStable():Void
	{
		var sourceValues = [1.0, 0.5, 0.25, 1.0];
		var uniform = new FilterUniform("u_color", FilterUniformType.FLOAT4, sourceValues);

		sourceValues[0] = 9.0;

		Assert.equals("float1", FilterUniformType.FLOAT1);
		Assert.equals("float2", FilterUniformType.FLOAT2);
		Assert.equals("float4", FilterUniformType.FLOAT4);
		Assert.equals("matrix4", FilterUniformType.MATRIX4);
		Assert.equals("u_color", uniform.name);
		Assert.equals(FilterUniformType.FLOAT4, uniform.type);
		Assert.same([1.0, 0.5, 0.25, 1.0], uniform.values);

		uniform.values[1] = 0.75;
		Assert.floatEquals(0.5, sourceValues[1]);
	}

	public function testFilterSettingsToggleAndLabelsStayConsistent():Void
	{
		FilterSettings.useMultiPass = true;
		Assert.equals("Multi-pass", FilterSettings.modeLabel());
		Assert.isFalse(FilterSettings.toggleMultiPass());
		Assert.equals("Single-pass", FilterSettings.modeLabel());
		Assert.isTrue(FilterSettings.toggleMultiPass());
		Assert.equals("Multi-pass", FilterSettings.modeLabel());
	}
}
