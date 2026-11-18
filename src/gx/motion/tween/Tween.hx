package gx.motion.tween;

import haxe.Rest;
import gx.errors.ArgumentError;
import gx.events.Event;
import gx.motion._internal.MotionTask;
import gx.motion.tween._internal.TweenPropertyBinding;

/**
 * Fluent property tween task managed by a {@link gx.motion.Juggler}.
 *
 * @event Event.REMOVE_FROM_JUGGLER Dispatched when the tween finishes or is cancelled and requests removal from its managing juggler.
 */
class Tween extends MotionTask
{
	private static var pool:Array<Tween> = [];

	private var bindings:Array<TweenPropertyBinding> = [];
	private var bindingCount:Int = 0;
	/** The built-in curve `transition` stands for, evaluated without calling it; `CUSTOM` calls `transition`. */
	private var easeValue:Ease = Ease.LINEAR;

	private var completeArgs:Array<Dynamic>;
	private var completeCallback:Dynamic;
	private var overwriteTargetTweensValue:Bool = false;
	private var pausedValue:Bool = false;
	private var repeatArgs:Array<Dynamic>;
	private var repeatCallback:Dynamic;
	private var repeatFinishArgs:Array<Dynamic>;
	private var repeatFinishCallback:Dynamic;
	private var repeatStartArgs:Array<Dynamic>;
	private var repeatStartCallback:Dynamic;
	private var roundToIntValue:Bool = false;
	private var startArgs:Array<Dynamic>;
	private var startCallback:Dynamic;
	private var startDelayValue:Float = 0.0;
	private var updateArgs:Array<Dynamic>;
	private var updateCallback:Dynamic;
	private var repeatCountValue:Int = 1;
	private var repeatDelayTimeValue:Float = 0.0;
	private var repeatReverseDelayTimeValue:Float = 0.0;

	/** Zero-based cycle index once playback has started. */
	public var currentCycle(default, null):Int = -1;
	/** Current time within the active tween, including delays. */
	public var currentTime(default, null):Float = 0.0;
	/** Duration of a single tween cycle in seconds. */
	public var duration(default, null):Float;
	/** Returns `true` once the tween has been stopped or completed. */
	public var finished(default, null):Bool = false;
	/** Tween automatically queued after this tween completes. */
	public var nextTween(default, null):Tween;
	/** Resolved eased progress in the range `0..1`. */
	public var progress(default, null):Float = 0.0;
	/** When `true`, alternating cycles play in reverse. */
	public var reversed(default, null):Bool = false;
	/** Object whose properties are being animated. */
	public var target(default, null):Dynamic;
	/** Easing function used to transform linear progress. A built-in curve is evaluated as its {@link Ease}. */
	public var transition(default, null):Float->Float;

	/** Delay before the tween starts, in seconds. */
	public var delayTime(get, never):Float;
	/** Returns `true` when the tween has reached its terminal state. */
	public var isComplete(get, never):Bool;
	/** When `true`, this tween overwrites sibling tweens for the same target when added to a juggler. */
	public var overwriteTargetTweens(get, never):Bool;
	/** When `true`, advancement is temporarily suspended. */
	public var paused(get, never):Bool;
	/** Remaining repeat count. `0` repeats forever. */
	public var repeatCount(get, never):Int;
	/** Delay between repeated cycles, in seconds. */
	public var repeatDelayTime(get, never):Float;
	/** Delay before reversed repeat cycles, in seconds. */
	public var repeatReverseDelayTime(get, never):Float;
	/** When `true`, interpolated numeric values are rounded to integers before assignment. */
	public var roundToInt(get, never):Bool;

	/**
	 * Creates a new tween.
	 *
	 * @param target The tween target.
	 * @param duration Duration in seconds.
	 * @param transition Transition name, {@link Ease} or easing function.
	 */
	public function new(target:Dynamic, duration:Float, ?transition:Dynamic)
	{
		super();
		reset(target, duration, transition);
	}

