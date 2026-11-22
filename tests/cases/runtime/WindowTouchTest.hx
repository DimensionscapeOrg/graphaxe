package cases.runtime;

import gx.GraphaxeConfig;
import gx._internal.lime.GraphaxeApplication;
import gx._internal.lime.rendering.GLRenderContext;
import gx.display.Sprite;
import gx.events.TouchPhase;
import gx.runtime.GraphaxeRuntime;
import gx.runtime.Window;
import gx.ui.VirtualDPad;
import gx.ui.VirtualDPadDirection;
import lime.ui.Touch;
import utest.Assert;
import utest.Test;

/**
 * Touches as the two hosts, `Window` and `GraphaxeApplication`, hand them to the stage, when the stage is
 * letterboxed. A thumb that begins on a control can slide into a bar and lift there; the control must hear it, or it
 * stays held.
 */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx.runtime.Window)
@:access(lime.ui.Window)
@:access(gx._internal.lime.GraphaxeApplication)
class WindowTouchTest extends Test
{
	public function testATouchThatLiftsInALetterboxBarLetsGo():Void
	{
		each(function(runtime, dpad, send)
		{
			send(5, 0.5, 0.1, TouchPhase.BEGAN, false);
			runtime.pointerProcessor.advanceTime(0.016);
			Assert.equals(VirtualDPadDirection.UP, dpad.direction);
			// The bar is the lower half of the window.
			send(5, 0.5, 0.8, TouchPhase.MOVED, false);
			runtime.pointerProcessor.advanceTime(0.016);
			Assert.equals(VirtualDPadDirection.DOWN, dpad.direction, "still steered from the bar");
			send(5, 0.5, 0.8, TouchPhase.ENDED, false);
			runtime.pointerProcessor.advanceTime(0.016);
			Assert.equals(VirtualDPadDirection.NONE, dpad.direction, "lifted in the bar");
			Assert.isFalse(dpad.isHeld);
		});
	}

	public function testATouchCancelledInABarLetsGo():Void
	{
		each(function(runtime, dpad, send)
		{
			send(5, 0.5, 0.1, TouchPhase.BEGAN, false);
			runtime.pointerProcessor.advanceTime(0.016);
			Assert.isTrue(dpad.isHeld);
			send(5, 0.5, 0.8, TouchPhase.ENDED, true);
			runtime.pointerProcessor.advanceTime(0.016);
			Assert.isFalse(dpad.isHeld);
		});
	}

	public function testATouchThatBeginsInABarPressesNothing():Void
	{
		each(function(runtime, dpad, send)
		{
			send(5, 0.5, 0.8, TouchPhase.BEGAN, false);
			send(5, 0.5, 0.1, TouchPhase.MOVED, false);
			runtime.pointerProcessor.advanceTime(0.016);
			Assert.isFalse(dpad.isHeld);
			send(5, 0.5, 0.1, TouchPhase.ENDED, false);
			runtime.pointerProcessor.advanceTime(0.016);
			Assert.equals(0, runtime.pointerProcessor.numCurrentPointers);
		});
	}

	/** Runs `body` through each host: a 400 by 800 window whose stage, a D-pad, is the upper 400 by 400. */
	private function each(body:GraphaxeRuntime->VirtualDPad->(Int->Float->Float->TouchPhase->Bool->Void)->Void):Void
	{
		var previousRuntime = GraphaxeRuntime.current;
		for (primary in [false, true])
		{
			var root = new Sprite();
			var dpad = new VirtualDPad(false);
			dpad.setSize(400, 400);
			root.addChild(dpad);
			var runtime = new GraphaxeRuntime(new GraphaxeConfig(400, 400), function() return root, new TouchProbeContext());
			var native:lime.ui.Window = Type.createEmptyInstance(lime.ui.Window);
			native.__width = 400;
			native.__height = 800;
			var send:Int->Float->Float->TouchPhase->Bool->Void;
			if (primary)
			{
				var app:GraphaxeApplication = Type.createEmptyInstance(GraphaxeApplication);
				app.runtime = runtime;
				app.__window = native;
				app.viewX = app.viewY = 0.0;
				app.viewScaleX = app.viewScaleY = 1.0;
				app.stageViewWidth = app.stageViewHeight = 400.0;
				send = function(id, x, y, phase, cancelled) app.handleTouch(new Touch(x, y, id, 0, 0, 1, 0), phase, cancelled);
			}
			else
			{
				var window:Window = Type.createEmptyInstance(Window);
				window.runtime = runtime;
				window.nativeWindow = native;
				window.viewX = window.viewY = 0.0;
				window.viewScaleX = window.viewScaleY = 1.0;
				window.stageViewWidth = window.stageViewHeight = 400.0;
				send = function(id, x, y, phase, cancelled) window.handleTouch(new Touch(x, y, id, 0, 0, 1, 0), phase, cancelled);
			}
			body(runtime, dpad, send);
			runtime.dispose();
		}
		GraphaxeRuntime.__setCurrentRuntime(previousRuntime);
	}
}

private class TouchProbeContext extends GLRenderContext
{
	public function new() super();

	override public function flushCommands():Void {}
}
