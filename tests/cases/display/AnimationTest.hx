package cases.display;

import gx.display.Animation;
import gx.display.Sprite;
import gx.events.Event;
import gx.motion.Juggler;
import gx.textures.Texture;
import gx.textures.TextureData;
import utest.Assert;
import utest.Test;

/** An animation comes to its end, and what its listeners do about that holds. */
class AnimationTest extends Test
{
	// A second a frame
	private function animation(loop:Bool):Animation
	{
		var made = new Animation([for (i in 0...3) new Texture(new TextureData(8 + i, 8, null, false))], 1);
		made.loop = loop;
		return made;
	}

	public function testOneThatEndsIsCompleteAsItSaysSo():Void
	{
		var one = animation(false), heard:Array<Bool> = [];
		one.addEventListener(Event.COMPLETE, function(_:Event):Void heard.push(one.isComplete && !one.isPlaying && one.currentFrame == 2));
		one.advanceTime(2.5);
		Assert.same([], heard);
		one.advanceTime(1);
		one.advanceTime(5);
		Assert.same([true], heard);
		Assert.equals(2, one.currentFrame);
		Assert.floatEquals(10, one.width);
	}

	public function testOneMayBeDisposedAsItEnds():Void
	{
		for (loop in [false, true])
		{
			var layer = new Sprite(), juggler = new Juggler(), explosion = animation(loop), after = 0;
			layer.addChild(explosion);
			juggler.add(explosion);
			juggler.repeatCall(() -> after++, 0.5, 0);
			explosion.addEventListener(Event.COMPLETE, function(_:Event):Void explosion.removeFromParent(true));
			for (_ in 0...10) juggler.advanceTime(0.5);
			Assert.equals(0, layer.numChildren);
			Assert.isFalse(explosion.isPlaying);
			Assert.equals(10, after);
		}
	}

	public function testOneDisposedWhileItPlaysStops():Void
	{
		var one = animation(true);
		one.advanceTime(0.5);
		one.dispose();
		one.advanceTime(5);
		Assert.isFalse(one.isPlaying);

		// By what one of its frames does, too
		var other = animation(true);
		other.setFrameAction(1, () -> other.dispose());
		other.advanceTime(5);
		Assert.equals(1, other.currentFrame);
	}

	public function testOnePlayedAgainAsItEndsPlays():Void
	{
		var one = animation(false), ends = 0;
		one.addEventListener(Event.COMPLETE, function(_:Event):Void
		{
			ends++;
			if (ends > 1) return;
			one.stop();
			one.play();
		});
		one.advanceTime(3);
		Assert.isTrue(one.isPlaying);
		Assert.equals(0, one.currentFrame);
		one.advanceTime(3);
		Assert.equals(2, ends);
		Assert.isTrue(one.isComplete);
	}

	public function testWhetherItLoopsMayBeDecidedAsItEnds():Void
	{
		var one = animation(true);
		one.addEventListener(Event.COMPLETE, function(_:Event):Void one.loop = !one.loop);
		one.advanceTime(3.5);
		Assert.isTrue(one.isComplete);

		var other = animation(false);
		other.addEventListener(Event.COMPLETE, function(_:Event):Void other.loop = true);
		other.advanceTime(3.5);
		Assert.isTrue(other.isPlaying);
		Assert.equals(0, other.currentFrame);
		Assert.floatEquals(0.5, other.currentTime);
	}
}