	/**
	 * Reconfigures the tween for reuse.
	 *
	 * @param target The tween target.
	 * @param duration Duration in seconds.
	 * @param transition Transition name or easing function.
	 * @return This tween for chaining.
	 */
	public function reset(target:Dynamic, duration:Float, ?transition:Dynamic):Tween
	{
		this.target = target;
		this.duration = duration <= 0.0 ? 0.0001 : duration;
		setTransition(transition);
		currentCycle = -1;
		currentTime = 0.0;
		finished = false;
		progress = 0.0;
		nextTween = null;
		pausedValue = false;
		overwriteTargetTweensValue = false;
		roundToIntValue = false;
		reversed = false;
		startDelayValue = 0.0;
		repeatCountValue = 1;
		repeatDelayTimeValue = 0.0;
		repeatReverseDelayTimeValue = 0.0;
		clearCallbacks();
		bindingCount = 0;
		return this;
	}

	/**
	 * Animates a target property to the supplied end value.
	 *
	 * @param property Property name, optionally with a hint suffix like `#deg`.
	 * @param endValue Final property value.
	 * @return This tween for chaining.
	 */
	public function animate(property:String, endValue:Float):Tween
	{
		var normalizedProperty = normalizeProperty(property);
		var binding = getBinding(normalizedProperty);
		if (binding == null)
		{
			if (bindingCount < bindings.length)
			{
				bindings[bindingCount++].reset(target, property, endValue);
			}
			else
			{
				bindings.push(TweenPropertyBinding.resolve(target, property, endValue));
				bindingCount = bindings.length;
			}
		}
		else
		{
			binding.reset(target, property, endValue);
		}

		return this;
	}

	/**
	 * Animates a target property from the supplied start value to its current value.
	 *
	 * @param property Property name, optionally with a hint suffix like `#deg`.
	 * @param startValue Starting property value.
	 * @return This tween for chaining.
	 */
	public function animateFrom(property:String, startValue:Float):Tween
	{
		var normalizedProperty = normalizeProperty(property);
		var endValue = TweenPropertyBinding.readCurrentValue(target, property);
		TweenPropertyBinding.writeCurrentValue(target, property, startValue);
		var binding = getBinding(normalizedProperty);
		if (binding == null)
		{
			if (bindingCount < bindings.length)
			{
				bindings[bindingCount++].resetFrom(target, property, startValue, endValue);
			}
			else
			{
				var newBinding = TweenPropertyBinding.resolve(target, property, endValue);
				newBinding.resetFrom(target, property, startValue, endValue);
				bindings.push(newBinding);
				bindingCount = bindings.length;
			}
		}
		else
		{
			binding.resetFrom(target, property, startValue, endValue);
		}

		return this;
	}

	/**
	 * Applies a configuration object to the tween.
	 *
	 * Known keys include tween properties, callbacks, repeat behavior, easing, and
	 * common display-object properties like `x`, `y`, `alpha`, or `scaleX`.
	 *
	 * @param properties Configuration object.
	 * @return This tween for chaining.
	 */
	public function configure(properties:Dynamic):Tween
	{
		if (properties == null) return this;

		for (property in Reflect.fields(properties))
		{
			var value:Dynamic = Reflect.field(properties, property);
			switch (property)
			{
				case "delay":
					delay(value);
				case "nextTween":
					chain(cast value);
				case "onComplete":
					setCompleteCallback(cast value, completeArgs);
				case "onCompleteArgs":
					completeArgs = cast value;
				case "onRepeat":
					setRepeatCallback(cast value, repeatArgs);
				case "onRepeatArgs":
					repeatArgs = cast value;
				case "onRepeatFinish":
					setRepeatFinishCallback(cast value, repeatFinishArgs);
				case "onRepeatFinishArgs":
					repeatFinishArgs = cast value;
				case "onRepeatStart":
					setRepeatStartCallback(cast value, repeatStartArgs);
				case "onRepeatStartArgs":
					repeatStartArgs = cast value;
				case "onStart":
					setStartCallback(cast value, startArgs);
				case "onStartArgs":
					startArgs = cast value;
				case "onUpdate":
					setUpdateCallback(cast value, updateArgs);
				case "onUpdateArgs":
					updateArgs = cast value;
				case "overwrite", "overwriteTargetTweens":
					overwrite(cast value);
				case "paused":
					if ((cast value : Bool)) pause(); else resume();
				case "repeatCount":
					repeat(Std.int(value));
				case "repeatDelay":
					repeatDelay(value);
				case "repeatReverseDelay":
					repeatReverseDelay(value);
				case "reverse", "reversed":
					reflect(cast value);
				case "roundToInt", "snapping":
					snapping(cast value);
				case "transition":
					ease(value);
				case "alpha":
					alpha(value);
				case "height":
					height(value);
				case "pivotX":
					pivotX(value);
				case "pivotY":
					pivotY(value);
				case "rotation":
					rotation(value);
				case "scale":
					scale(value);
				case "scaleX":
					scaleX(value);
				case "scaleY":
					scaleY(value);
				case "skewX":
					skewX(value);
				case "skewY":
					skewY(value);
				case "width":
					width(value);
				case "x":
					x(value);
				case "y":
					y(value);
				case "focalLength":
					focalLength(value);
				case "pivotZ":
					pivotZ(value);
				case "rotationX":
					rotationX(value);
				case "rotationY":
					rotationY(value);
				case "rotationZ":
					rotationZ(value);
				case "scaleZ":
					scaleZ(value);
				case "z":
					z(value);
				default:
					animate(property, value);
			}
		}

		return this;
	}

