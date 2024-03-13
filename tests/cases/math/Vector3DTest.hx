package cases.math;

import gx.math.Vector3D;
import utest.Assert;
import utest.Test;

class Vector3DTest extends Test
{
	public function testSetToCopyFromAndClonePreserveAllComponents():Void
	{
		var vector = new Vector3D(1, 2, 3, 4);
		var copy = new Vector3D().copyFrom(vector);

		Assert.isTrue(vector.setTo(5, 6, 7, 8) == vector);
		Assert.floatEquals(5, vector.x);
		Assert.floatEquals(6, vector.y);
		Assert.floatEquals(7, vector.z);
		Assert.floatEquals(8, vector.w);

		Assert.floatEquals(1, copy.x);
		Assert.floatEquals(2, copy.y);
		Assert.floatEquals(3, copy.z);
		Assert.floatEquals(4, copy.w);

		var clone = vector.clone();
		clone.x = 99;

		Assert.floatEquals(5, vector.x);
		Assert.floatEquals(99, clone.x);
		Assert.floatEquals(8, clone.w);
	}
}
