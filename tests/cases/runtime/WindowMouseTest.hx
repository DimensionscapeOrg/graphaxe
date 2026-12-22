package cases.runtime;

import gx.GraphaxeConfig;
import gx._internal.lime.GraphaxeApplication;
import gx._internal.lime.rendering.GLRenderContext;
import gx.display.Quad;
import gx.display.Sprite;
import gx.events.MouseEvent;
import gx.events.PointerPhase;
import gx.runtime.GraphaxeRuntime;
import gx.runtime.Window;
import utest.Assert;
import utest.Test;

/**
 * The mouse as the two hosts, `Window` and `GraphaxeApplication`, hand it to the stage, when the stage is letterboxed. See
 * `WindowTouchTest` for touches.
 */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx.runtime.Window)
@:access(lime.ui.Window)
@:access(gx._internal.lime.GraphaxeApplication)
class WindowMouseTest extends Test
{
	public function testWhatItWasOverHearsThatItWentIntoABar():Void
	{
		each(function(runtime, log, send)
		{
			send(200, 390, PointerPhase.HOVER);
			runtime.pointerProcessor.advanceTime(0.016);
			Assert.same(["over"], log);
			send(200, 500, PointerPhase.HOVER);
			runtime.pointerProcessor.advanceTime(0.016);
			Assert.same(["over", "out"], log);
			Assert.isFalse(runtime.mouseInStage);
			// Nobody is told of what goes on in the bar
			var moves = 0;
			runtime.stage.addEventListener(MouseEvent.MOUSE_MOVE, _ -> moves++);
			send(210, 510, PointerPhase.HOVER);
			runtime.pointerProcessor.advanceTime(0.016);
			Assert.equals(0, moves);
		});
	}

	/** Both within a frame, and no move after. */
	public function testItLeavesAtOnce():Void
	{
		each(function(runtime, log, send)
		{
			send(200, 390, PointerPhase.HOVER);
			send(200, 500, PointerPhase.HOVER);
			runtime.pointerProcessor.advanceTime(0.016);
			Assert.same(["over", "out"], log);
			Assert.equals(0, runtime.pointerProcessor.numCurrentPointers);
		});
	}

	public function testADragGoesOnInABar():Void
	{
		each(function(runtime, log, send)
		{
			var moves:Array<Float> = [];
			runtime.stage.addEventListener(MouseEvent.MOUSE_MOVE, _ -> moves.push(runtime.stage.mouseY));
			send(200, 300, PointerPhase.BEGAN);
			runtime.pointerProcessor.advanceTime(0.016);
			for (y in [500, 700])
			{
				send(200, y, PointerPhase.MOVED);
				runtime.pointerProcessor.advanceTime(0.016);
			}
			Assert.same([500.0, 700.0], moves);
			var ups = 0;
			runtime.stage.addEventListener(MouseEvent.MOUSE_UP, _ -> ups++);
			send(200, 700, PointerPhase.ENDED);
			send(200, 700, PointerPhase.HOVER);
			runtime.pointerProcessor.advanceTime(0.016);
			Assert.equals(1, ups);
			Assert.equals(2, moves.length);
			Assert.equals(0, runtime.pointerProcessor.numCurrentPointers);
		});
	}

	public function testAPressInABarPressesNothing():Void
	{
		each(function(runtime, log, send)
		{
			var downs = 0;
			runtime.stage.addEventListener(MouseEvent.MOUSE_DOWN, _ -> downs++);
			runtime.stage.addEventListener(MouseEvent.CLICK, _ -> downs++);
			send(200, 500, PointerPhase.BEGAN);
			send(200, 300, PointerPhase.MOVED);
			send(200, 300, PointerPhase.ENDED);
			runtime.pointerProcessor.advanceTime(0.016);
			Assert.equals(0, downs);
		});
	}

	/** Runs `body` through each host: a 400 by 800 window whose stage, all of it a quad, is the upper 400 by 400. */
	private function each(body:GraphaxeRuntime->Array<String>->(Float->Float->PointerPhase->Void)->Void):Void
	{
		var previousRuntime = GraphaxeRuntime.current;
		for (primary in [false, true])
		{
			var root = new Sprite(), quad = new Quad(400, 400), log:Array<String> = [];
			root.addChild(quad);
			quad.addEventListener(MouseEvent.MOUSE_OVER, _ -> log.push("over"));
			quad.addEventListener(MouseEvent.MOUSE_OUT, _ -> log.push("out"));
			var runtime = new GraphaxeRuntime(new GraphaxeConfig(400, 400), function() return root, new MouseProbeContext());
			var native:lime.ui.Window = Type.createEmptyInstance(lime.ui.Window);
			native.__width = 400;
			native.__height = 800;
			var send:Float->Float->PointerPhase->Void;
			if (primary)
			{
				var app:GraphaxeApplication = Type.createEmptyInstance(GraphaxeApplication);
				app.runtime = runtime;
				app.__window = native;
				app.viewX = app.viewY = 0.0;
				app.viewScaleX = app.viewScaleY = 1.0;
				app.stageViewWidth = app.stageViewHeight = 400.0;
				send = (x, y, phase) -> app.handlePointer(x, y, phase, 0);
			}
			else
			{
				var window:Window = Type.createEmptyInstance(Window);
				window.runtime = runtime;
				window.nativeWindow = native;
				window.viewX = window.viewY = 0.0;
				window.viewScaleX = window.viewScaleY = 1.0;
				window.stageViewWidth = window.stageViewHeight = 400.0;
				send = (x, y, phase) -> window.handlePointer(x, y, phase, 0);
			}
			body(runtime, log, send);
			runtime.dispose();
		}
		GraphaxeRuntime.__setCurrentRuntime(previousRuntime);
	}
}

private class MouseProbeContext extends GLRenderContext
{
	public function new() super();

	override public function flushCommands():Void {}
}
