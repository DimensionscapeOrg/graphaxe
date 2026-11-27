package cases.audio;

import gx._internal.lime.audio.LimeAudioBackend;
import gx.audio.PlaybackOptions;
import gx.audio._internal.AudioClipData;
import lime.app.Future;
import lime.media.AudioBuffer;
import lime.utils.AssetLibrary;
import lime.utils.AssetType;
import lime.utils.Assets;
import utest.Assert;
import utest.Test;

/** A sound among an app's assets that is asked for as a stream is opened as one, and not decoded whole. **/
class StreamedAssetTest extends Test {
	static inline final LIBRARY = "streamed-assets-test";
	static inline final SONG = LIBRARY + ":song.ogg";

	var library:SongLibrary;

	public function setup():Void {
		library = new SongLibrary();
		Assets.registerLibrary(LIBRARY, library);
	}

	public function teardown():Void Assets.unloadLibrary(LIBRARY);

	public function testAPackagedSongIsStreamed():Void {
		var clip:AudioClipData = null;
		new LimeAudioBackend().streamClip(SONG, data -> clip = data, error -> Assert.fail(Std.string(error)));
		Assert.equals(1, library.streamed);
		Assert.equals(0, library.decoded);
		Assert.notNull(clip);
		Assert.isTrue(clip.streaming);
		Assert.floatEquals(2.5, clip.length);
		Assert.equals(SONG, clip.sourcePath);
		Assert.isFalse(Assets.cache.audio.exists(SONG));
	}

	public function testASongOfUnknownLengthHasNone():Void {
		library.seconds = Math.POSITIVE_INFINITY;
		var clip:AudioClipData = null;
		new LimeAudioBackend().streamClip(SONG, data -> clip = data, error -> Assert.fail(Std.string(error)));
		Assert.floatEquals(0, clip.length);
	}

	/** On the web a sound ends by a timer, which starts again when its rate is set. **/
	public function testFadingLeavesTheRateAlone():Void {
		var rates:Array<Float> = [], clip:AudioClipData = null;
		library.howl = {
			_volume: 1.0,
			_html5: true,
			duration: () -> 2.5,
			play: () -> 1001,
			seek: () -> 0,
			volume: () -> {},
			on: () -> {},
			off: () -> {},
			stop: () -> {},
			pos: () -> {},
			pannerAttr: () -> {},
			unload: () -> {},
			rate: (?value:Float) -> {
				if (value != null) rates.push(value);
				return 1.0;
			}
		};
		var backend = new LimeAudioBackend();
		backend.streamClip(SONG, data -> clip = data, error -> Assert.fail(Std.string(error)));
		var voice = backend.createVoice(clip, new PlaybackOptions(), () -> {});
		rates.resize(0);
		for (i in 0...10) {
			voice.gain = i / 10;
			voice.pitch = 1;
		}
		Assert.equals(0, rates.length);
		voice.pitch = 1.5;
		Assert.same([1.5], rates);
		voice.dispose();
	}

	public function testASongThatCannotBeStreamedSaysSo():Void {
		library.broken = true;
		var error:Dynamic = null;
		new LimeAudioBackend().streamClip(SONG, _ -> Assert.fail("It can't be had."), e -> error = e);
		Assert.notNull(error);
	}
}

private class SongLibrary extends AssetLibrary {
	public var streamed:Int = 0;
	public var decoded:Int = 0;
	public var broken:Bool = false;
	public var seconds:Float = 2.5;
	public var howl:Dynamic = null;

	override public function exists(id:String, type:String):Bool return id == "song.ogg" && (type == SOUND || type == MUSIC);

	override public function loadAudioBuffer(id:String):Future<AudioBuffer> {
		decoded++;
		return cast Future.withError("This would decode all of it.");
	}

	override public function loadAudioBufferStream(id:String):Future<AudioBuffer> {
		streamed++;
		if (broken) return cast Future.withError("No such file.");
		var buffer = new AudioBuffer();
		// What plays it, which knows its length
		@:privateAccess buffer.__srcHowl = howl != null ? cast howl : cast {duration: () -> seconds, unload: () -> {}};
		return Future.withValue(buffer);
	}
}
