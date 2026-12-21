package cases.motion;

import gx.errors.ArgumentError;
import gx.motion.timeline.MotionDocument;
import gx.motion.timeline.MotionTimeline;
import gx.motion.timeline.TimelinePlayer;
import utest.Assert;
import utest.Test;

/** What a timeline document may not say, and what a player does between keys, at its ends and when it is told otherwise. */
class TimelineRulesTest extends Test
{
	public function testEveryMistakeIsNamedWithWhereItIs():Void
	{
		Assert.stringContains("level.json is not JSON", errorOf("{", "level.json"));
		Assert.stringContains("timeline document is not JSON", errorOf("{"));
		Assert.stringContains("is version null; this reads version 1", errorOf("{}"));
		Assert.stringContains('has no "timelines"', errorOf('{"version": 1}'));
		assertTrackError('has no "target"', '{"property": "x", "keys": [{"time": 0}]}');
		assertTrackError('has no "target"', '{"target": "", "property": "x", "keys": [{"time": 0}]}');
		assertTrackError('(a) has no "property"', '{"target": "a", "keys": [{"time": 0}]}');
		assertTrackError('(a) has no "property"', '{"target": "a", "property": "", "keys": [{"time": 0}]}');
		assertTrackError('(a.x) has no keys', '{"target": "a", "property": "x"}');
		assertTrackError('(a.x) has no keys', '{"target": "a", "property": "x", "keys": []}');
		assertTrackError('has base "sideways"', '{"target": "a", "property": "x", "base": "sideways", "keys": [{"time": 0}]}');
		assertTrackError('key 1 needs a "time"', '{"target": "a", "property": "x", "keys": [{"time": 0}, {"value": 3}]}');
		assertTrackError('key 0 needs a "time"', '{"target": "a", "property": "x", "keys": [{"time": -0.5}]}');
		assertTrackError('key 0 needs a "time"', '{"target": "a", "property": "x", "keys": [{"time": "0"}]}');
		assertTrackError('key 1 at 1 comes before the key before it at 2', '{"target": "a", "property": "x", "keys": [{"time": 2}, {"time": 1}]}');
		assertTrackError('key 0 has a value that is not a number', '{"target": "a", "property": "x", "keys": [{"time": 0, "value": "3"}]}');
		assertError('timeline "t", event 1 has no name', '{"events": [{"time": 0, "name": "a"}, {"time": 1}]}');
		assertError('timeline "t", event 0 has no name', '{"events": [{"time": 0, "name": ""}]}');
		assertError('event "a" needs a "time"', '{"events": [{"name": "a"}]}');
		assertError('label "l" needs a time of 0 or more', '{"labels": {"l": -1}}');
		assertError('label "l" needs a time of 0 or more', '{"labels": {"l": "soon"}}');

		var threw = "";
		try document('{}').get("other") catch (error:ArgumentError) threw = error.message;
		Assert.stringContains('No timeline "other" in this document; it has "t"', threw);
	}

	public function testNothingIsAnEmptyTimeline():Void
	{
		var empty = document('{}').get("t");
		Assert.equals(0, empty.tracks.length + empty.events.length);
		Assert.equals(0.0, empty.duration);
		var completes = 0, player = new TimelinePlayer(empty, _ -> null);
		player.onComplete = () -> completes++;
		player.play();
		Assert.equals(1, completes);
		Assert.isFalse(player.playing);

		// It has no way to go around, so it ends though it is to loop
		player.loop = true;
		player.play();
		Assert.isTrue(player.playing);
		player.advanceTime(1);
		Assert.equals(2, completes);
	}

	public function testItIsAsLongAsItsLastKeyEventOrLabel():Void
	{
		var track = '"tracks": [{"target": "a", "property": "value", "keys": [{"time": 2}]}]';
		Assert.floatEquals(2, document('{$track}').get("t").duration);
		Assert.floatEquals(3, document('{$track, "events": [{"time": 3, "name": "e"}]}').get("t").duration);
		Assert.floatEquals(4, document('{$track, "events": [{"time": 3, "name": "e"}], "labels": {"l": 4}}').get("t").duration);
		Assert.floatEquals(2, document('{$track, "events": [{"time": 1, "name": "e"}], "labels": {"l": 0}}').get("t").duration);
	}

