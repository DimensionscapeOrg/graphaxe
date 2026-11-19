package gx.motion.tween;

import gx.motion._internal.MotionTask;
import gx.motion.tween._internal.TweenPropertyBinding;
import gx.utils.Stack;

/**
 * Moves a {@link Tweenable}'s properties from where they are to where they're told, over `duration` seconds, eased.
 *
 * `juggler.tween(card, 0.5, Ease.QUAD_OUT).to(ALPHA, 1).to(X, 200).onComplete(done)`. Properties are ids, written
 * through one virtual call a frame; a built-in `Ease` is one switch; callbacks take nothing, so a frame calls nothing
 * that boxes or reflects. A tween with no target moves no property and gives its `progress` to `onUpdate`.
 *
 * A built-in curve ends on exactly `0` and `1`, so a tween lands on its end value whatever the curve (Flixel's expo
 * stops 0.1% short by its formula).
 */
class Tween extends MotionTask
{
	private static var pool:Stack<Tween> = new Stack();

	/** Zero-based cycle index once playback has started; `-1` before. */
	public var currentCycle(default, null):Int = -1;
	/** Time into the current cycle; negative while a delay runs. */
	public var currentTime(default, null):Float = 0.0;
	/** Seconds per cycle. */
	public var duration(default, null):Float;
	/** `true` once the tween has stopped or completed. */
	public var finished(default, null):Bool = false;
	/** The tween started when this one completes. */
	public var nextTween(default, null):Tween;
	/** Eased progress of the current cycle, `0..1` (beyond, for curves that overshoot). */
	public var progress(default, null):Float = 0.0;
	/** When `true`, every second cycle plays backwards. */
	public var reversed(default, null):Bool = false;
	/** What the tween animates, or `null`. */
	public var target(default, null):Tweenable;
	/** The curve; `CUSTOM` when a function was given to {@link curve}. */
	public var ease(default, null):Ease = Ease.LINEAR;

	/** Delay before the first cycle, in seconds. */
	public var delayTime(get, never):Float;
	/** `true` once the tween has reached its end. */
	public var isComplete(get, never):Bool;
	/** `true` while paused. */
	public var paused(get, never):Bool;
	/** Cycles left; `0` repeats for ever. */
	public var repeatCount(get, never):Int;

	private var bindings:Array<TweenPropertyBinding> = [];
	private var bindingCount:Int = 0;
	private var customCurve:Float->Float;

	private var startCallback:Void->Void;
	private var updateCallback:Void->Void;
	private var repeatCallback:Void->Void;
	private var completeCallback:Void->Void;

	private var overwriteValue:Bool = false;
	private var pausedValue:Bool = false;
	private var roundToInt:Bool = false;
	private var startDelay:Float = 0.0;
	private var repeatCountValue:Int = 1;
	private var repeatDelayTime:Float = 0.0;
	private var repeatReverseDelayTime:Float = 0.0;
	private var pooled:Bool = false;

	/**
	 * @param target What it animates, or `null`.
	 * @param duration Seconds.
	 * @param ease The curve.
	 */
	public function new(target:Tweenable, duration:Float, ease:Ease = Ease.LINEAR)
	{
		super();
		reset(target, duration, ease);
	}

	/** Reconfigures the tween for reuse. */
	public function reset(target:Tweenable, duration:Float, ease:Ease = Ease.LINEAR):Tween
	{
		this.target = target;
		this.duration = duration <= 0.0 ? 0.0001 : duration;
		this.ease = ease;
		customCurve = null;
		currentCycle = -1;
		currentTime = 0.0;
		finished = false;
		progress = 0.0;
		nextTween = null;
		reversed = false;
		overwriteValue = false;
		pausedValue = false;
		roundToInt = false;
		startDelay = 0.0;
		repeatCountValue = 1;
		repeatDelayTime = 0.0;
		repeatReverseDelayTime = 0.0;
		tag = 0;
		startCallback = updateCallback = repeatCallback = completeCallback = null;
		bindingCount = 0;
		return this;
	}

	/** Moves `property` to `value`: a colour per channel for `COLOR`, a number otherwise. */
	public function to(property:TweenProperty, value:Float):Tween
	{
		return bind(property, value, property == TweenProperty.COLOR ? TweenPropertyBinding.COLOR : TweenPropertyBinding.VALUE);
	}

	/** Moves `property` from `value` to where it is now, setting it to `value` straight away. */
	public function from(property:TweenProperty, value:Float):Tween
	{
		var end = target.getTweenValue(property);
		target.setTweenValue(property, value);
		return fromTo(property, value, end);
	}

	/** Moves `property` from `start` to `end`, whatever it is now. */
	public function fromTo(property:TweenProperty, start:Float, end:Float):Tween
	{
		var kind = property == TweenProperty.COLOR ? TweenPropertyBinding.COLOR : TweenPropertyBinding.VALUE;
		bindingFor(property).resetFrom(property, start, end, kind);
		return this;
	}

	/** Moves a colour property (`0xAARRGGBB`) to `value`, per channel. */
	public function toColor(property:TweenProperty, value:Int):Tween
	{
		return bind(property, value, TweenPropertyBinding.COLOR);
	}

