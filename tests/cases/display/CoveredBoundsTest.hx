package cases.display;

import gx.display.DisplayObject;
import gx.display.Sprite;
import gx.math.Rectangle;
import utest.Assert;
import utest.Test;

/**
	Bounds wanted only for the part of a container that shows (`__getLocalBoundsCovering`): what is measured stops once that
	part is covered, and overlaps it in the same rectangle as all of the bounds would.
**/
@:access(gx.display.DisplayObjectContainer)
class CoveredBoundsTest extends Test
{
	public function testStopsOnceCovered():Void
	{
		var root = new Sprite(), ground = new Box(-10, -10, 120, 120), others = [for (i in 0...5) new Box(i * 50, 500, 10, 10)];
		root.addChild(ground);
		for (other in others) root.addChild(other);

		var found = root.__getLocalBoundsCovering(new Rectangle(0, 0, 100, 100), new Rectangle());
		Assert.isTrue(found.containsRect(new Rectangle(0, 0, 100, 100)));
		Assert.equals(1, ground.measured);
		for (other in others) Assert.equals(0, other.measured, "what is past it isn't measured");
	}

	public function testStopsInsideNestedContainers():Void
	{
		var root = new Sprite(), world = new Sprite(), layer = new Sprite(), ground = new Box(0, 0, 400, 400), tree = new Box(900, 0, 10, 10),
			beside = new Box(0, 900, 10, 10);
		layer.addChild(ground);
		layer.addChild(tree);
		layer.rotation = Math.PI / 2;
		world.addChild(layer);
		world.addChild(beside);
		world.x = 300;
		world.scaleX = world.scaleY = 2;
		root.addChild(world);

		// The layer, turned about its corner, is 800 wide to the left of x = 300
		root.__getLocalBoundsCovering(new Rectangle(0, 10, 100, 100), new Rectangle());
		Assert.equals(1, ground.measured);
		Assert.equals(0, tree.measured);
		Assert.equals(0, beside.measured);
	}

	/** As where the edge of the world is at the edge of the screen. */
	public function testBoundsThatEndWhereItDoesCoverIt():Void
	{
		for (at in [0.0, 0.1, -33.3, 1234.567])
			for (scale in [1.0, 3.0, 0.7])
			{
				var root = new Sprite(), world = new Sprite(), far = new Box(500, 500, 10, 10);
				world.addChild(new Box(0, 0, 100, 100));
				world.addChild(far);
				world.x = world.y = at;
				world.scaleX = world.scaleY = scale;
				root.addChild(world);
				root.addChild(new Box(0, 0, 1, 1));
				var edge = world.transformationMatrix.transformBounds(new Rectangle(0, 0, 50, 50));
				Assert.isTrue(root.__getLocalBoundsCovering(edge, new Rectangle()).containsRect(edge));
				if (at == 0) Assert.equals(0, far.measured);
			}
	}

	public function testSeveralChildrenCoverItTogether():Void
	{
		var root = new Sprite(), left = new Box(0, 0, 50, 100), right = new Box(50, 0, 50, 100), last = new Box(500, 0, 10, 10);
		for (child in [left, right, last]) root.addChild(child);
		root.__getLocalBoundsCovering(new Rectangle(0, 0, 100, 100), new Rectangle());
		Assert.equals(1, right.measured);
		Assert.equals(0, last.measured);
	}

	public function testWhatCantBeCoveredIsMeasuredInFull():Void
	{
		var root = new Sprite();
		root.addChild(new Box(10, 10, 20, 20));
		root.addChild(new Box(60, 70, 20, 20));
		var found = root.__getLocalBoundsCovering(new Rectangle(0, 0, 100, 100), new Rectangle());
		Assert.isTrue(found.equals(new Rectangle(10, 10, 70, 80)));
		found = new Sprite().__getLocalBoundsCovering(new Rectangle(0, 0, 100, 100), found);
		Assert.isTrue(found.equals(new Rectangle(0, 0, 0, 0)), "nothing in it");
	}

	public function testItIsForgottenAfterwards():Void
	{
		var root = new Sprite(), inner = new Sprite(), far = new Box(500, 500, 10, 10);
		inner.addChild(new Box(0, 0, 200, 200));
		inner.addChild(far);
		root.addChild(inner);
		root.__getLocalBoundsCovering(new Rectangle(0, 0, 100, 100), new Rectangle());
		Assert.equals(0, far.measured);
		Assert.isTrue(inner.getLocalBounds().equals(new Rectangle(0, 0, 510, 510)));
		Assert.isTrue(root.getLocalBounds().equals(new Rectangle(0, 0, 510, 510)));
	}

