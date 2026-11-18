package;

import cpp.vm.Gc;
import gx.display.Sprite;
import gx.motion.Juggler;
import gx.motion.tween.Transitions;
import gx.motion.tween.Tween;

/**
 * What a tween costs per frame on hxcpp, by the way it writes the value.
 *
 * Build and run with `haxe tools/tween-bench.hxml`. Every case moves `x` and `alpha` on COUNT objects for FRAMES
 * frames with the same ease; time is per frame, and bytes are what the frames allocated with the collector off.
 *
 * On 2026-11-12 (Windows, MSVC, release): `Tween` on Sprites went from 88 us and 20.5 KB a frame to 35 us and none,
 * once named eases ran as `Ease` (a function value boxes per call), bindings kept their typed target and the
 * juggler stopped type-checking each object per frame. The closure tweener a game's screens used costs 120 us and
 * 28 KB; the hand-typed floor is 10 us.
 */
class TweenBench
{
	static inline final COUNT:Int = 2000;
	static inline final FRAMES:Int = 600;
	static inline final STEP:Float = 1 / 60;
	static inline final DURATION:Float = FRAMES * STEP + 1; // never finishes inside the run

	static function main():Void
	{
		Sys.println('Tweens on hxcpp, $COUNT objects, x and alpha, $FRAMES frames:');
		for (round in 0...2)
		{
			if (round == 1) Sys.println("(second round, warm)");
			report("gx Tween, Sprite (property ids)", juggler(true));
			report("gx Tween, plain object (reflection)", juggler(false));
			report("closures (the game's Tweener)", closures());
			report("typed, ease by closure", typed(false));
			report("typed, ease inlined", typed(true));
			report("typed, ease by id (switch)", typedMode(2));
			report("typed, ease by cpp.Callable", typedMode(3));
		}
	}

	static function juggler(sprites:Bool):Result
	{
		var juggler = new Juggler();
		var targets:Array<Dynamic> = [];
		for (i in 0...COUNT)
		{
			var target:Dynamic = sprites ? new Sprite() : new Plain();
			targets.push(target);
			juggler.add(new Tween(target, DURATION, Transitions.EASE_OUT).x(100.0 + i).alpha(0.0));
		}
		return measure(() -> juggler.advanceTime(STEP));
	}

	static function closures():Result
	{
		var tweener = new ClosureTweener();
		for (i in 0...COUNT)
		{
			var sprite = new Sprite();
			var endX = 100.0 + i;
			tweener.num(sprite.x, endX, DURATION, easeOut, v -> sprite.x = v);
			tweener.num(sprite.alpha, 0, DURATION, easeOut, v -> sprite.alpha = v);
		}
		return measure(() -> tweener.update(STEP));
	}

	static function typed(inlined:Bool):Result
	{
		var tweens:Array<XAlphaTween> = [];
		for (i in 0...COUNT)
		{
			var tween = new XAlphaTween(new Sprite(), 100.0 + i, 0.0, DURATION);
			tween.ease = inlined ? null : easeOut;
			tweens.push(tween);
		}
		return measure(() -> for (tween in tweens) tween.advance(STEP));
	}

	static function typedMode(mode:Int):Result
	{
		var tweens:Array<XAlphaTween> = [];
		for (i in 0...COUNT)
		{
			var tween = new XAlphaTween(new Sprite(), 100.0 + i, 0.0, DURATION);
			tween.mode = mode;
			tween.easeId = 5;
			tween.callable = cpp.Callable.fromStaticFunction(easeOut);
			tweens.push(tween);
		}
		return measure(() -> for (tween in tweens) tween.advance(STEP));
	}

	static function easeOut(t:Float):Float
	{
		var u = t - 1.0;
		return u * u * u + 1.0;
	}

