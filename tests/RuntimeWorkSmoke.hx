package;

import gx.runtime.GraphaxeRuntime;
import gx.runtime.IRuntimeWorkObserver;
import gx.rendering.Painter;
import gx.rendering.RenderContext;
import gx.rendering.RenderStats;
import gx.display.Stage;
import gx.math.Matrix;
import gx.runtime.Viewport;
import gx.utils.TimeTools;

/** Neko behavioral timing gate with a duck-typed context; HTML5 compilation checks the API. */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx.rendering.Painter)
class RuntimeWorkSmoke {
	static var checks=0;
	static function check(ok:Bool,label:String):Void {checks++;if(!ok)throw label;}
	public static function wait():Void {#if sys Sys.sleep(.006); #end}
	static function main():Void {
		var runtime=Type.createEmptyInstance(GraphaxeRuntime),painter=new WorkPainter(),observer=new WorkObserver();
		runtime.config=new gx.GraphaxeConfig();runtime.config.mainLoop.targetFrameRate=120;
		runtime.stage=new Stage(8,8);runtime.painter=painter;runtime.renderFrameIndex=0;
		runtime.viewportState=new Viewport();runtime.lastUpdateMetrics=new gx.runtime.UpdatePhaseMetrics();
		runtime.pointerProcessor=new gx.events.PointerProcessor(runtime.stage);
		runtime.scheduler=new gx.motion.scheduler.Scheduler(new gx.motion.Juggler());
		var ends=0;runtime.context=cast {endFrame:function(){ends++;wait();}};
		runtime.workObserver=observer;
		check(painter.frameEndTimingEnabled,"Observer enables coarse end-frame exclusion");
		runtime.advanceTime(200);runtime.advanceTime(.001);runtime.render();
		check(observer.starts==1 && observer.ends==1 && observer.success,"One main render sample, including retained rendering");
		check(observer.update<200 && observer.update>=0 && observer.fps==120,"Simulation delta is not measured CPU work");
		#if sys
		check(painter.frameEndSeconds>.004 && observer.render>=0 && observer.render<painter.lastElapsed*1000-4,"Context presentation wait is excluded from CPU work");
		#end
		check(ends==1,"End-frame dispatch remains intact");
		// A simulated offscreen pass uses the same painter but cannot call runtime work hooks.
		painter.finishContextFrame(runtime.context);
		check(observer.ends==1,"Offscreen work cannot manufacture a main-frame sample");
		runtime.workObserver=null;var endSeconds=painter.frameEndSeconds;
		runtime.render();check(observer.ends==1 && !painter.frameEndTimingEnabled && painter.frameEndSeconds==endSeconds,"Standalone null hook stops sampling clocks");
		// Installing the observer in an update callback cannot subtract an uninitialized start.
		runtime.stage.addEventListener(gx.events.Event.ENTER_FRAME,function(_){runtime.workObserver=observer;});
		runtime.advanceTime(1);runtime.render();
		check(observer.update<200,"Mid-update observer installation cannot produce epoch-sized work");
		runtime.config.mainLoop.profile=gx.runtime.MainLoopProfile.UNCAPPED;runtime.render();
		check(observer.fps==0,"Uncapped profile does not advertise a fictional deadline from its stored target");
		runtime.workObserver=null;runtime.stage.dispose();
		trace('RuntimeWorkSmoke: $checks checks passed');
	}
}
private class WorkObserver implements IRuntimeWorkObserver {
	public var starts=0;public var ends=0;public var update:Float=0;public var render:Float=0;public var fps:Float=0;public var success=false;
	public function new() {}
	public function renderStarting(updateMilliseconds:Float,targetFrameRate:Float):Void {starts++;update=updateMilliseconds;fps=targetFrameRate;}
	public function renderCompleted(cpuMilliseconds:Float,successful:Bool):Void {ends++;render=cpuMilliseconds;success=successful;}
}
@:access(gx.rendering.Painter)
private class WorkPainter extends Painter {
	public var lastElapsed:Float=0;
	public function new(){super();}
	override public function render(stage:Stage,context:RenderContext,viewport:Viewport,hostTransform:Matrix,clearColor:Int,clearAlpha:Float,clear:Bool,allowRetainedReuse:Bool=true):RenderStats {
		var start=TimeTools.nowSeconds();finishContextFrame(context);lastElapsed=TimeTools.nowSeconds()-start;return new RenderStats();
	}
}