	/**
	 * Sets up one or more properties as start values.
	 *
	 * @param properties Starting property values.
	 * @return This tween for chaining.
	 */
	public function startAt(properties:Dynamic):Tween
	{
		if (properties == null) return this;

		for (property in Reflect.fields(properties))
		{
			animateFrom(property, Reflect.field(properties, property));
		}

		return this;
	}

	public inline function property(name:String, value:Float):Tween return animate(name, value);
	public inline function alpha(value:Float):Tween return animate("alpha", value);
	public inline function color(value:Int):Tween return animate("color#rgb", value);
	public inline function focalLength(value:Float):Tween return animate("focalLength", value);
	public inline function height(value:Float):Tween return animate("height", value);
	public inline function pivotX(value:Float):Tween return animate("pivotX", value);
	public inline function pivotY(value:Float):Tween return animate("pivotY", value);
	public inline function pivotZ(value:Float):Tween return animate("pivotZ", value);
	public inline function rotation(value:Float):Tween return animate("rotation", value);
	public inline function rotationDegrees(value:Float):Tween return animate("rotation#deg", value);
	public inline function rotationX(value:Float):Tween return animate("rotationX", value);
	public inline function rotationY(value:Float):Tween return animate("rotationY", value);
	public inline function rotationZ(value:Float):Tween return animate("rotationZ", value);
	public inline function scale(value:Float):Tween return animate("scale", value);
	public inline function scaleX(value:Float):Tween return animate("scaleX", value);
	public inline function scaleY(value:Float):Tween return animate("scaleY", value);
	public inline function scaleZ(value:Float):Tween return animate("scaleZ", value);
	public inline function skewX(value:Float):Tween return animate("skewX", value);
	public inline function skewY(value:Float):Tween return animate("skewY", value);
	public inline function smartRotation(value:Float):Tween return animate("rotation#rad", value);
	public inline function smartRotationDegrees(value:Float):Tween return animate("rotation#deg", value);
	public inline function width(value:Float):Tween return animate("width", value);
	public inline function x(value:Float):Tween return animate("x", value);
	public inline function y(value:Float):Tween return animate("y", value);
	public inline function z(value:Float):Tween return animate("z", value);

	/**
	 * Chains another tween to start automatically after this tween completes.
	 *
	 * @param tween The tween to queue next.
	 * @return This tween for chaining.
	 */
	public function chain(tween:Tween):Tween
	{
		nextTween = tween;
		return this;
	}

	/**
	 * Creates and chains a new tween after this tween.
	 *
	 * @param target The next tween target.
	 * @param duration Duration in seconds.
	 * @param transition Transition name or easing function.
	 * @return The chained tween.
	 */
	public function followedBy(target:Dynamic, duration:Float, ?transition:Dynamic):Tween
	{
		var tween = Tween.fromPool(target, duration, transition);
		nextTween = tween;
		return tween;
	}

	public inline function thenTween(target:Dynamic, duration:Float, ?transition:Dynamic):Tween
	{
		return followedBy(target, duration, transition);
	}

