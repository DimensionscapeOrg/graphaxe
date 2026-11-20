package cases.display;

import gx.display.Quad;
import gx.display.Sprite;
import utest.Assert;
import utest.Test;

/**
 * DisplayObject.showsPoint: whether a stage point would show an object through every clip, mask and hidden
 * ancestor above it, as a list clipped to a window asks before answering the pointer.
 */
class ShowsPointTest extends Test
{
	public function testNothingClipsShowsEverywhere():Void
	{
		var root = new Sprite();
		var item = new Quad(10, 10, 0xFFFFFF);
		root.addChild(item);
		Assert.isTrue(item.showsPoint(-500, 900));
	}

	public function testAncestorClipInItsOwnSpace():Void
	{
		var root = new Sprite();
		var window = new Sprite();
		window.x = 100;
		window.y = 50;
		window.setClipRectTo(0, 0, 200, 100);
		root.addChild(window);
		var list = new Sprite();
		list.y = -300; // scrolled: the clip stays with the window
		window.addChild(list);
		var item = new Quad(10, 10, 0xFFFFFF);
		list.addChild(item);

		Assert.isTrue(item.showsPoint(150, 100));
		Assert.isTrue(item.showsPoint(100, 50));
		Assert.isFalse(item.showsPoint(99, 100)); // left of the window
		Assert.isFalse(item.showsPoint(150, 151)); // below it
		Assert.isFalse(item.showsPoint(150, 40)); // above it
	}

	public function testScaledAncestorClip():Void
	{
		var root = new Sprite();
		root.scaleX = root.scaleY = 2;
		root.setClipRectTo(0, 0, 50, 50);
		var item = new Quad(10, 10, 0xFFFFFF);
		root.addChild(item);
		Assert.isTrue(item.showsPoint(99, 99));
		Assert.isFalse(item.showsPoint(101, 10));
	}

	public function testOwnClipCounts():Void
	{
		var item = new Sprite();
		item.setClipRectTo(0, 0, 20, 20);
		Assert.isTrue(item.showsPoint(5, 5));
		Assert.isFalse(item.showsPoint(25, 5));
	}

	public function testHiddenAncestorShowsNothing():Void
	{
		var root = new Sprite();
		var layer = new Sprite();
		root.addChild(layer);
		var item = new Quad(10, 10, 0xFFFFFF);
		layer.addChild(item);
		layer.visible = false;
		Assert.isFalse(item.showsPoint(5, 5));
		layer.visible = true;
		Assert.isTrue(item.showsPoint(5, 5));
	}

	public function testAncestorMask():Void
	{
		var root = new Sprite();
		var window = new Sprite();
		root.addChild(window);
		var shape = new Quad(40, 40, 0xFFFFFF);
		shape.x = 10;
		shape.y = 10;
		window.mask = shape;
		var item = new Quad(100, 100, 0xFFFFFF);
		window.addChild(item);
		Assert.isTrue(item.showsPoint(30, 30));
		Assert.isFalse(item.showsPoint(5, 30));
		Assert.isFalse(item.showsPoint(30, 60));
	}
}
