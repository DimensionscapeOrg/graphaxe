package cases.audio;

#if (js && html5)
import gx._internal.lime.audio.LimeAudioBackend;
import gx.audio.AudioEngine;
import gx.audio.Sound;
import gx.audio._internal.AudioClipData;
import haxe.crypto.Base64;
import haxe.ds.Vector;
import haxe.io.Bytes;
import haxe.io.BytesOutput;
import lime.app.Future;
import lime.media.AudioBuffer;
import lime.media.howlerjs.Howl;
import lime.media.howlerjs.Howler;
import lime.utils.AssetLibrary;
import lime.utils.AssetType;
import lime.utils.Assets;
import lime.utils.UInt8Array;
import utest.Assert;
import utest.Async;
import utest.Test;

/** Sounds on the web, which the browser decodes and keeps the samples of. **/
class WebSoundTest extends Test {
	static inline final LIBRARY = "web-sound-test";
	/** More than is read of the browser at a time. **/
	static inline final FRAMES = 5000;

	var engine:AudioEngine;
	var rate:Int;

	public function setup():Void {
		engine = new AudioEngine(new LimeAudioBackend());
		// Makes the sound system, whose rate sounds are decoded at: theirs is the same, so that their samples stay as they are
		Howler.volume();
		rate = Std.int(Howler.ctx.sampleRate);
	}

	public function teardown():Void {
		engine.dispose();
		if (Assets.hasLibrary(LIBRARY)) Assets.unloadLibrary(LIBRARY);
	}

	@:timeout(10000)
	public function testASoundIsDecodedOnce(async:Async):Void {
		var decoder:Dynamic = untyped BaseAudioContext.prototype, decode:Dynamic = decoder.decodeAudioData, decoded = 0;
		decoder.decodeAudioData = function(data:Dynamic, done:Dynamic, failed:Dynamic):Dynamic {
			decoded++;
			return decode.call(js.Lib.nativeThis, data, done, failed);
		};
		load(uri(wave(FRAMES)), async, sound -> {
			decoder.decodeAudioData = decode;
			Assert.equals(1, decoded);
			Assert.equals(2, sound.channels);
			Assert.equals(rate, sound.sampleRate);
			Assert.floatEquals(FRAMES / rate, sound.length, 1e-6);
			Assert.isFalse(sound.streaming);
		});
	}

	@:timeout(10000)
	public function testItsSamplesCanBeRead(async:Async):Void {
		load(uri(wave(FRAMES)), async, sound -> {
			var out = new Vector<Float>(FRAMES * 2);
			Assert.equals(FRAMES - 10, sound.readFrames(10, FRAMES, out));
			var wrong = [for (i in 0...FRAMES - 10) for (c in 0...2) if (Math.abs(out[i * 2 + c] - sample(10 + i, c) / 32768) > 1e-4) '$i, $c'];
			Assert.equals(0, wrong.length, 'the wrong samples: ${wrong.slice(0, 5).join("; ")}');
			Assert.equals(3, sound.readFrames(FRAMES - 3, 10, out));
			Assert.equals(0, sound.readFrames(FRAMES, 10, out));
			// No more than there is room for
			var few = new Vector<Float>(5);
			few[4] = 9;
			Assert.equals(2, sound.readFrames(0, 10, few));
			Assert.equals(9.0, few[4]);
			// And while it plays, which is when they are looked at
			var voice = sound.playWith();
			Assert.equals(FRAMES, sound.readFrames(0, FRAMES, out));
			Assert.floatEquals(sample(4000, 1) / 32768, out[8001], 1e-4);
			voice.stop();
		});
	}

	@:timeout(10000)
	public function testADisposedSoundLetsGoOfItsSamples(async:Async):Void {
		load(uri(wave(100)), async, sound -> {
			var clip:AudioClipData = @:privateAccess sound.__data, buffer:AudioBuffer = clip.nativeData, howl = buffer.src;
			Assert.notNull(kept(howl));
			sound.dispose();
			Assert.equals(0, sound.readFrames(0, 10, new Vector(20)));
			Assert.isNull(clip.samples);
			Assert.isNull(kept(howl));
		});
	}