	/**
	 * Sets the start delay for the tween.
	 *
	 * @param value Delay in seconds.
	 * @return This tween for chaining.
	 */
	public function delay(value:Float):Tween
	{
		var sanitized = Math.max(0.0, value);
		currentTime += startDelayValue - sanitized;
		startDelayValue = sanitized;
		return this;
	}

	public inline function after(value:Float):Tween
	{
		return delay(value);
	}

	/**
	 * Replaces the transition function.
	 *
	 * @param value Transition name, {@link Ease} or easing function.
	 * @return This tween for chaining.
	 */
	public function ease(value:Dynamic):Tween
	{
		setTransition(value);
		return this;
	}

	public inline function fadeTo(value:Float):Tween
	{
		return alpha(value);
	}

	/**
	 * Returns the configured end value for a property.
	 *
	 * @param property Property name.
	 * @return The configured end value.
	 * @throws ArgumentError When the property is not animated by this tween.
	 */
	public function getEndValue(property:String):Float
	{
		var binding = getBinding(normalizeProperty(property));
		if (binding == null) throw new ArgumentError("The property '" + property + "' is not animated");
		return binding.endValue;
	}

	/**
	 * Animates both `x` and `y`.
	 *
	 * @param xValue Target x value.
	 * @param yValue Target y value.
	 * @return This tween for chaining.
	 */
	public function moveTo(xValue:Float, yValue:Float):Tween
	{
		x(xValue);
		y(yValue);
		return this;
	}

	/**
	 * Sets whether this tween should overwrite sibling tweens for the same target.
	 *
	 * @param value Whether overwriting is enabled.
	 * @return This tween for chaining.
	 */
	public function overwrite(value:Bool = true):Tween
	{
		overwriteTargetTweensValue = value;
		return this;
	}

	/** Pauses advancement without removing the tween from its juggler. */
	public function pause():Tween
	{
		pausedValue = true;
		return this;
	}

	/** Resumes advancement after a {@link pause}. */
	public function resume():Tween
	{
		pausedValue = false;
		return this;
	}

	/**
	 * Enables or disables yoyo-style reversed repeat cycles.
	 *
	 * @param value Whether reversing is enabled.
	 * @return This tween for chaining.
	 */
	public function reflect(value:Bool = true):Tween
	{
		reversed = value;
		return this;
	}

	/**
	 * Sets the repeat count.
	 *
	 * @param value Number of cycles, or `0` for infinite repetition.
	 * @return This tween for chaining.
	 */
	public function repeat(value:Int):Tween
	{
		repeatCountValue = value < 0 ? 0 : value;
		return this;
	}

	/**
	 * Sets the delay inserted between repeat cycles.
	 *
	 * @param value Delay in seconds.
	 * @return This tween for chaining.
	 */
	public function repeatDelay(value:Float):Tween
	{
		repeatDelayTimeValue = Math.max(0.0, value);
		return this;
	}

	public inline function repeatAfter(value:Float):Tween
	{
		return repeatDelay(value);
	}

	/**
	 * Sets the delay inserted before reversed repeat cycles.
	 *
	 * @param value Delay in seconds.
	 * @return This tween for chaining.
	 */
	public function repeatReverseDelay(value:Float):Tween
	{
		repeatReverseDelayTimeValue = Math.max(0.0, value);
		return this;
	}

	public inline function repeatReverseAfter(value:Float):Tween
	{
		return repeatReverseDelay(value);
	}

	public function rotateTo(value:Float):Tween
	{
		return rotation(value);
	}

	public function scaleTo(xValue:Float, ?yValue:Null<Float>):Tween
	{
		scaleX(xValue);
		scaleY(yValue != null ? yValue : xValue);
		return this;
	}

	/**
	 * Enables integer snapping for interpolated values.
	 *
	 * @param value Whether snapping is enabled.
	 * @return This tween for chaining.
	 */
	public function snapping(value:Bool = true):Tween
	{
		roundToIntValue = value;
		return this;
	}

