package cases.runtime;

import gx.GraphaxeConfig;
import gx._internal.lime.GraphaxeApplication;
import gx._internal.lime.rendering.GLRenderContext;
import gx.display.Sprite;
import gx.events.UncaughtErrorEvent;
import gx.events.UncaughtErrorPhase;
import gx.runtime.GraphaxeRuntime;
import lime.app.Application;
import utest.Assert;
import utest.Test;

/** An error that leaves the host's event loop, thrown by a timer as an example, where no phase of the runtime sees it. */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx._internal.lime.GraphaxeApplication)
@:access(lime.app.Application)
class HostErrorTest extends Test
{
	var app:GraphaxeApplication;
	var current:Application;
	var phases:Array<UncaughtErrorPhase>;
	var previousRuntime:GraphaxeRuntime;
	var runtime:GraphaxeRuntime;

	function setup():Void
	{
		current = Application.current;
		previousRuntime = GraphaxeRuntime.current;
		runtime = new GraphaxeRuntime(new GraphaxeConfig(32, 32), () -> new Sprite(), new GLRenderContext());
		phases = [];
		runtime.addEventListener(UncaughtErrorEvent.UNCAUGHT_ERROR, function(event:UncaughtErrorEvent)
		{
			phases.push(event.phase);
			event.handle();
		});
		app = Type.createEmptyInstance(GraphaxeApplication);
		app.runtime = runtime;
		var backend:Dynamic = {exec: () -> throw "host"};
		app.__backend = cast backend;
	}

	function teardown():Void
	{
		Application.current = current;
		GraphaxeRuntime.__setCurrentRuntime(previousRuntime);
	}

	public function testItIsReportedAndThrownOn():Void
	{
		Assert.equals("host", thrown());
		Assert.same([UncaughtErrorPhase.HOST], phases);
	}

	/** An error that a listener handled before is over, and has nothing to do with this one. */
	public function testAfterOneThatWasHandled():Void
	{
		runtime.handleUncaughtError(UncaughtErrorPhase.UPDATE, "before");
		Assert.equals("host", thrown());
		Assert.same([UncaughtErrorPhase.UPDATE, UncaughtErrorPhase.HOST], phases);
	}

	/** One that a phase reported, and nobody handled, leaves the loop too. It isn't reported a second time. */
	public function testOneThatWasReported():Void
	{
		runtime.fatalError = new haxe.Exception("host");
		runtime.faulted = true;
		Assert.equals("host", thrown());
		Assert.same([], phases);
	}

	function thrown():Dynamic
	{
		try app.exec() catch (error:Dynamic) return error;
		return null;
	}
}