	@:timeout(10000)
	public function testASoundPlayedThroughAnElementHasNone(async:Async):Void {
		Assets.registerLibrary(LIBRARY, new SoundLibrary(() -> AudioBuffer.loadFromFileStream(uri(wave(rate)))));
		load(LIBRARY + ":sound", async, sound -> {
			Assert.isTrue(sound.streaming);
			Assert.floatEquals(1, sound.length, 0.01);
			Assert.equals(0, sound.readFrames(0, 10, new Vector(20)));
		});
	}

	@:timeout(10000)
	public function testASoundStillBeingDecodedIsWaitedFor(async:Async):Void {
		Assets.registerLibrary(LIBRARY, new SoundLibrary(() -> Future.withValue(AudioBuffer.fromBytes(wave(FRAMES)))));
		load(LIBRARY + ":sound", async, sound -> {
			Assert.equals(2, sound.channels);
			Assert.equals(10, sound.readFrames(0, 10, new Vector(20)));
		});
	}

	@:timeout(10000)
	public function testOneThatCannotBeDecodedIsAnError(async:Async):Void {
		var broken = wave(100);
		broken.fill(12, broken.length - 12, 0);
		Assets.registerLibrary(LIBRARY, new SoundLibrary(() -> Future.withValue(AudioBuffer.fromBytes(broken))));
		engine.load(LIBRARY + ":sound", _ -> {
			Assert.fail("It was loaded");
			async.done();
		}, e -> {
			Assert.notNull(e);
			async.done();
		});
	}

	public function testTheSoundSystemIsMadeOnce():Void {
		var howler:Dynamic = Howler, made = Howler.ctx;
		// As Howler is before its first sound
		howler.autoUnlock = true;
		howler._audioUnlocked = howler._mobileUnloaded = false;
		new LimeAudioBackend();
		new Howl({src: ["sound.ogg"], preload: false}).unload();
		Assert.isFalse(howler.autoUnlock);
		Assert.equals(made, Howler.ctx);
	}

	/** What Howler keeps of a sound, to play it from. **/
	static function kept(howl:Dynamic):Dynamic {
		var node:Dynamic = Howler.ctx.createGain();
		howl._refreshBuffer({_node: node, _rate: 1});
		return node.bufferSource.buffer;
	}

	function load(path:String, async:Async, then:Sound->Void):Void
		engine.load(path, sound -> {
			then(sound);
			sound.dispose();
			async.done();
		}, e -> {
			Assert.fail(Std.string(e));
			async.done();
		});

	static function sample(frame:Int, channel:Int):Int
		return ((frame * 37 + channel * 20011) & 0xFFFF) - 32768;

	/** A sound of two channels, so many frames long. **/
	function wave(frames:Int):Bytes {
		var o = new BytesOutput(), size = frames * 4;
		o.writeString("RIFF");
		o.writeInt32(36 + size);
		o.writeString("WAVEfmt ");
		o.writeInt32(16);
		o.writeUInt16(1);
		o.writeUInt16(2);
		o.writeInt32(rate);
		o.writeInt32(rate * 4);
		o.writeUInt16(4);
		o.writeUInt16(16);
		o.writeString("data");
		o.writeInt32(size);
		for (frame in 0...frames)
			for (channel in 0...2)
				o.writeInt16(sample(frame, channel));
		return o.getBytes();
	}

	static function uri(sound:Bytes):String
		return "data:audio/wav;base64," + Base64.encode(sound);
}

private class SoundLibrary extends AssetLibrary {
	final sound:Void->Future<AudioBuffer>;

	public function new(sound:Void->Future<AudioBuffer>) {
		super();
		this.sound = sound;
	}

	override public function exists(id:String, type:String):Bool
		return id == "sound" && type == AssetType.SOUND;

	override public function loadAudioBuffer(id:String):Future<AudioBuffer>
		return sound();
}
#end
