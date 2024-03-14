package cases.utils;

import gx.utils.CursorStyle;
import utest.Assert;
import utest.Test;

class CursorStyleTest extends Test
{
	public function testCursorStyleValidationAndResolutionHandleInvalidValues():Void
	{
		Assert.isTrue(CursorStyle.isValid(CursorStyle.INHERIT));
		Assert.isTrue(CursorStyle.isValid(CursorStyle.POINTER));
		Assert.isTrue(CursorStyle.isValid(CursorStyle.WAIT_ARROW));
		Assert.isFalse(CursorStyle.isValid(cast "zoom"));

		Assert.equals(CursorStyle.POINTER, CursorStyle.resolve(CursorStyle.POINTER));
		Assert.equals(CursorStyle.INHERIT, CursorStyle.resolve(cast "zoom"));
	}
}