	/**
	 * Stops the tween.
	 *
	 * @param complete Set to `true` to jump to the final state before stopping.
	 * @return This tween for chaining.
	 */
	public function stop(complete:Bool = false):Tween
	{
		if (finished) return this;

		if (complete)
		{
			if (currentCycle < 0)
			{
				currentCycle = 0;
				invokeCallback(startCallback, startArgs);
			}

			pausedValue = false;
			currentTime = duration;
			applyBindings(1.0);
			invokeCallback(updateCallback, updateArgs);
			finish();
		}
		else
		{
			finished = true;
			dispatchEventWith(Event.REMOVE_FROM_JUGGLER);
		}

		return this;
	}

	/** Alias for `stop(false)`. */
	public inline function cancel():Tween
	{
		return stop(false);
	}

	/**
	 * Registers a completion callback.
	 *
	 * @param callback Callback to invoke after completion.
	 * @param args Optional callback arguments.
	 * @return This tween for chaining.
	 */
	public function onComplete(callback:Dynamic, args:Rest<Dynamic>):Tween
	{
		setCompleteCallback(callback, restToArray(args));
		return this;
	}

	/** Registers a callback invoked each time the tween repeats. */
	public function onRepeat(callback:Dynamic, args:Rest<Dynamic>):Tween
	{
		setRepeatCallback(callback, restToArray(args));
		return this;
	}

	/** Registers a callback invoked after a repeat cycle finishes. */
	public function onRepeatFinish(callback:Dynamic, args:Rest<Dynamic>):Tween
	{
		setRepeatFinishCallback(callback, restToArray(args));
		return this;
	}

	/** Registers a callback invoked when a repeat cycle starts. */
	public function onRepeatStart(callback:Dynamic, args:Rest<Dynamic>):Tween
	{
		setRepeatStartCallback(callback, restToArray(args));
		return this;
	}

	/** Registers a callback invoked when the tween starts for the first time. */
	public function onStart(callback:Dynamic, args:Rest<Dynamic>):Tween
	{
		setStartCallback(callback, restToArray(args));
		return this;
	}

	/** Registers a callback invoked after each property update. */
	public function onUpdate(callback:Dynamic, args:Rest<Dynamic>):Tween
	{
		setUpdateCallback(callback, restToArray(args));
		return this;
	}

	public inline function repeatFinished(callback:Dynamic, args:Rest<Dynamic>):Tween
	{
		return onRepeatFinish(callback, args);
	}

	public inline function repeatStarted(callback:Dynamic, args:Rest<Dynamic>):Tween
	{
		return onRepeatStart(callback, args);
	}

	public inline function repeated(callback:Dynamic, args:Rest<Dynamic>):Tween
	{
		return onRepeat(callback, args);
	}

	public inline function started(callback:Dynamic, args:Rest<Dynamic>):Tween
	{
		return onStart(callback, args);
	}

	public inline function then(callback:Dynamic, args:Rest<Dynamic>):Tween
	{
		return onComplete(callback, args);
	}

	public inline function updated(callback:Dynamic, args:Rest<Dynamic>):Tween
	{
		return onUpdate(callback, args);
	}

	public inline function yoyo(value:Bool = true):Tween
	{
		return reflect(value);
	}

	/**
	 * Returns `true` when the tween animates the supplied property.
	 *
	 * @param property Property name.
	 * @return Whether the property is animated.
	 */
	public function animatesProperty(property:String):Bool
	{
		return getBinding(normalizeProperty(property)) != null;
	}

