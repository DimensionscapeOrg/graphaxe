package cases.utils;

import gx.utils.Color;
import utest.Assert;
import utest.Test;

class ColorTest extends Test
{
	public function testRgbAndArgbExposeChannels():Void
	{
		var rgb = Color.rgb(0x12, 0x34, 0x56);
		var argb = Color.argb(0xAB, 0x12, 0x34, 0x56);

		Assert.equals(0, rgb.alpha);
		Assert.equals(0x12, rgb.red);
		Assert.equals(0x34, rgb.green);
		Assert.equals(0x56, rgb.blue);
		Assert.equals(0xAB, argb.alpha);
		Assert.equals(0x12, argb.red);
		Assert.equals(0x34, argb.green);
		Assert.equals(0x56, argb.blue);
	}

	public function testChannelMutatorsOnlyChangeRequestedChannel():Void
	{
		var color = Color.argb(0x11, 0x22, 0x33, 0x44);
		var mutated = color.withAlpha(0xAA).withRed(0xBB).withGreen(0xCC).withBlue(0xDD);

		Assert.equals(0x11, color.alpha);
		Assert.equals(0x22, color.red);
		Assert.equals(0x33, color.green);
		Assert.equals(0x44, color.blue);
		Assert.equals(0xAA, mutated.alpha);
		Assert.equals(0xBB, mutated.red);
		Assert.equals(0xCC, mutated.green);
		Assert.equals(0xDD, mutated.blue);
	}

	public function testInterpolateBlendsEachChannelLinearly():Void
	{
		var start = Color.argb(0x00, 0x00, 0x00, 0x00);
		var finish = Color.argb(0xFF, 0xFF, 0x80, 0x40);
		var blended = Color.interpolate(start, finish, 0.5);

		Assert.equals(0x7F, blended.alpha);
		Assert.equals(0x7F, blended.red);
		Assert.equals(0x40, blended.green);
		Assert.equals(0x20, blended.blue);
	}
}