	public function testTheDocumentSaysTheSameWhenItIsWritten():Void
	{
		var written = document('{"tracks": [{"target": "a", "property": "value", "base": "play", "keys": [{"time": 0}, {"time": 1, "value": 0, "ease": "backIn"}]}],
			"events": [{"time": 2, "name": "c"}, {"time": 1, "name": "a"}, {"time": 1, "name": "b"}], "labels": {"l": 0.5}}').stringify();
		Assert.equals(written, MotionDocument.parse(written).stringify());
		var timeline = MotionDocument.parse(written).get("t"), keys = timeline.tracks[0].keys;
		Assert.same(["a", "b", "c"], [for (event in timeline.events) event.name]);
		Assert.isNull(keys[0].value);
		Assert.equals("linear", keys[0].ease);
		Assert.equals(0.0, keys[1].value);
		Assert.equals("backIn", keys[1].ease);
		// What needn't be said isn't
		Assert.equals(-1, written.indexOf('"linear"'));
		Assert.equals(-1, written.indexOf('null'));
	}

	public function testItGoesFromKeyToKeyAndHoldsTheLast():Void
	{
		var target = new NamedTarget(7), player = player(target, '{"time": 1, "value": 10}, {"time": 2, "value": 20}, {"time": 2, "value": 50}, {"time": 4, "value": 60}', "absolute", 5);
		player.play();
		Assert.floatEquals(7, target.value);
		// Forth, back and across several keys at once
		var moments:Array<Array<Float>> = [[1, 10], [1.5, 15], [1.999, 19.99], [2, 50], [3, 55], [1.25, 12.5], [4, 60], [5, 60], [2.5, 52.5]];
		for (moment in moments)
		{
			player.seek(moment[0]);
			Assert.floatEquals(moment[1], target.value, 'at ${moment[0]}');
			Assert.floatEquals(moment[0], player.time);
		}
		// Past its last key it leaves the property to others
		player.seek(4.5);
		target.value = 1;
		player.advanceTime(0.25);
		Assert.floatEquals(1, target.value);
		player.seek(-3);
		Assert.floatEquals(0, player.time);
	}

	public function testWhatItsValuesAreMeasuredFrom():Void
	{
		var keys = '{"time": 0}, {"time": 1, "value": 10}';
		for (base => expected in ["absolute" => [30.0, 20.0, 10.0], "bound" => [30.0, 70 / 2, 40.0 - 0], "play" => [30.0, 35.0, 40.0]])
		{
			var target = new NamedTarget(30), player = player(target, keys, base);
			player.play();
			Assert.floatEquals(expected[0], target.value, base);
			player.advanceTime(0.5);
			Assert.floatEquals(expected[1], target.value, base);
			player.advanceTime(0.5);
			Assert.floatEquals(expected[2], target.value, base);
		}

		// Bound at 30, played from 100
		var target = new NamedTarget(30), bound = player(target, '{"time": 0, "value": 1}, {"time": 1, "value": 2}', "bound");
		var play = player(target, '{"time": 0, "value": 1}, {"time": 1, "value": 2}', "play");
		target.value = 100;
		play.play();
		Assert.floatEquals(101, target.value);
		bound.play();
		Assert.floatEquals(31, target.value);
	}

	public function testItRunsAtItsTimeScaleAndNotAtAllWhenStopped():Void
	{
		var target = new NamedTarget(), player = player(target, '{"time": 0, "value": 0}, {"time": 10, "value": 10}');
		player.advanceTime(1);
		Assert.floatEquals(0, player.time);
		player.timeScale = 3;
		player.play();
		player.advanceTime(1);
		Assert.floatEquals(3, target.value);
		player.advanceTime(0);
		Assert.floatEquals(3, target.value);
		player.stop();
		player.advanceTime(1);
		Assert.floatEquals(3, target.value);
		// It goes on from where it is put
		player.timeScale = 1;
		player.play();
		player.seek(6);
		player.advanceTime(1);
		Assert.floatEquals(7, target.value);
	}

	public function testEventsAreToldOfInOrderOnceEach():Void
	{
		var told:Array<String> = [], player = eventPlayer(told);
		player.play();
		Assert.same(["start"], told);
		player.advanceTime(0.5);
		Assert.same(["start"], told);
		player.advanceTime(1.5);
		Assert.same(["start", "one", "too", "two"], told);
		player.advanceTime(1);
		Assert.same(["start", "one", "too", "two", "end", "complete"], told);
		player.advanceTime(1);
		Assert.equals(6, told.length);
	}