	/**
	 * Advances the tween by a time delta.
	 *
	 * @param time Seconds to advance.
	 */
	public override function advanceTime(time:Float):Void
	{
		if (finished || pausedValue || time == 0.0) return;

		// Time still to be consumed by this advance. Whole cycles are drained
		// iteratively below so that a single large delta (e.g. a frame hitch on
		// a repeating tween) fires onStart/onRepeat/onComplete the correct number
		// of times without recursion reading a stale (overwritten) previousTime.
		var remainingTime = time;

		while (true)
		{
			// previousTime is captured at the start of every cycle slice from the
			// authoritative currentTime, so the start/repeat and complete gates are
			// always evaluated against the genuine position within this cycle.
			var previousTime = currentTime;
			var carryOverTime = 0.0;

			currentTime += remainingTime;
			if (currentTime > duration)
			{
				carryOverTime = currentTime - duration;
				currentTime = duration;
			}

			if (previousTime <= 0.0 && currentTime > 0.0)
			{
				if (currentCycle < 0)
				{
					currentCycle = 0;
					invokeCallback(startCallback, startArgs);
				}
				else
				{
					invokeCallback(repeatStartCallback, repeatStartArgs);
				}
			}

			if (currentTime > 0.0)
			{
				var ratio = currentTime / duration;
				if (ratio < 0.0) ratio = 0.0;
				else if (ratio > 1.0) ratio = 1.0;

				applyBindings(ratio);
				invokeCallback(updateCallback, updateArgs);
			}

			if (previousTime < duration && currentTime >= duration)
			{
				if (repeatCountValue == 0 || repeatCountValue > 1)
				{
					invokeCallback(repeatFinishCallback, repeatFinishArgs);
					invokeCallback(repeatCallback, repeatArgs);
					if (repeatCountValue > 1) repeatCountValue--;
					currentCycle++;
					currentTime = -resolveNextCycleDelay();
				}
				else
				{
					finish();
					if (currentTime == 0.0) carryOverTime = 0.0;
				}
			}

			// Continue draining only while a whole cycle boundary was crossed and
			// the tween is still active. Otherwise this slice consumed all the
			// supplied time (the common sub-cycle path) and we are done.
			// pausedValue is re-checked so a callback that pauses the tween
			// mid-advance stops the drain, faithfully matching the old recursion's
			// `if (finished || pausedValue || time == 0.0) return;` re-entry guard.
			if (carryOverTime == 0.0 || finished || pausedValue) break;
			remainingTime = carryOverTime;
		}
	}

	private function get_delayTime():Float
	{
		return startDelayValue;
	}

	private function get_isComplete():Bool
	{
		return finished || (repeatCountValue == 1 && currentTime >= duration);
	}

	private function get_overwriteTargetTweens():Bool
	{
		return overwriteTargetTweensValue;
	}

	private function get_paused():Bool
	{
		return pausedValue;
	}

	private function get_repeatCount():Int
	{
		return repeatCountValue;
	}

	private function get_repeatDelayTime():Float
	{
		return repeatDelayTimeValue;
	}

	private function get_repeatReverseDelayTime():Float
	{
		return repeatReverseDelayTimeValue;
	}

	private function get_roundToInt():Bool
	{
		return roundToIntValue;
	}

	private function setTransition(value:Dynamic):Void
	{
		easeValue = resolveEase(value);
		if (easeValue != Ease.CUSTOM) transition = Ease.toFunction(easeValue);
		else if (Std.isOfType(value, String)) transition = Transitions.getTransition(cast value);
		else transition = cast value;
	}

	/** The built-in curve for a transition name or `Ease`; `CUSTOM` for a function or a registered custom name. */
	private static function resolveEase(value:Dynamic):Ease
	{
		if (value == null) return Ease.LINEAR;
		if (Std.isOfType(value, String))
		{
			var ease = Transitions.getEase(cast value);
			if (ease != Ease.CUSTOM) return ease;
			return Transitions.getTransition(cast value) != null ? Ease.CUSTOM : Ease.LINEAR;
		}
		if (Std.isOfType(value, Int))
		{
			var id:Int = value;
			return cast id;
		}
		return Ease.CUSTOM;
	}

	private function clearCallbacks():Void
	{
		completeCallback = null;
		completeArgs = null;
		repeatCallback = null;
		repeatArgs = null;
		repeatFinishCallback = null;
		repeatFinishArgs = null;
		repeatStartCallback = null;
		repeatStartArgs = null;
		startCallback = null;
		startArgs = null;
		updateCallback = null;
		updateArgs = null;
	}

	private function finish():Void
	{
		var callback = completeCallback;
		var callbackArgs = completeArgs;
		completeCallback = null;
		completeArgs = null;
		finished = true;
		dispatchEventWith(Event.REMOVE_FROM_JUGGLER);
		invokeCallback(callback, callbackArgs);
	}

	private function applyBindings(ratio:Float):Void
	{
		var resolvedRatio = ratio;
		var useReverse = reversed && (currentCycle & 1) == 1;
		if (useReverse) resolvedRatio = 1.0 - resolvedRatio;
		progress = easeValue == Ease.CUSTOM ? transition(resolvedRatio) : Ease.apply(easeValue, resolvedRatio);
		if (Math.isNaN(progress)) progress = 0.0;

		for (index in 0...bindingCount)
		{
			bindings[index].apply(target, progress, roundToIntValue);
		}
	}

