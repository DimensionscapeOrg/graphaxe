package cases.display;

import gx.display.CanvasGraphics;
import utest.Assert;
import utest.Test;

/** `drawRoundRect` with no rounding draws a plain rectangle, as Flash and OpenFL do, rather than nothing. */
@:access(gx.display.CanvasGraphics)
class CanvasRoundRectTest extends Test
{
	public function testZeroCornersDrawAPlainRectangle():Void
	{
		for (corners in [[0.0, null], [0.0, 0.0], [8.0, 0.0], [-4.0, null]])
		{
			var graphics = new CanvasGraphics(function() {});
			graphics.drawRoundRect(10, 20, 30, 40, corners[0], corners[1]);
			Assert.equals(1, graphics.commands.length, 'one command for corners $corners');
			Assert.equals("DrawRect", Type.enumConstructor(graphics.commands[0]), 'a plain rectangle for corners $corners');
			Assert.equals(30.0, graphics.bounds.width);
			Assert.equals(40.0, graphics.bounds.height);
		}
	}

	public function testRoundedCornersStayRounded():Void
	{
		var graphics = new CanvasGraphics(function() {});
		graphics.drawRoundRect(0, 0, 30, 40, 8);
		Assert.equals("DrawRoundRect", Type.enumConstructor(graphics.commands[0]));
		graphics.drawRoundRect(0, 0, 0, 40, 0);
		Assert.equals(1, graphics.commands.length, "an empty rectangle still draws nothing");
	}
}
