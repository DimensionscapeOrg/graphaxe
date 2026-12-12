package cases.runtime;

import gx.GraphaxeConfig;
import gx._internal.lime.rendering.GLRenderContext;
import gx.audio.AudioEngine;
import gx.display.Sprite;
import gx.runtime.GraphaxeRuntime;
import utest.Assert;
import utest.Test;

/** Whose audio engine is whose: a runtime disposes the one it made, not the one it was given. */
class RuntimeAudioEngineTest extends Test
{
	private var previous:GraphaxeRuntime;

	public function setup():Void
	{
		previous = GraphaxeRuntime.current;
	}

	public function teardown():Void
	{
		@:privateAccess GraphaxeRuntime.__setCurrentRuntime(previous);
	}

	public function testAnEngineTwoRuntimesShareOutlivesTheFirst():Void
	{
		var shared = new AudioEngine();
		var first = createRuntime();
		var second = createRuntime();
		first.setAudioEngine(shared);
		second.setAudioEngine(shared);
		first.dispose();
		Assert.isFalse(isDisposed(shared));
		second.dispose();
		Assert.isFalse(isDisposed(shared));
		shared.dispose();
	}

	public function testTheRuntimesOwnEngineGoesWithIt():Void
	{
		var runtime = createRuntime();
		var own = runtime.audio;
		runtime.dispose();
		Assert.isTrue(isDisposed(own));
	}

	public function testReplacingAnEngineDisposesOnlyTheRuntimesOwn():Void
	{
		var runtime = createRuntime();
		var own = runtime.audio;
		var mine = new AudioEngine();
		runtime.setAudioEngine(mine);
		Assert.isTrue(isDisposed(own));
		runtime.setAudioEngine(mine); // the same one again changes nothing
		Assert.isTrue(runtime.audio == mine);

		runtime.setAudioEngine(null);
		Assert.isFalse(isDisposed(mine));
		var fresh = runtime.audio;
		Assert.isFalse(fresh == mine);
		runtime.setAudioEngine(fresh); // still the runtime's own
		runtime.dispose();
		Assert.isTrue(isDisposed(fresh));
		mine.dispose();
	}

	private static function createRuntime():GraphaxeRuntime
	{
		return new GraphaxeRuntime(new GraphaxeConfig(32, 32), () -> new Sprite(), new QuietContext());
	}

	private static function isDisposed(engine:AudioEngine):Bool
	{
		return @:privateAccess engine.disposed;
	}
}

private class QuietContext extends GLRenderContext
{
	public function new()
	{
		super();
	}

	public override function abandonContext():Bool
	{
		return true;
	}

	public override function invalidate():Void {}
	public override function flushCommands():Void {}
}
