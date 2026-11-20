package gx.motion.timeline;

import gx.errors.ArgumentError;
import gx.motion.IAdvanceable;
import gx.motion.tween.Ease;
import gx.motion.tween.Transitions;
import gx.motion.tween.TweenBlend;
import gx.motion.tween.TweenProperty;
import gx.motion.tween.TweenPropertyInfo;
import gx.motion.tween.Tweenable;

/**
 * Plays a {@link MotionTimeline} on the objects it names.
 *
 * Binding resolves everything once: object ids through `resolve`, property names through each object's
 * `findTweenProperty`, ease names through `Transitions`. A frame then writes each track with one virtual call and
 * allocates nothing. Add the player to the owner's juggler; it costs nothing while stopped.
 *
 * - `play()` shows the timeline's first frame at once and runs it; `play("label")` starts at a label.
 * - `seek(time)` shows any moment without running it, for scrubbing in an editor; events don't fire.
 * - `onEvent` hears each event by name as the playhead reaches it, where code takes over.
 *
 * Before its first key a track leaves its property alone, and after its last key it holds that value.
 */
class TimelinePlayer implements IAdvanceable
{
	public var timeline(default, null):MotionTimeline;
	/** The playhead, in seconds. */
	public var time(default, null):Float = 0.0;
	/** Seconds to the last key, event or label. */
	public var duration(default, null):Float;
	public var playing(default, null):Bool = false;
	/** Multiplies the time the player advances by. */
	public var timeScale:Float = 1.0;
	/** Starts again from the beginning when the end is reached. */
	public var loop:Bool = false;
	/** Called with each event's name as the playhead reaches it. */
	public var onEvent:String->Void;
	/** Called when the playhead reaches the end without looping. */
	public var onComplete:Void->Void;

	private var trackCount:Int;
	private var targets:Array<Tweenable> = [];
	private var properties:Array<TweenProperty> = [];
	private var kinds:Array<Int> = [];
	private var bases:Array<Int> = [];
	private var boundValues:Array<Float> = [];
	private var startValues:Array<Float> = [];
	private var firstKey:Array<Int> = [];
	private var lastKey:Array<Int> = [];
	private var cursors:Array<Int> = [];
	private var settled:Array<Bool> = [];

	private var keyTimes:Array<Float> = [];
	private var keyValues:Array<Float> = [];
	private var keyHasValue:Array<Bool> = [];
	private var keyEases:Array<Ease> = [];
	private var keyCurves:Array<Float->Float> = [];

	private var eventTimes:Array<Float> = [];
	private var eventNames:Array<String> = [];
	private var nextEvent:Int = 0;

	private var startsKnown:Bool = false;
	/** Changes on every play, stop and seek, so an event handler that does one ends the step it was called from. */
	private var generation:Int = 0;

	private static inline var BASE_ABSOLUTE:Int = 0;
	private static inline var BASE_BOUND:Int = 1;
	private static inline var BASE_PLAY:Int = 2;

	/**
	 * Binds `timeline` to the objects `resolve` gives for its track targets.
	 *
	 * @param timeline The timeline.
	 * @param resolve The object for a target id, or `null` when there is none.
	 * @throws ArgumentError Naming a target `resolve` doesn't know, or a property its object doesn't list.
	 */
	public function new(timeline:MotionTimeline, resolve:String->Tweenable)
	{
		this.timeline = timeline;
		duration = timeline.duration;
		trackCount = timeline.tracks.length;

		for (track in timeline.tracks)
		{
			var target = resolve(track.target);
			if (target == null) throw new ArgumentError('The timeline moves "${track.target}", which isn\'t here');
			var property = target.findTweenProperty(track.property);
			if (property == TweenProperty.NONE)
			{
				var listed:Array<TweenPropertyInfo> = [];
				target.listTweenProperties(listed);
				throw new ArgumentError('"${track.target}" has no tweenable "${track.property}"; it has ${[for (info in listed) info.name].join(", ")}');
			}

			targets.push(target);
			properties.push(property);
			kinds.push(property.kind);
			bases.push(switch (track.base)
			{
				case BOUND: BASE_BOUND;
				case PLAY: BASE_PLAY;
				default: BASE_ABSOLUTE;
			});
			boundValues.push(target.getTweenValue(property));
			startValues.push(0.0);
			firstKey.push(keyTimes.length);
			for (key in track.keys)
			{
				keyTimes.push(key.time);
				keyValues.push(key.value != null ? key.value : 0.0);
				keyHasValue.push(key.value != null);
				var ease = Transitions.getEase(key.ease);
				keyEases.push(ease);
				keyCurves.push(ease == Ease.CUSTOM ? Transitions.getTransition(key.ease) : null);
			}
			lastKey.push(keyTimes.length - 1);
			cursors.push(keyTimes.length - track.keys.length);
			settled.push(false);
		}

		for (event in timeline.events)
		{
			eventTimes.push(event.time);
			eventNames.push(event.name);
		}
	}