	public function testBoundsOfItsOwnAreKept():Void
	{
		// One that says nothing of what is in it
		var root = new Sprite(), fixed = new FixedBounds();
		fixed.addChild(new Box(0, 0, 500, 500));
		root.addChild(fixed);
		Assert.isTrue(root.__getLocalBoundsCovering(new Rectangle(0, 0, 100, 100), new Rectangle()).equals(new Rectangle(0, 0, 30, 30)));

		// And one that takes away from what it measured, which stopping short would leave too little of
		var inset = new InsetBounds();
		inset.addChild(new Box(0, 0, 100, 100));
		inset.addChild(new Box(0, 0, 500, 500));
		Assert.isTrue(inset.__getLocalBoundsCovering(new Rectangle(0, 0, 100, 100), new Rectangle()).equals(new Rectangle(0, 0, 480, 480)));
	}

	public function testASquashedChildIsMeasured():Void
	{
		var root = new Sprite(), flat = new Sprite();
		flat.addChild(new Box(0, 0, 500, 500));
		flat.scaleX = 0;
		root.addChild(flat);
		Assert.isTrue(root.__getLocalBoundsCovering(new Rectangle(0, 0, 100, 100), new Rectangle()).equals(new Rectangle(0, 0, 0, 500)));
	}

	/** Over many trees of all sorts, it is what measuring everything says. */
	public function testItIsTheSameAsMeasuringEverything():Void
	{
		var seed = 12345, stopped = 0;
		function random():Float
		{
			seed = (seed * 16807) % 2147483647;
			return seed / 2147483647;
		}
		function grow(depth:Int, into:Sprite):Int
		{
			var count = 0;
			for (_ in 0...1 + Std.int(random() * 5))
			{
				var child:DisplayObject;
				if (depth > 0 && random() < 0.5)
				{
					var sprite = new Sprite();
					count += grow(depth - 1, sprite);
					child = sprite;
				}
				else child = new Box(random() * 200 - 100, random() * 200 - 100, random() * 300, random() * 300);
				child.x = random() * 100 - 50;
				child.y = random() * 100 - 50;
				if (random() < 0.5) child.scaleX = random() * 4 - 2;
				if (random() < 0.5) child.scaleY = random() * 4 - 2;
				if (random() < 0.3) child.rotation = random() * 6;
				into.addChild(child);
				count++;
			}
			return count;
		}
		for (_ in 0...2000)
		{
			var root = new Sprite();
			grow(3, root);
			var cover = new Rectangle(random() * 100 - 50, random() * 100 - 50, 1 + random() * 100, 1 + random() * 100);
			var all = root.getLocalBounds(new Rectangle()), before = measuredIn(root);
			var found = root.__getLocalBoundsCovering(cover, new Rectangle());
			if (measuredIn(root) - before < before) stopped++;

			if (all.containsRect(cover)) Assert.isTrue(found.containsRect(cover), '$found short of $cover');
			else Assert.isTrue(found.equals(all), '$found for $all');
		}
		Assert.isTrue(stopped > 100, 'it stopped early in $stopped');
	}

	static function measuredIn(object:DisplayObject):Int
	{
		var box = Std.downcast(object, Box);
		if (box != null) return box.measured;
		var sprite:Sprite = cast object, sum = 0;
		for (i in 0...sprite.numChildren) sum += measuredIn(sprite.getChildAt(i));
		return sum;
	}
}

/** Something of so large bounds, that counts the times they are asked for. */
private class Box extends DisplayObject
{
	public var measured = 0;

	var box:Rectangle;

	public function new(x:Float, y:Float, width:Float, height:Float)
	{
		super();
		box = new Rectangle(x, y, width, height);
	}

	override public function getLocalBounds(?out:Rectangle):Rectangle
	{
		measured++;
		return (out == null ? new Rectangle() : out).copyFrom(box);
	}
}

private class FixedBounds extends Sprite
{
	override public function getLocalBounds(?out:Rectangle):Rectangle
	{
		return (out == null ? new Rectangle() : out).setTo(0, 0, 30, 30);
	}
}

private class InsetBounds extends Sprite
{
	override public function getLocalBounds(?out:Rectangle):Rectangle
	{
		var bounds = super.getLocalBounds(out);
		return bounds.setTo(bounds.x, bounds.y, bounds.width - 20, bounds.height - 20);
	}
}
