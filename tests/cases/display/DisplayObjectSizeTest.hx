package cases.display;

import gx.display.Quad;
import gx.display.Sprite;
import utest.Assert;
import utest.Test;

/** `width`, `height` and `bounds` are the object's as it is in its parent, whether it has one yet or not. */
class DisplayObjectSizeTest extends Test
{
	private function box():Sprite
	{
		var sprite = new Sprite();
		sprite.addChild(new Quad(50, 20));
		return sprite;
	}

	public function testTheSizeIsTheSameBeforeItIsAdded():Void
	{
		var sprite = box();
		sprite.x = 7;
		sprite.scaleX = 2;
		sprite.scaleY = 3;
		for (added in [false, true])
		{
			if (added) new Sprite().addChild(sprite);
			var when = added ? "added" : "not added yet";
			Assert.floatEquals(100, sprite.width, when);
			Assert.floatEquals(60, sprite.height, when);
			var bounds = sprite.bounds;
			Assert.same([7.0, 0.0, 100.0, 60.0], [bounds.x, bounds.y, bounds.width, bounds.height], when);
		}
	}

	public function testSettingTheSizeBeforeItIsAdded():Void
	{
		var sprite = box();
		for (_ in 0...2)
		{
			sprite.width = 100;
			sprite.height = 60;
			Assert.floatEquals(2, sprite.scaleX);
			Assert.floatEquals(3, sprite.scaleY);
		}
		sprite.width = 25;
		Assert.floatEquals(0.5, sprite.scaleX);
		Assert.floatEquals(25, sprite.width);

		sprite.scaleX = 0;
		sprite.width = 100;
		Assert.floatEquals(2, sprite.scaleX);
	}
}
