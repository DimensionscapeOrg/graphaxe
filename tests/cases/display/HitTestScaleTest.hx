package cases.display;

import gx.display.Quad;
import gx.display.Sprite;
import utest.Assert;
import utest.Test;

/** Something with no width or height left isn't seen, so no point hits it, as a popup before it grows. */
class HitTestScaleTest extends Test
{
	public function testNothingFlatIsHit():Void
	{
		for (flat in [[0.0, 0.0], [0.0, 1.0], [1.0, 0.0]])
		{
			var root = new Sprite(), below = new Quad(100, 100), popup = new Sprite(), button = new Quad(50, 50);
			root.addChild(below);
			popup.addChild(button);
			root.addChild(popup);
			popup.x = popup.y = 200;
			popup.scaleX = flat[0];
			popup.scaleY = flat[1];
			Assert.isTrue(root.hitTest(20, 20) == below, 'scale $flat');

			popup.x = popup.y = 0;
			popup.scaleX = popup.scaleY = 1;
			Assert.isTrue(root.hitTest(20, 20) == button);
		}
	}

	public function testAFlatShapeInAMaskCoversNothing():Void
	{
		var root = new Sprite(), item = new Quad(100, 100), mask = new Sprite(), shape = new Quad(50, 50);
		mask.addChild(shape);
		item.mask = mask;
		root.addChild(item);
		Assert.isTrue(root.hitTest(20, 20) == item);
		shape.scaleX = 0;
		Assert.isNull(root.hitTest(20, 20));

		// Nor a mask that is flat itself
		shape.scaleX = 1;
		mask.scaleY = 0;
		Assert.isNull(root.hitTest(20, 20));
	}
}