	/**
	 * Plays from the start, or from a label: that moment shows at once, and its events fire.
	 *
	 * @param label A label's name, or `null` for the start.
	 * @throws ArgumentError When the timeline has no such label.
	 */
	public function play(?label:String):TimelinePlayer
	{
		var from = 0.0;
		if (label != null)
		{
			if (!timeline.labels.exists(label)) throw new ArgumentError('The timeline has no label "$label"');
			from = timeline.labels.get(label);
		}
		captureStarts();
		generation++;
		playing = true;
		jump(from);
		var current = generation;
		fireEvents(from);
		if (generation == current && time >= duration && !loop) finish();
		return this;
	}

	/** Stops where it is. */
	public function stop():Void
	{
		generation++;
		playing = false;
	}

	/**
	 * Shows the moment `seconds` in without playing: for scrubbing. Events don't fire, and the next `advanceTime` of a
	 * playing timeline goes on from here.
	 *
	 * @param seconds The moment, clamped to the timeline.
	 */
	public function seek(seconds:Float):Void
	{
		if (!startsKnown) captureStarts();
		generation++;
		jump(seconds < 0 ? 0 : seconds > duration ? duration : seconds);
	}

	public function advanceTime(delta:Float):Void
	{
		if (!playing || delta == 0.0) return;
		var current = generation;
		var next = time + delta * timeScale;
		while (true)
		{
			var end = next >= duration ? duration : next;
			time = end;
			writeAll(end);
			fireEvents(end);
			if (generation != current) return;
			if (next < duration) return;
			if (!loop || duration <= 0.0)
			{
				finish();
				return;
			}
			// Around again with what was left over
			next -= duration;
			jump(0.0);
			fireEvents(0.0);
			if (generation != current) return;
		}
	}

	private function finish():Void
	{
		generation++;
		playing = false;
		if (onComplete != null) onComplete();
	}

	/** Puts the playhead at `seconds`, writing every track, with events after it still to come. */
	private function jump(seconds:Float):Void
	{
		time = seconds;
		for (track in 0...trackCount)
		{
			cursors[track] = firstKey[track];
			settled[track] = false;
		}
		nextEvent = 0;
		while (nextEvent < eventTimes.length && eventTimes[nextEvent] < seconds) nextEvent++;
		writeAll(seconds);
	}

	private function fireEvents(upTo:Float):Void
	{
		var current = generation;
		while (nextEvent < eventTimes.length && eventTimes[nextEvent] <= upTo)
		{
			var name = eventNames[nextEvent++];
			if (onEvent != null) onEvent(name);
			if (generation != current) return;
		}
	}

	private function captureStarts():Void
	{
		for (track in 0...trackCount) startValues[track] = targets[track].getTweenValue(properties[track]);
		startsKnown = true;
	}

	private function writeAll(seconds:Float):Void
	{
		for (track in 0...trackCount) write(track, seconds);
	}

	private inline function write(track:Int, seconds:Float):Void
	{
		var first = firstKey[track];
		if (seconds >= keyTimes[first] && !settled[track])
		{
			var last = lastKey[track];
			var key = cursors[track];
			if (key < first || keyTimes[key] > seconds) key = first;
			while (key < last && keyTimes[key + 1] <= seconds) key++;
			cursors[track] = key;

			var value:Float;
			if (key == last)
			{
				value = valueOf(track, last);
				settled[track] = true;
			}
			else
			{
				var span = keyTimes[key + 1] - keyTimes[key];
				var ratio = span > 0.0 ? (seconds - keyTimes[key]) / span : 1.0;
				value = TweenBlend.blend(kinds[track], valueOf(track, key), valueOf(track, key + 1), eased(key, ratio));
			}
			targets[track].setTweenValue(properties[track], value);
		}
	}

	private inline function valueOf(track:Int, key:Int):Float
	{
		var value = keyHasValue[key] ? keyValues[key] : startValues[track];
		return switch (bases[track])
		{
			case BASE_BOUND: keyHasValue[key] ? boundValues[track] + value : value;
			case BASE_PLAY: keyHasValue[key] ? startValues[track] + value : value;
			default: value;
		}
	}

	/** A built-in curve ends exactly on 0 and 1, as a tween's does. */
	private inline function eased(key:Int, ratio:Float):Float
	{
		var ease = keyEases[key];
		return if (ease == Ease.CUSTOM) keyCurves[key](ratio) else if (ratio >= 1.0) 1.0 else if (ratio <= 0.0) 0.0 else Ease.apply(ease, ratio);
	}
}
