package cases.display;

import gx.display.Quad;
import gx.display.Sprite;
import gx.errors.ArgumentError;
import utest.Assert;
import utest.Test;

/** What can be a child of what. */
class ChildListTest extends Test
{
	public function testNothingGoesIntoItself():Void
	{
		var outer = new Sprite(), inner = new Sprite(), leaf = new Sprite(), beside = new Quad(5, 5);
		outer.addChild(beside);
		outer.addChild(inner);
		inner.addChild(leaf);

		Assert.raises(() -> outer.addChild(outer), ArgumentError);
		Assert.raises(() -> inner.addChild(outer), ArgumentError);
		Assert.raises(() -> leaf.addChildAt(outer, 0), ArgumentError);

		// And it is all as it was
		Assert.isNull(outer.parent);
		Assert.equals(2, outer.numChildren);
		Assert.isTrue(inner.parent == outer);
		Assert.equals(0, leaf.numChildren);

		// A child may go further in or out
		leaf.addChild(beside);
		outer.addChild(leaf);
		Assert.isTrue(leaf.parent == outer);
		Assert.isTrue(beside.parent == leaf);
	}
}
