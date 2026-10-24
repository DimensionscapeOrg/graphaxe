package cases.runtime;

import gx.display.Stage;
import gx.runtime.GraphaxeRuntime;
import gx.utils.TimeTools;
import utest.Assert;
import utest.Test;

/**
 * Unchanged-frame skipping and idle frame pacing: when a window may drop to `idleFrameRate`, and what brings it
 * back (input, a present request, changes on back-to-back frames). A caret blink or a keep-alive frame must not.
 */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx.display.Stage)
class FramePacingTest extends Test
{
	function idleRuntime():GraphaxeRuntime
	{
		var runtime = Type.createEmptyInstance(GraphaxeRuntime);
		runtime.disposed = false;
		runtime.faulted = false;
		runtime.stage = new Stage(320, 240);
		runtime.stage._renderDirty = false;
		runtime.skipUnchangedFrames = true;
		runtime.unchangedFrameKeepAlive = 1.0;
		runtime.idleFrameRate = 10.0;
		runtime.idleFrameRateDelay = 1.0;
		runtime.presentRequested = false;
		runtime.keepAliveFrame = false;
		var past = TimeTools.nowSeconds() - 5.0;
		runtime.lastPresentedAt = TimeTools.nowSeconds();
		runtime.lastInputAt = past;
		runtime.lastChangeAt = past;
		runtime.lastAnimatedAt = past;
		return runtime;
	}

	function testIdleOnlyWhenOptedIn():Void
	{
		var runtime = idleRuntime();
		Assert.isTrue(runtime.idleForFramePacing());
		runtime.idleFrameRate = 0.0;
		Assert.isFalse(runtime.idleForFramePacing(), "idleFrameRate 0 never lowers the rate");
		runtime.idleFrameRate = 10.0;
		runtime.skipUnchangedFrames = false;
		Assert.isFalse(runtime.idleForFramePacing(), "pacing needs unchanged-frame skipping");
	}

	function testInputWakesAtOnce():Void
	{
		var runtime = idleRuntime();
		var woken = 0;
		runtime.wakeListener = () -> woken++;
		runtime.noteInput();
		Assert.equals(1, woken);
		Assert.isFalse(runtime.idleForFramePacing(), "recent input keeps the full rate");
		runtime.lastInputAt -= 2.0;
		Assert.isTrue(runtime.idleForFramePacing(), "idle again after the delay");
	}

	function testPresentRequestWakes():Void
	{
		var runtime = idleRuntime();
		var woken = 0;
		runtime.wakeListener = () -> woken++;
		runtime.requestPresent();
		Assert.equals(1, woken);
		Assert.isTrue(runtime.needsFrame());
	}

	function testBackToBackChangesCountAsAnimation():Void
	{
		var runtime = idleRuntime();
		var now = TimeTools.nowSeconds();
		runtime.notePresented(now - 0.1);
		runtime.notePresented(now);
		Assert.isFalse(runtime.idleForFramePacing(), "changes one idle frame apart are an animation");
	}

	function testCaretBlinkStaysIdle():Void
	{
		var runtime = idleRuntime();
		var now = TimeTools.nowSeconds();
		runtime.notePresented(now - 1.0);
		runtime.notePresented(now - 0.5);
		runtime.notePresented(now);
		Assert.isTrue(runtime.idleForFramePacing(), "a change every half second is not an animation");
	}

	function testKeepAliveFramesAreNotChanges():Void
	{
		var runtime = idleRuntime();
		runtime.lastPresentedAt = TimeTools.nowSeconds() - 2.0;
		Assert.isTrue(runtime.needsFrame(), "the keep-alive asks for a frame");
		Assert.isTrue(runtime.keepAliveFrame);
		var now = TimeTools.nowSeconds();
		runtime.lastChangeAt = now - 0.05;
		runtime.notePresented(now);
		Assert.isTrue(runtime.idleForFramePacing(), "a keep-alive frame right after a change is not an animation");
		Assert.isFalse(runtime.keepAliveFrame);
	}

	function testUnchangedFrameIsSkipped():Void
	{
		var runtime = idleRuntime();
		Assert.isFalse(runtime.needsFrame(), "nothing changed and the keep-alive is not due");
		runtime.stage._renderDirty = true;
		Assert.isTrue(runtime.needsFrame(), "an invalidated stage draws");
		Assert.isFalse(runtime.keepAliveFrame);
	}
}