	static function measure(frame:Void->Void):Result
	{
		frame(); // first frame reads start values
		Gc.run(true);
		Gc.enable(false);
		var before = Gc.memInfo64(Gc.MEM_INFO_CURRENT);
		var start = haxe.Timer.stamp();
		for (_ in 1...FRAMES) frame();
		var seconds = haxe.Timer.stamp() - start;
		var bytes = Gc.memInfo64(Gc.MEM_INFO_CURRENT) - before;
		Gc.enable(true);
		Gc.run(true);
		return {microsPerFrame: seconds / (FRAMES - 1) * 1e6, bytesPerFrame: bytes / (FRAMES - 1)};
	}

	static function report(name:String, result:Result):Void
	{
		Sys.println("  " + StringTools.rpad(name, " ", 40) + StringTools.lpad(Std.string(Math.round(result.microsPerFrame)), " ", 7)
			+ " us/frame " + StringTools.lpad(Std.string(Math.round(result.bytesPerFrame)), " ", 9) + " bytes/frame");
	}
}

private typedef Result = {microsPerFrame:Float, bytesPerFrame:Float};

private class Plain
{
	public var x:Float = 0;
	public var alpha:Float = 1;

	public function new() {}
}

/** A tweener of closures: a job per value, ease and apply as closures. */
private class ClosureTweener
{
	final jobs:Array<Job> = [];

	public function new() {}

	public function num(from:Float, to:Float, duration:Float, ease:Float->Float, apply:Float->Void):Void
	{
		var job = new Job();
		job.duration = duration;
		job.ease = ease;
		job.update = t -> apply(from + (to - from) * t);
		jobs.push(job);
	}

	public function update(delta:Float):Void
	{
		for (job in jobs)
		{
			job.time += delta;
			job.update(job.ease(job.time >= job.duration ? 1 : job.time / job.duration));
		}
	}
}

private class Job
{
	public var duration:Float = 0;
	public var time:Float = 0;
	public var ease:Float->Float;
	public var update:Float->Void;

	public function new() {}
}

/** What a typed tween generated for `{x, alpha}` on a Sprite would be. */
private class XAlphaTween
{
	public var ease:Float->Float;
	public var mode:Int = 0;
	public var easeId:Int = 0;
	public var callable:cpp.Callable<Float->Float>;

	final target:Sprite;
	final duration:Float;
	var time:Float = 0;
	var started:Bool = false;
	var x0:Float = 0;
	var x1:Float;
	var alpha0:Float = 0;
	var alpha1:Float;

	public function new(target:Sprite, x1:Float, alpha1:Float, duration:Float)
	{
		this.target = target;
		this.x1 = x1;
		this.alpha1 = alpha1;
		this.duration = duration;
	}

	public function advance(delta:Float):Void
	{
		if (!started)
		{
			started = true;
			x0 = target.x;
			alpha0 = target.alpha;
		}
		time += delta;
		var t = time >= duration ? 1.0 : time / duration;
		var p = if (mode == 2) EaseTable.apply(easeId, t) else if (mode == 3) callable(t) else if (ease != null) ease(t) else
		{
			var u = t - 1.0;
			u * u * u + 1.0;
		}
		target.x = x0 + (x1 - x0) * p;
		target.alpha = alpha0 + (alpha1 - alpha0) * p;
	}
}

/** Eases by number: one switch, no function value. */
private class EaseTable
{
	public static function apply(id:Int, t:Float):Float
	{
		return switch (id)
		{
			case 0: t;
			case 1: t * t * t;
			case 2: t * t;
			case 3: -t * (t - 2);
			case 4: Math.sin(Math.PI / 2 * t);
			case 5:
				var u = t - 1.0;
				u * u * u + 1.0;
			case 6: 1 - Math.cos(Math.PI / 2 * t);
			case 7: t <= .5 ? t * t * 2 : 1 - (t - 1) * (t - 1) * 2;
			case 8: t * t * (2.70158 * t - 1.70158);
			case 9: t == 1 ? 1 : -Math.pow(2, -10 * t) + 1;
			default: t;
		}
	}
}
