package cases.display;

import gx.display.Canvas;
import gx.math.Rectangle;
import gx.textures.RenderTexture;
import utest.Assert;
import utest.Test;

@:access(gx.display.Canvas)
@:access(gx.textures.RenderTexture)
class CanvasRasterGridTest extends Test
{
	public function testTranslatedCanvasReusesAnIntegerRasterExtent():Void
	{
		var bounds = new Rectangle(40.25, 50.25, 131.58, 90);
		var scale = 1.2;
		var phase = 0.8;
		Canvas.snapBoundsToPixels(bounds, scale, phase, phase);
		Assert.floatEquals(49, bounds.x * scale + phase);
		Assert.floatEquals(61, bounds.y * scale + phase);
		Assert.equals(158, RenderTexture.nativeExtent(bounds.width, scale));
		Assert.equals(109, RenderTexture.nativeExtent(bounds.height, scale));
	}

	public function testFractionalExtentStillRoundsOut():Void
	{
		Assert.equals(110, RenderTexture.nativeExtent(109.25 / 1.2, 1.2));
		Assert.equals(1, RenderTexture.nativeExtent(0.125, 1.2));
	}
}
