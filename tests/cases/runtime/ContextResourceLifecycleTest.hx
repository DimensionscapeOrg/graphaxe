package cases.runtime;

import gx.GraphaxeConfig;
import gx._internal.lime.rendering.GLRenderContext;
import gx.display.Sprite;
import gx.events.Event;
import gx.runtime.GraphaxeRuntime;
import utest.Assert;
import utest.Test;

/** Lifecycle ordering without a GPU; no context activation or driver calls. */
@:access(gx.runtime.GraphaxeRuntime)
class ContextResourceLifecycleTest extends Test {
	public function testLossNotifiesExternalOwnersOnceBeforeBackendAbandonment():Void {
		var previous=GraphaxeRuntime.current,context=new LifecycleContext();
		var runtime=new GraphaxeRuntime(new GraphaxeConfig(32,32),function()return new Sprite(),context);
		runtime.addEventListener(Event.CONTEXT_LOST,function(event) {
			Assert.equals(runtime,event.target);Assert.isTrue(runtime.contextLost);
			Assert.isFalse(event.cancelable);Assert.isFalse(runtime.isRenderScopeActive());
			context.calls.push("external-loss");
		});
		runtime.addEventListener(Event.CONTEXT_INVALIDATING,function(_)context.calls.push("live-invalidation"));
		runtime.suspendContext();runtime.suspendContext();
		Assert.same(["external-loss","backend-loss"],context.calls);
		runtime.dispose();
		Assert.same(["external-loss","backend-loss"],context.calls,"Disposal while lost cannot request live deletion");
		GraphaxeRuntime.__setCurrentRuntime(previous);
	}
	public function testLiveInvalidationAndDisposalNotifyBeforeBackendReset():Void {
		var previous=GraphaxeRuntime.current,context=new LifecycleContext();
		var runtime=new GraphaxeRuntime(new GraphaxeConfig(32,32),function()return new Sprite(),context);
		runtime.addEventListener(Event.CONTEXT_INVALIDATING,function(event) {
			Assert.equals(runtime,event.target);Assert.isFalse(runtime.contextLost);
			context.calls.push("external-release");
		});
		runtime.invalidateContext();
		Assert.same(["external-release","backend-reset"],context.calls);
		runtime.dispose();runtime.dispose();
		Assert.same(["external-release","backend-reset","external-release"],context.calls);
		GraphaxeRuntime.__setCurrentRuntime(previous);
	}
	public function testFailedLossCleanupCannotResumeIntoReplacementStorage():Void {
		var previous=GraphaxeRuntime.current,context=new LifecycleContext();
		var runtime=new GraphaxeRuntime(new GraphaxeConfig(32,32),function()return new Sprite(),context);
		runtime.addEventListener(Event.CONTEXT_LOST,function(_)throw "Injected owner failure");
		var failed=false;try runtime.suspendContext()catch(_:Dynamic)failed=true;
		Assert.isTrue(failed);Assert.isTrue(runtime.contextLost);Assert.same([],context.calls);
		failed=false;try runtime.restoreContext()catch(_:gx.errors.StateError)failed=true;
		Assert.isTrue(failed);Assert.isTrue(runtime.contextLost);Assert.same([],context.calls);
		runtime.dispose();GraphaxeRuntime.__setCurrentRuntime(previous);
	}
}

private class LifecycleContext extends GLRenderContext {
	public var calls:Array<String>=[];
	public function new()super();
	public override function abandonContext():Bool {calls.push("backend-loss");return true;}
	public override function invalidate():Void calls.push("backend-reset");
	public override function flushCommands():Void {}
}
