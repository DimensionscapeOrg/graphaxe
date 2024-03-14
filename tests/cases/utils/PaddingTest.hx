package cases.utils;

import gx.events.Event;
import gx.utils.Padding;
import utest.Assert;
import utest.Test;

class PaddingTest extends Test
{
	public function testSettersAndBatchUpdatesDispatchChangeOnlyWhenValuesActuallyChange():Void
	{
		var padding = new Padding(1, 2, 3, 4);
		var count = 0;
		padding.addEventListener(Event.CHANGE, function(event:Event):Void
		{
			count++;
		});

		padding.setTo(1, 2, 3, 4);
		padding.left = 9;
		padding.left = 9;
		padding.setToUniform(5);
		padding.setToSymmetric(6, 7);

		Assert.equals(3, count);
		Assert.floatEquals(6, padding.left);
		Assert.floatEquals(6, padding.right);
		Assert.floatEquals(7, padding.top);
		Assert.floatEquals(7, padding.bottom);
	}

	public function testCopyFromNullResetsAndCloneIsIndependent():Void
	{
		var padding = new Padding(1, 2, 3, 4);
		var clone = padding.clone();
		var count = 0;
		padding.addEventListener(Event.CHANGE, function(event:Event):Void
		{
			count++;
		});

		padding.copyFrom(null);
		clone.left = 99;

		Assert.equals(1, count);
		Assert.floatEquals(0, padding.left);
		Assert.floatEquals(0, padding.right);
		Assert.floatEquals(0, padding.top);
		Assert.floatEquals(0, padding.bottom);
		Assert.floatEquals(99, clone.left);
		Assert.floatEquals(2, clone.right);
	}
}