	/** Turns an angle property to `value` radians the short way round. */
	public function toAngle(property:TweenProperty, value:Float):Tween
	{
		return bind(property, value, TweenPropertyBinding.ANGLE);
	}

	/** Turns an angle property to `value` degrees the short way round. */
	public function toAngleDegrees(property:TweenProperty, value:Float):Tween
	{
		return bind(property, value, TweenPropertyBinding.ANGLE_DEGREES);
	}

	public inline function x(value:Float):Tween return to(TweenProperty.X, value);
	public inline function y(value:Float):Tween return to(TweenProperty.Y, value);
	public inline function alpha(value:Float):Tween return to(TweenProperty.ALPHA, value);
	public inline function scale(value:Float):Tween return to(TweenProperty.SCALE, value);
	public inline function rotation(value:Float):Tween return to(TweenProperty.ROTATION, value);
	public inline function color(value:Int):Tween return toColor(TweenProperty.COLOR, value);

	public inline function moveTo(x:Float, y:Float):Tween
	{
		return to(TweenProperty.X, x).to(TweenProperty.Y, y);
	}

	public inline function scaleTo(x:Float, y:Float):Tween
	{
		return to(TweenProperty.SCALE_X, x).to(TweenProperty.SCALE_Y, y);
	}

	/** `from` to `to` at the current `progress`: for an `onUpdate` that places something itself. */
	public inline function value(from:Float, to:Float):Float
	{
		return from + (to - from) * progress;
	}

	/** Sets the curve. */
	public function withEase(value:Ease):Tween
	{
		ease = value;
		customCurve = null;
		return this;
	}

	/** Eases by a function. It is called each frame, which boxes on hxcpp: prefer an `Ease`. */
	public function curve(value:Float->Float):Tween
	{
		if (value == null) return withEase(Ease.LINEAR);
		ease = Ease.CUSTOM;
		customCurve = value;
		return this;
	}

	/** Waits `seconds` before the first cycle. */
	public function delay(seconds:Float):Tween
	{
		var sanitized = Math.max(0.0, seconds);
		currentTime += startDelay - sanitized;
		startDelay = sanitized;
		return this;
	}

	/** Plays `cycles` cycles; `0` for ever. */
	public function repeat(cycles:Int):Tween
	{
		repeatCountValue = cycles < 0 ? 0 : cycles;
		return this;
	}

	/** Waits `seconds` between cycles. */
	public function repeatDelay(seconds:Float):Tween
	{
		repeatDelayTime = Math.max(0.0, seconds);
		return this;
	}

	/** Waits `seconds` before each backwards cycle, instead of `repeatDelay`. */
	public function repeatReverseDelay(seconds:Float):Tween
	{
		repeatReverseDelayTime = Math.max(0.0, seconds);
		return this;
	}

	/** Plays every second cycle backwards. */
	public function reflect(value:Bool = true):Tween
	{
		reversed = value;
		return this;
	}

	/** Rounds every value written to a whole number. */
	public function snapping(value:Bool = true):Tween
	{
		roundToInt = value;
		return this;
	}

	/** Stops the target's other tweens when this one is added to a juggler. */
	public function overwrite(value:Bool = true):Tween
	{
		overwriteValue = value;
		return this;
	}

	/** Gives this tween a tag, for {@link gx.motion.Juggler.removeTagged}. */
	public function tagged(value:Int):Tween
	{
		tag = value;
		return this;
	}

	/** Starts `tween` when this one completes. */
	public function chain(tween:Tween):Tween
	{
		nextTween = tween;
		return this;
	}

	/** Makes a pooled tween that starts when this one completes, and returns it. */
	public function followedBy(target:Tweenable, duration:Float, ease:Ease = Ease.LINEAR):Tween
	{
		var tween = fromPool(target, duration, ease);
		nextTween = tween;
		return tween;
	}

	public function onStart(callback:Void->Void):Tween
	{
		startCallback = callback;
		return this;
	}

	/** Called after each frame's values are written; read `progress` or `value()` in it. */
	public function onUpdate(callback:Void->Void):Tween
	{
		updateCallback = callback;
		return this;
	}

	/** Called as each cycle but the last ends. */
	public function onRepeat(callback:Void->Void):Tween
	{
		repeatCallback = callback;
		return this;
	}

	public function onComplete(callback:Void->Void):Tween
	{
		completeCallback = callback;
		return this;
	}

	public function pause():Tween
	{
		pausedValue = true;
		return this;
	}

	public function resume():Tween
	{
		pausedValue = false;
		return this;
	}

	/**
	 * Stops the tween. A pooled tween goes back to its pool: don't touch it after this.
	 *
	 * @param complete `true` to write the end values and call `onComplete` first, and start what is chained after.
	 */
	public function stop(complete:Bool = false):Void
	{
		if (finished) return;
		// Finished before the last callbacks, so one that stops the tween again does nothing
		finished = true;

		if (complete)
		{
			if (currentCycle < 0)
			{
				currentCycle = 0;
				call(startCallback);
			}
			pausedValue = false;
			currentTime = duration;
			applyBindings(1.0);
			call(updateCallback);
			finish();
		}

		if (juggler != null) juggler.__end(this, complete);
	}

