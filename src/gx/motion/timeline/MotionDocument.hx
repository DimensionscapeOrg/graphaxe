package gx.motion.timeline;

import haxe.Json;
import gx.errors.ArgumentError;
import gx.motion.tween.Ease;
import gx.motion.tween.Transitions;

/**
 * A file of named timelines, as Beat Fusion Studio saves them and the game loads them:
 *
 * ```json
 * {
 * 	"version": 1,
 * 	"timelines": {
 * 		"arrive": {
 * 			"tracks": [
 * 				{"target": "grid", "property": "y", "keys": [{"time": 0, "value": 300, "ease": "expoOut"}, {"time": 1, "value": 0}]},
 * 				{"target": "bar", "property": "y", "base": "bound", "keys": [{"time": 0, "value": 80, "ease": "expoOut"}, {"time": 1.3, "value": 0}]}
 * 			],
 * 			"events": [{"time": 1.5, "name": "cameraSettled"}],
 * 			"labels": {"settle": 1.0}
 * 		}
 * 	}
 * }
 * ```
 *
 * A key's `ease` is the curve to the next key, by name; a key with no `value` starts from wherever the property is when
 * playback starts. A track's `base` measures its values from the property's bound or playback value instead of 0.
 */
class MotionDocument
{
	/** The format this reads and writes. */
	public static inline var VERSION:Int = 1;

	public var timelines:Map<String, MotionTimeline> = new Map();

	public function new() {}

	/**
	 * The timeline named `name`.
	 *
	 * @throws ArgumentError When the document has none by that name.
	 */
	public function get(name:String):MotionTimeline
	{
		var timeline = timelines.get(name);
		if (timeline == null)
		{
			throw new ArgumentError('No timeline "$name" in this document; it has ${[for (key in timelines.keys()) '"$key"'].join(", ")}');
		}
		return timeline;
	}

	/**
	 * Reads a document, checking everything a player will need: names, times in order, eases it knows.
	 *
	 * @param json The document's text.
	 * @param source Where it came from, for the error messages.
	 * @throws ArgumentError Naming the timeline, track and key that are wrong, and how.
	 */
	public static function parse(json:String, source:String = "timeline document"):MotionDocument
	{
		var data:Dynamic = try Json.parse(json) catch (error:Dynamic) throw new ArgumentError('$source is not JSON: $error');
		var version:Dynamic = Reflect.field(data, "version");
		if (version != VERSION) throw new ArgumentError('$source is version $version; this reads version $VERSION');

		var document = new MotionDocument();
		var timelines:Dynamic = Reflect.field(data, "timelines");
		if (timelines == null) throw new ArgumentError('$source has no "timelines"');
		for (name in Reflect.fields(timelines))
		{
			document.timelines.set(name, readTimeline(Reflect.field(timelines, name), '$source, timeline "$name"'));
		}
		return document;
	}

	/** The document as Studio saves it. */
	public function stringify():String
	{
		var out:Dynamic = {version: VERSION, timelines: {}};
		var names = [for (name in timelines.keys()) name];
		names.sort(Reflect.compare);
		for (name in names)
		{
			var timeline = timelines.get(name);
			var labels:Dynamic = {};
			for (label => time in timeline.labels) Reflect.setField(labels, label, time);
			Reflect.setField(out.timelines, name, {
				tracks: [
					for (track in timeline.tracks)
						{
							target: track.target,
							property: track.property,
							base: (track.base : String),
							keys: [for (key in track.keys) writeKey(key)]
						}
				],
				events: [for (event in timeline.events) {time: event.time, name: event.name}],
				labels: labels
			});
		}
		return Json.stringify(out, null, "\t");
	}

	private static function writeKey(key:MotionKey):Dynamic
	{
		var out:Dynamic = {time: key.time};
		if (key.value != null) out.value = key.value;
		if (key.ease != "linear") out.ease = key.ease;
		return out;
	}

	private static function readTimeline(data:Dynamic, where:String):MotionTimeline
	{
		var timeline = new MotionTimeline();
		var tracks:Array<Dynamic> = Reflect.field(data, "tracks");
		if (tracks != null)
		{
			for (index in 0...tracks.length) timeline.tracks.push(readTrack(tracks[index], '$where, track $index'));
		}
		var events:Array<Dynamic> = Reflect.field(data, "events");
		if (events != null)
		{
			for (index in 0...events.length)
			{
				var event = events[index];
				var name:String = Reflect.field(event, "name");
				if (name == null || name == "") throw new ArgumentError('$where, event $index has no name');
				timeline.events.push(new MotionEvent(readTime(event, '$where, event "$name"'), name));
			}
			timeline.events.sort((a, b) -> a.time < b.time ? -1 : a.time > b.time ? 1 : 0);
		}
		var labels:Dynamic = Reflect.field(data, "labels");
		if (labels != null)
		{
			for (label in Reflect.fields(labels))
			{
				var time:Dynamic = Reflect.field(labels, label);
				if (!Std.isOfType(time, Float) || time < 0) throw new ArgumentError('$where, label "$label" needs a time of 0 or more');
				timeline.labels.set(label, time);
			}
		}
		return timeline;
	}

	private static function readTrack(data:Dynamic, where:String):MotionTrack
	{
		var target:String = Reflect.field(data, "target");
		var property:String = Reflect.field(data, "property");
		if (target == null || target == "") throw new ArgumentError('$where has no "target"');
		if (property == null || property == "") throw new ArgumentError('$where ($target) has no "property"');
		where = '$where ($target.$property)';

		var base:String = Reflect.field(data, "base");
		if (base == null) base = TrackBase.ABSOLUTE;
		if (base != TrackBase.ABSOLUTE && base != TrackBase.BOUND && base != TrackBase.PLAY)
		{
			throw new ArgumentError('$where has base "$base"; it is "absolute", "bound" or "play"');
		}

		var keys:Array<Dynamic> = Reflect.field(data, "keys");
		if (keys == null || keys.length == 0) throw new ArgumentError('$where has no keys');
		var track = new MotionTrack(target, property, base);
		var previous = Math.NEGATIVE_INFINITY;
		for (index in 0...keys.length)
		{
			var key = keys[index];
			var time = readTime(key, '$where, key $index');
			if (time < previous) throw new ArgumentError('$where, key $index at $time comes before the key before it at $previous');
			previous = time;
			var value:Dynamic = Reflect.field(key, "value");
			if (value != null && !Std.isOfType(value, Float)) throw new ArgumentError('$where, key $index has a value that is not a number');
			var ease:String = Reflect.field(key, "ease");
			if (ease == null) ease = "linear";
			if (Transitions.getEase(ease) == Ease.CUSTOM && Transitions.getTransition(ease) == null)
			{
				throw new ArgumentError('$where, key $index eases by "$ease", which isn\'t a transition (try "quadOut", "expoInOut", "backIn")');
			}
			track.keys.push(new MotionKey(time, value, ease));
		}
		return track;
	}

	private static function readTime(data:Dynamic, where:String):Float
	{
		var time:Dynamic = Reflect.field(data, "time");
		if (!Std.isOfType(time, Float) || time < 0) throw new ArgumentError('$where needs a "time" of 0 or more seconds');
		return time;
	}
}
