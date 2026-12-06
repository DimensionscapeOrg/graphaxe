package cases.display;

import gx.display.Quad;
import gx.display.Sprite;
import gx.math.Matrix;
import utest.Assert;
import utest.Test;

/** Something masked is hit where it is seen: its mask is placed in it, as it is drawn, wherever it is itself, and isn't hit. */
class HitTestMaskTest extends Test {
	public function testWhereverItIs():Void
		for (at in [new Matrix(), new Matrix(1, 0, 0, 1, 40, 25), new Matrix(2, 0, 0, 2, 10, 5), new Matrix(0, 1, -1, 0, 80, 0)]) for (inIt in [false, true]) {
			var root = new Sprite(), window = new Sprite(), item = new Quad(50, 50), shape = new Quad(20, 10);
			shape.x = 5;
			shape.y = 15;
			window.transformationMatrix = at;
			window.addChild(item);
			// Over the item, but it isn't seen there
			if (inIt) window.addChild(shape);
			window.mask = shape;
			root.addChild(window);
			for (y in 0...12) for (x in 0...12) {
				var localX = x * 5 + 1.0, localY = y * 5 + 1.0, seen = localX >= 5 && localX < 25 && localY >= 15 && localY < 25;
				var stageX = at.a * localX + at.c * localY + at.tx, stageY = at.b * localX + at.d * localY + at.ty;
				Assert.isTrue(root.hitTest(stageX, stageY) == (seen ? item : null), '$localX, $localY on $at');
				Assert.equals(seen, item.showsPoint(stageX, stageY));
			}
			root.dispose();
		}
}