	/** The end value of `property`. */
	public function getEndValue(property:TweenProperty):Float
	{
		var binding = findBinding(property);
		return binding != null ? binding.endValue : Math.NaN;
	}

	/** `true` when this tween moves `property`. */
	public function animatesProperty(property:TweenProperty):Bool
	{
		return findBinding(property) != null;
	}

	/** Advances the tween by a time delta, outside a juggler. */
	public override function advanceTime(time:Float):Void
	{
		if (finished || pausedValue || time == 0.0) return;

		// Whole cycles are drained in a loop, so one long frame on a repeating tween calls back once per cycle crossed
		var remainingTime = time;
		while (true)
		{
			var previousTime = currentTime;
			var carryOverTime = 0.0;

			currentTime += remainingTime;
			if (currentTime > duration)
			{
				carryOverTime = currentTime - duration;
				currentTime = duration;
			}

			if (previousTime <= 0.0 && currentTime > 0.0 && currentCycle < 0)
			{
				currentCycle = 0;
				call(startCallback);
			}

			if (currentTime > 0.0)
			{
				var ratio = currentTime / duration;
				applyBindings(ratio > 1.0 ? 1.0 : ratio);
				call(updateCallback);
			}

			if (previousTime < duration && currentTime >= duration)
			{
				if (repeatCountValue == 0 || repeatCountValue > 1)
				{
					call(repeatCallback);
					if (repeatCountValue > 1) repeatCountValue--;
					currentCycle++;
					currentTime = -nextCycleDelay();
				}
				else
				{
					finish();
					if (currentTime == 0.0) carryOverTime = 0.0;
				}
			}

			// A callback may have stopped, paused or removed the tween
			if (carryOverTime == 0.0 || finished || pausedValue || cancelled) break;
			remainingTime = carryOverTime;
		}
	}

	private function get_delayTime():Float
	{
		return startDelay;
	}

	private function get_isComplete():Bool
	{
		return finished || (repeatCountValue == 1 && currentTime >= duration);
	}

	private function get_paused():Bool
	{
		return pausedValue;
	}

	private function get_repeatCount():Int
	{
		return repeatCountValue;
	}

	private function bind(property:TweenProperty, value:Float, kind:Int):Tween
	{
		bindingFor(property).reset(property, value, kind);
		return this;
	}

	/** The binding for `property`: its own if it has one, else a fresh one. */
	private function bindingFor(property:TweenProperty):TweenPropertyBinding
	{
		var existing = findBinding(property);
		if (existing != null) return existing;
		if (bindingCount == bindings.length) bindings.push(new TweenPropertyBinding());
		return bindings[bindingCount++];
	}

	private function findBinding(property:TweenProperty):TweenPropertyBinding
	{
		for (index in 0...bindingCount)
		{
			var binding = bindings[index];
			if (binding.property == property) return binding;
		}
		return null;
	}

	private function finish():Void
	{
		var callback = completeCallback;
		completeCallback = null;
		finished = true;
		call(callback);
	}

	private function applyBindings(ratio:Float):Void
	{
		if (reversed && (currentCycle & 1) == 1) ratio = 1.0 - ratio;
		if (ease == Ease.CUSTOM)
		{
			progress = customCurve(ratio);
			if (Math.isNaN(progress)) progress = 0.0;
		}
		else
		{
			progress = ratio >= 1.0 ? 1.0 : ratio <= 0.0 ? 0.0 : Ease.apply(ease, ratio);
		}

		if (target == null) return;
		for (index in 0...bindingCount) bindings[index].apply(target, progress, roundToInt);
	}

	private inline function nextCycleDelay():Float
	{
		var nextIsReversed = reversed && (currentCycle & 1) == 1;
		return nextIsReversed && repeatReverseDelayTime > 0.0 ? repeatReverseDelayTime : repeatDelayTime;
	}

	private static inline function call(callback:Void->Void):Void
	{
		if (callback != null) callback();
	}

	@:allow(gx.motion.Juggler)
	private override function __advanceManaged(time:Float):Bool
	{
		advanceTime(time);
		return !finished;
	}

	@:allow(gx.motion.Juggler)
	private override function __target():Tweenable
	{
		return target;
	}

	@:allow(gx.motion.Juggler)
	private override function __next():MotionTask
	{
		return nextTween;
	}

	@:allow(gx.motion.Juggler)
	private override function __overwrites():Bool
	{
		return overwriteValue;
	}

	@:allow(gx.motion.Juggler)
	private override function __recycleManaged():Void
	{
		if (!pooled) return;
		reset(null, 0.0, Ease.LINEAR);
		pool.push(this);
	}

	@:allow(gx.motion)
	private static function fromPool(target:Tweenable, duration:Float, ease:Ease):Tween
	{
		var tween = pool.pop();
		if (tween != null) tween.reset(target, duration, ease);
		else tween = new Tween(target, duration, ease);
		tween.pooled = true;
		return tween;
	}
}