	private inline function setCompleteCallback(callback:Dynamic, args:Array<Dynamic>):Void
	{
		completeCallback = callback;
		completeArgs = args;
	}

	private inline function setRepeatCallback(callback:Dynamic, args:Array<Dynamic>):Void
	{
		repeatCallback = callback;
		repeatArgs = args;
	}

	private inline function setRepeatFinishCallback(callback:Dynamic, args:Array<Dynamic>):Void
	{
		repeatFinishCallback = callback;
		repeatFinishArgs = args;
	}

	private inline function setRepeatStartCallback(callback:Dynamic, args:Array<Dynamic>):Void
	{
		repeatStartCallback = callback;
		repeatStartArgs = args;
	}

	private inline function setStartCallback(callback:Dynamic, args:Array<Dynamic>):Void
	{
		startCallback = callback;
		startArgs = args;
	}

	private inline function setUpdateCallback(callback:Dynamic, args:Array<Dynamic>):Void
	{
		updateCallback = callback;
		updateArgs = args;
	}

	private function getBinding(property:String):TweenPropertyBinding
	{
		for (index in 0...bindingCount)
		{
			var binding = bindings[index];
			if (binding.property == property) return binding;
		}

		return null;
	}

	private static function normalizeProperty(property:String):String
	{
		var markerIndex = property.indexOf("#");
		return markerIndex == -1 ? property : property.substring(0, markerIndex);
	}

	private static function restToArray(args:Rest<Dynamic>):Array<Dynamic>
	{
		if (args == null) return null;
		var result:Array<Dynamic> = [];
		for (value in args) result.push(value);
		return result.length > 0 ? result : null;
	}

	private static inline function invokeCallback(callback:Dynamic, args:Array<Dynamic>):Void
	{
		if (callback == null) return;

		switch (args != null ? args.length : 0)
		{
			case 0:
				callback();
			case 1:
				callback(args[0]);
			case 2:
				callback(args[0], args[1]);
			case 3:
				callback(args[0], args[1], args[2]);
			default:
				Reflect.callMethod(callback, callback, args);
		}
	}

	private inline function resolveNextCycleDelay():Float
	{
		var nextCycleIsReversed = reversed && (currentCycle & 1) == 1;
		if (nextCycleIsReversed && repeatReverseDelayTimeValue > 0.0) return repeatReverseDelayTimeValue;
		return repeatDelayTimeValue;
	}

	@:allow(gx.motion.Juggler)
	private override function __advanceManaged(time:Float):Bool
	{
		advanceTime(time);
		return !finished;
	}

	@:allow(gx.motion.Juggler)
	private static function fromPool(target:Dynamic, duration:Float, ?transition:Dynamic):Tween
	{
		if (pool.length > 0)
		{
			return pool.pop().reset(target, duration, transition);
		}

		return new Tween(target, duration, transition);
	}

	@:allow(gx.motion.Juggler)
	private override function __recycleManaged():Void
	{
		Tween.toPool(this);
	}

	@:allow(gx.motion.Juggler)
	private static function toPool(tween:Tween):Void
	{
		if (tween == null) return;

		tween.target = null;
		tween.currentCycle = -1;
		tween.currentTime = 0.0;
		tween.duration = 0.0001;
		tween.finished = false;
		tween.nextTween = null;
		tween.progress = 0.0;
		tween.reversed = false;
		tween.transition = Ease.toFunction(Ease.LINEAR);
		tween.easeValue = Ease.LINEAR;
		tween.pausedValue = false;
		tween.overwriteTargetTweensValue = false;
		tween.roundToIntValue = false;
		tween.startDelayValue = 0.0;
		tween.repeatCountValue = 1;
		tween.repeatDelayTimeValue = 0.0;
		tween.repeatReverseDelayTimeValue = 0.0;
		tween.clearCallbacks();
		for (index in 0...tween.bindingCount) tween.bindings[index].release();
		tween.bindingCount = 0;
		tween.removeEventListeners();
		pool.push(tween);
	}
}
