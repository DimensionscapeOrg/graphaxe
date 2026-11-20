package;

import cpp.vm.Gc;
import gx.display.Sprite;
import gx.motion.Juggler;
import gx.motion.tween.Ease;
import gx.motion.tween.TweenProperty;
import gx.motion.tween.Tweenable;

/**
 * What a tween costs per frame on hxcpp, by the way it writes the value.
 *
 * Build and run with `haxe tools/tween-bench.hxml`. Every case moves `x` and `alpha` on COUNT objects for FRAMES
 * frames with the same ease; time is per frame, and bytes are what the frames allocated with the collector off.
 *
 * On 2026-11-12 (Windows, MSVC, release): `Tween` on Sprites went from 88 us and 20.5 KB a frame to 35 us and none,
 * once named eases ran as `Ease` (a function value boxes per call), bindings kept their typed target and the
 * juggler stopped type-checking each object per frame. Then the typed API (properties by id through `Tweenable`,
 * no Dynamic target, callbacks without arguments, handles instead of hashed ids): 32 us on Sprites, 22 us on a
 * type's own `Tweenable` (reflection before), 2000 waiting calls 3 us, and 40 tweens started a frame 0 bytes once
 * the pools stopped popping (hxcpp shrinks an array a pop leaves under a quarter full). The closure tweener a game's
 * screens used costs 120 us and 18 to 45 KB; the hand-typed floor is 10 us.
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
			report("gx Tween, Sprite", juggler(true));
			report("gx Tween, a type's own Tweenable", juggler(false));
			report("gx timeline, 2000 Sprites' x and alpha", timeline());
			report("gx, 2000 delayed calls waiting", waiting(false));
			report("gx, 2000 tweens in their delay", waiting(true));
			report("gx, 40 short tweens started a frame", churn());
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
		for (i in 0...COUNT)
		{
			var target:Tweenable = sprites ? new Sprite() : new Plain();
			juggler.tween(target, DURATION, Ease.EASE_OUT).animate(TweenProperty.X, 100.0 + i).fadeTo(0.0);
		}
		return measure(() -> juggler.advanceTime(STEP));
	}

	/** The same motion authored as a timeline: two tracks a Sprite, bound once by name. */
	static function timeline():Result
	{
		var data = new gx.motion.timeline.MotionTimeline();
		var sprites = new Map<String, Sprite>();
		for (i in 0...COUNT)
		{
			sprites.set("s" + i, new Sprite());
			data.tracks.push(new gx.motion.timeline.MotionTrack("s" + i, "x", ABSOLUTE,
				[new gx.motion.timeline.MotionKey(0, 0, "easeOut"), new gx.motion.timeline.MotionKey(DURATION, 100.0 + i)]));
			data.tracks.push(new gx.motion.timeline.MotionTrack("s" + i, "alpha", ABSOLUTE,
				[new gx.motion.timeline.MotionKey(0, 1, "easeOut"), new gx.motion.timeline.MotionKey(DURATION, 0)]));
		}
		var player = new gx.motion.timeline.TimelinePlayer(data, id -> sprites.get(id));
		var juggler = new Juggler();
		juggler.add(player);
		player.play();
		return measure(() -> juggler.advanceTime(STEP));
	}

	/** What waiting costs: the case a heap of wake times would make free. */
	static function waiting(tweens:Bool):Result
	{
		var juggler = new Juggler();
		var later = DURATION * 2;
		for (i in 0...COUNT)
		{
			if (tweens) juggler.tween(new Sprite(), 1.0, Ease.EASE_OUT).animate(TweenProperty.X, 100.0).delay(later);
			else juggler.delayCall(noop, later);
		}
		return measure(() -> juggler.advanceTime(STEP));
	}

	/** Starting and finishing tweens all the time: what the pool saves. */
	static function churn():Result
	{
		var juggler = new Juggler();
		var sprites = [for (_ in 0...40) new Sprite()];
		var frame = function()
		{
			for (sprite in sprites) juggler.tween(sprite, STEP * 6, Ease.QUAD_OUT).animate(TweenProperty.X, sprite.x + 1.0).fadeTo(0.5);
			juggler.advanceTime(STEP);
		};
		for (_ in 0...30) frame(); // the pool fills to the 240 running at once
		return measure(frame);
	}

	static function noop():Void {}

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

private class Plain implements Tweenable
{
	public var x:Float = 0;
	public var alpha:Float = 1;

	public function new() {}

	public function getTweenValue(property:TweenProperty):Float
	{
		return switch (property)
		{
			case X: x;
			case ALPHA: alpha;
			default: 0.0;
		}
	}

	public function setTweenValue(property:TweenProperty, value:Float):Void
	{
		switch (property)
		{
			case X: x = value;
			case ALPHA: alpha = value;
			default:
		}
	}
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
