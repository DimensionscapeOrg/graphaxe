package cases.text;

import gx.text.engine.TextDirectionMode;
import gx.text.layout.LayoutMetricsModel;
import utest.Assert;
import utest.Test;

class TextEngineValueObjectTest extends Test
{
	public function testTextDirectionAndLayoutMetricsEnumsExposeStableCases():Void
	{
		Assert.equals(0, TextDirectionMode.AUTO);
		Assert.equals(1, TextDirectionMode.LTR);
		Assert.equals(2, TextDirectionMode.RTL);

		Assert.equals("RAW", Type.enumConstructor(LayoutMetricsModel.RAW));
		Assert.equals("COMPILED_ASSET_NORMAL", Type.enumConstructor(LayoutMetricsModel.COMPILED_ASSET_NORMAL));
		Assert.equals(2, Type.allEnums(LayoutMetricsModel).length);
	}
}
