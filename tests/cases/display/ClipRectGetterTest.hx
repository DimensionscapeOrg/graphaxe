package cases.display;

import gx.display.Sprite;
import utest.Assert;
import utest.Test;

/**
 * Regression coverage for the gx.display.DisplayObject.clipRect getter.
 *
 * get_clipRect used to return the internal Rectangle directly, so callers could
 * mutate the clip region in place and bypass invalidation. The fix returns a
 * defensive clone (mirroring the clone-on-set contract); setClipRectTo remains
 * the allocation-free in-place edit path.
 */
class ClipRectGetterTest extends Test
{
	public function testClipRectGetterReturnsClone():Void
	{
		var s = new Sprite();
		s.setClipRectTo(10.0, 20.0, 30.0, 40.0);

		var a = s.clipRect;
		var b = s.clipRect;
		Assert.notNull(a);
		Assert.isFalse(a == b); // distinct clones, not the shared internal rectangle

		// Mutating the returned rectangle must not change the stored clip region.
		a.width = 999.0;
		var c = s.clipRect;
		Assert.floatEquals(30.0, c.width);
	}

	public function testNullClipRectStaysNull():Void
	{
		var s = new Sprite();
		Assert.isNull(s.clipRect);
	}
}
