package cases.motion;

import gx.display.Sprite;
import gx.errors.ArgumentError;
import gx.motion.Juggler;
import gx.motion.timeline.MotionDocument;
import gx.motion.timeline.TimelinePlayer;
import gx.motion.tween.Ease;
import gx.motion.tween.Tweenable;
import utest.Assert;
import utest.Test;

/** Timelines as data: the document, binding by name, playing, events, labels and seeking. */
class TimelineTest extends Test
{
	static final DOCUMENT = '{
		"version": 1,
		"timelines": {
			"arrive": {
				"tracks": [
					{"target": "card", "property": "y", "keys": [{"time": 0, "value": 300, "ease": "quadOut"}, {"time": 1, "value": 0}]},
					{"target": "card", "property": "alpha", "keys": [{"time": 0.5, "value": 0}, {"time": 1, "value": 1}]},
					{"target": "bar", "property": "y", "base": "bound", "keys": [{"time": 0, "value": 80, "ease": "expoOut"}, {"time": 2, "value": 0}]},
					{"target": "rig", "property": "zoom", "keys": [{"time": 0, "ease": "linear"}, {"time": 1, "value": 2}]}
				],
				"events": [{"time": 1.5, "name": "settled"}, {"time": 0, "name": "started"}],
				"labels": {"half": 0.5}
			},
			"leave": {
				"tracks": [{"target": "bar", "property": "y", "base": "play", "keys": [{"time": 0, "value": 0, "ease": "backIn"}, {"time": 1, "value": 50}]}],
				"events": [{"time": 1, "name": "left"}]
			}
		}
	}';

	var card:Sprite;
	var bar:Sprite;
	var rig:TimelineRig;

	public function setup():Void
	{
		card = new Sprite();
		bar = new Sprite();
		bar.y = 400;
		rig = new TimelineRig();
		rig.zoom = 1;
	}

	function resolve(id:String):Tweenable
	{
		return switch (id)
		{
			case "card": card;
			case "bar": bar;
			case "rig": rig;
			default: null;
		}
	}

	public function testAHoldKeyCutsToTheNextKey():Void
	{
		var document = MotionDocument.parse('{"version": 1, "timelines": {"cut": {"tracks": [
			{"target": "card", "property": "x", "keys": [{"time": 0, "value": 10, "ease": "hold"}, {"time": 1, "value": 50, "ease": "linear"}, {"time": 2, "value": 100}]}
		]}}}');
		var player = new TimelinePlayer(document.get("cut"), resolve);
		player.play();
		Assert.floatEquals(10, card.x);
		player.advanceTime(0.99);
		Assert.floatEquals(10, card.x); // held, not 49.6
		player.advanceTime(0.01);
		Assert.floatEquals(50, card.x); // the cut
		player.advanceTime(0.5);
		Assert.floatEquals(75, card.x);
		player.seek(0.5);
		Assert.floatEquals(10, card.x);
	}

	public function testPlayShowsTheFirstFrameAtOnceAndRuns():Void
	{
		var player = new TimelinePlayer(MotionDocument.parse(DOCUMENT).get("arrive"), resolve);
		var events:Array<String> = [];
		player.onEvent = name -> events.push(name);
		card.alpha = 0.25;
		player.play();
		Assert.floatEquals(300, card.y);
		Assert.floatEquals(480, bar.y); // 80 below where it was bound
		Assert.floatEquals(0.25, card.alpha); // before its first key: left alone
		Assert.same(["started"], events);

		player.advanceTime(0.5);
		Assert.floatEquals(300 - 300 * Ease.apply(Ease.QUAD_OUT, 0.5), card.y);
		Assert.floatEquals(0, card.alpha);
		Assert.floatEquals(1.5, rig.zoom); // from where it was when playing started

		player.advanceTime(0.5);
		Assert.equals(0.0, card.y);
		Assert.floatEquals(1, card.alpha);
		Assert.floatEquals(2, rig.zoom);

		player.advanceTime(1.0);
		Assert.equals(400.0, bar.y); // back where it was bound, exactly
		Assert.same(["started", "settled"], events);
		Assert.isFalse(player.playing);
	}

	public function testPlayBaseMeasuresFromWhereItIsWhenPlaybackStarts():Void
	{
		var document = MotionDocument.parse(DOCUMENT);
		var leave = new TimelinePlayer(document.get("leave"), resolve);
		var left = 0;
		leave.onEvent = name -> if (name == "left") left++;
		bar.y = 123;
		leave.play();
		leave.advanceTime(1.0);
		Assert.equals(173.0, bar.y);
		Assert.equals(1, left);
	}

	public function testSeekShowsAMomentWithoutEvents():Void
	{
		var player = new TimelinePlayer(MotionDocument.parse(DOCUMENT).get("arrive"), resolve);
		var events = 0;
		player.onEvent = _ -> events++;
		player.seek(1.0);
		Assert.equals(0.0, card.y);
		Assert.floatEquals(1, card.alpha);
		player.seek(0.0);
		Assert.floatEquals(300, card.y);
		player.seek(10);
		Assert.equals(2.0, player.time);
		Assert.equals(0, events);
		Assert.isFalse(player.playing);
	}

	public function testALabelStartsThere():Void
	{
		var player = new TimelinePlayer(MotionDocument.parse(DOCUMENT).get("arrive"), resolve);
		var events:Array<String> = [];
		player.onEvent = name -> events.push(name);
		player.play("half");
		Assert.floatEquals(0.5, player.time);
		Assert.floatEquals(300 - 300 * Ease.apply(Ease.QUAD_OUT, 0.5), card.y);
		Assert.same([], events); // "started" was before the label
	}

	public function testAnEventHandlerCanStopOrReplay():Void
	{
		var player = new TimelinePlayer(MotionDocument.parse(DOCUMENT).get("arrive"), resolve);
		var completes = 0;
		player.onComplete = () -> completes++;
		player.onEvent = name -> if (name == "settled") player.stop();
		player.play();
		player.advanceTime(5.0);
		Assert.isFalse(player.playing);
		Assert.equals(0, completes);
		Assert.floatEquals(2.0, player.time); // a step runs to its end, then calls out the events it crossed
	}

	public function testLoopingGoesAroundWithTheTimeLeftOver():Void
	{
		var player = new TimelinePlayer(MotionDocument.parse(DOCUMENT).get("leave"), resolve);
		player.loop = true;
		var left = 0;
		player.onEvent = _ -> left++;
		player.play();
		player.advanceTime(2.5);
		Assert.isTrue(player.playing);
		Assert.floatEquals(0.5, player.time);
		Assert.equals(2, left);
	}

	public function testItRunsOnAJuggler():Void
	{
		var juggler = new Juggler();
		var player = new TimelinePlayer(MotionDocument.parse(DOCUMENT).get("arrive"), resolve);
		juggler.add(player);
		player.play();
		juggler.advanceTime(1.0);
		Assert.equals(0.0, card.y);
	}

	public function testTheDocumentRoundTrips():Void
	{
		var document = MotionDocument.parse(DOCUMENT);
		var again = MotionDocument.parse(document.stringify());
		var arrive = again.get("arrive");
		Assert.equals(4, arrive.tracks.length);
		Assert.equals("bound", (arrive.tracks[2].base : String));
		Assert.isNull(arrive.tracks[3].keys[0].value);
		Assert.equals("quadOut", arrive.tracks[0].keys[0].ease);
		Assert.equals("started", arrive.events[0].name); // sorted by time
		Assert.floatEquals(0.5, arrive.labels.get("half"));
		Assert.floatEquals(2, arrive.duration);
	}

	public function testErrorsSayWhatIsWrong():Void
	{
		assertError('{"version": 1, "timelines": {"a": {"tracks": [{"target": "card", "property": "y", "keys": [{"time": 1}, {"time": 0}]}]}}}', "comes before");
		assertError('{"version": 1, "timelines": {"a": {"tracks": [{"target": "card", "property": "y", "keys": [{"time": 0, "ease": "wobbly"}]}]}}}', "wobbly");
		assertError('{"version": 2, "timelines": {}}', "version 2");

		var missing = MotionDocument.parse('{"version": 1, "timelines": {"a": {"tracks": [{"target": "card", "property": "colour", "keys": [{"time": 0}]}]}}}');
		var threw = "";
		try new TimelinePlayer(missing.get("a"), resolve) catch (error:ArgumentError) threw = error.message;
		Assert.isTrue(threw.indexOf("no tweenable \"colour\"") >= 0, threw);
		Assert.isTrue(threw.indexOf("alpha") >= 0, threw);
	}

	function assertError(json:String, expected:String):Void
	{
		var threw = "";
		try MotionDocument.parse(json) catch (error:ArgumentError) threw = error.message;
		Assert.isTrue(threw.indexOf(expected) >= 0, '"$threw" should mention "$expected"');
	}
}

private class TimelineRig implements Tweenable
{
	@:tween public var zoom:Float = 1;

	public function new() {}
}