	public function testGoingAroundTellsOfTheEventsAtBothEnds():Void
	{
		var told:Array<String> = [], player = eventPlayer(told);
		player.loop = true;
		player.play();
		player.advanceTime(3);
		// It ended just now, and began again
		Assert.same(["start", "one", "too", "two", "end", "start"], told);
		Assert.floatEquals(0, player.time);
		player.advanceTime(6.5);
		Assert.equals(6 + 5 + 5, told.length);
		Assert.floatEquals(0.5, player.time);
		Assert.isTrue(player.playing);
	}

	public function testAListenerThatStopsOrMovesItEndsTheStep():Void
	{
		for (at in ["start", "one", "end"])
		{
			for (loop in [false, true])
			{
				var told:Array<String> = [], player = eventPlayer(told), times = 0;
				player.loop = loop;
				player.onEvent = function(name)
				{
					told.push(name);
					if (name == at && times++ == 0) player.stop();
				};
				player.play();
				if (at != "start") player.advanceTime(10);
				Assert.equals(at, told[told.length - 1]);
				Assert.isFalse(player.playing);
			}
		}

		// Moved back it plays on from there in the next step
		var told:Array<String> = [], player = eventPlayer(told), times = 0;
		player.onEvent = function(name)
		{
			told.push(name);
			if (name == "two" && times++ == 0) player.seek(0.5);
		};
		player.play();
		player.advanceTime(10);
		Assert.floatEquals(0.5, player.time);
		player.advanceTime(10);
		Assert.same(["start", "one", "too", "two", "one", "too", "two", "end", "complete"], told);

		// Stopped at the start of another round
		told = [];
		player = eventPlayer(told);
		player.loop = true;
		player.onEvent = function(name)
		{
			told.push(name);
			if (told.length == 6) player.stop();
		};
		player.play();
		player.advanceTime(10);
		Assert.equals("start", told[5]);
		Assert.equals(6, told.length);
	}

	public function testPlayedFromItsEndItIsOver():Void
	{
		var told:Array<String> = [], player = eventPlayer(told);
		player.play("last");
		Assert.same(["end", "complete"], told);
		Assert.isFalse(player.playing);
		Assert.raises(() -> player.play("nowhere"), ArgumentError);
	}

	public function testATargetThatIsNotThereIsNamed():Void
	{
		var threw = "";
		try new TimelinePlayer(timeline('{"time": 0}'), _ -> null) catch (error:ArgumentError) threw = error.message;
		Assert.stringContains('moves "a", which isn\'t here', threw);
	}

	private static function eventPlayer(told:Array<String>):TimelinePlayer
	{
		var player = new TimelinePlayer(document('{"events": [{"time": 0, "name": "start"}, {"time": 1, "name": "one"}, {"time": 1, "name": "too"},
			{"time": 2, "name": "two"}, {"time": 3, "name": "end"}], "labels": {"last": 3}}').get("t"), _ -> null);
		player.onEvent = name -> told.push(name);
		player.onComplete = () -> told.push("complete");
		return player;
	}

	private static function player(target:NamedTarget, keys:String, base:String = "absolute", length:Float = 0):TimelinePlayer
	{
		return new TimelinePlayer(timeline(keys, base, length), _ -> target);
	}

	private static function timeline(keys:String, base:String = "absolute", length:Float = 0):MotionTimeline
	{
		return document('{"tracks": [{"target": "a", "property": "value", "base": "$base", "keys": [$keys]}], "labels": {"end": $length}}').get("t");
	}

	private static function document(timeline:String):MotionDocument
	{
		return MotionDocument.parse('{"version": 1, "timelines": {"t": $timeline}}');
	}

	private static function errorOf(json:String, ?source:String):String
	{
		try
		{
			if (source != null) MotionDocument.parse(json, source);
			else MotionDocument.parse(json);
		}
		catch (error:ArgumentError) return error.message;
		return "";
	}

	private static function assertError(expected:String, timeline:String, ?pos:haxe.PosInfos):Void
	{
		Assert.stringContains(expected, errorOf('{"version": 1, "timelines": {"t": $timeline}}'), pos);
	}

	private static function assertTrackError(expected:String, track:String, ?pos:haxe.PosInfos):Void
	{
		assertError(expected, '{"tracks": [$track]}', pos);
	}
}

private class NamedTarget implements gx.motion.tween.Tweenable
{
	@:tween public var value:Float;

	public function new(value:Float = 0)
	{
		this.value = value;
	}
}
