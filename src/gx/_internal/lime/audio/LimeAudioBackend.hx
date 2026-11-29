package gx._internal.lime.audio;

import haxe.io.Path;
#if (js && html5)
import js.lib.Float32Array;
#end
import lime.media.AudioBuffer;
import lime.media.AudioSource;
#if (js && html5)
import lime.media.howlerjs.Howl;
import lime.media.howlerjs.Howler;
#end
import lime.utils.AssetType;
import lime.utils.Assets;
import gx.audio.AudioDistanceModel;
import gx.audio.AudioListener;
import gx.audio.PlaybackOptions;
import gx.audio._internal.AudioBackend;
import gx.audio._internal.AudioClipData;
import gx.audio._internal.AudioStreamHandle;
import gx.audio._internal.AudioVoiceHandle;
import gx.audio._internal.RecoverableAudioBackend;
import gx.audio._internal.StreamingAudioBackend;
import gx.errors.AssetError;
#if (lime_cffi && lime_openal)
import lime.media.openal.AL;
#end

class LimeAudioBackend implements AudioBackend implements RecoverableAudioBackend implements StreamingAudioBackend
{
	public var listenerX(default, null):Float = 0.0;
	public var listenerY(default, null):Float = 0.0;
	public var listenerZ(default, null):Float = 0.0;

	#if (js && html5)
	/** Where `readFrames` has the browser put one channel's samples, so many at a time. */
	private static var channelSamples:Float32Array;
	private static inline var CHANNEL_SAMPLES:Int = 2048;
	#end

	private var distanceModelValue:AudioDistanceModel = AudioDistanceModel.INVERSE_CLAMPED;
	private var loadedClips:Array<AudioClipData> = [];
	/** Sources played inside `startTogether`, started together when the outermost call returns; null outside one. */
	private var together:Array<AudioSource> = null;
	private var togetherDepth:Int = 0;
	#if (lime_cffi && lime_vorbis)
	/** `readFrames`' readers for streamed clips, opened on first use (null where the clip can't be read that way). */
	private final streamReaders = new Map<AudioClipData, LimeStreamReader>();
	#end

	public function new()
	{
		#if (js && html5)
		keepSoundSystem();
		#end
	}

	public function createVoice(data:AudioClipData, options:PlaybackOptions, onComplete:Void->Void):AudioVoiceHandle
	{
		var buffer:AudioBuffer = cast data.nativeData;
		// A range plays as the source's offset and length, which lime loops and streams within
		var ranged = options.rangeEnd > options.rangeStart;
		var source = ranged ? new AudioSource(buffer, Std.int(options.rangeStart * 1000), Std.int((options.rangeEnd - options.rangeStart) * 1000))
			: new AudioSource(buffer);
		source.loops = options.loops >= 0 ? options.loops : 0;
		var handle = new LimeAudioVoiceHandle(this, source, onComplete, options.startTime, ranged ? options.rangeStart : 0.0,
			ranged ? options.rangeEnd - options.rangeStart : 0.0);
		if (options.startTime > (ranged ? options.rangeStart : 0.0)) handle.position = options.startTime;
		handle.gain = options.gain;
		handle.loops = options.loops;
		handle.pitch = options.pitch;
		handle.setPan(options.pan);
		handle.setSpatial(options.spatial, options.x, options.y, options.z, options.referenceDistance, options.rolloffFactor, options.maxDistance);
		playSource(source);
		return handle;
	}

	public function createStream(sampleRate:Int, channels:Int, capacity:Int):AudioStreamHandle
	{
		#if (js && html5)
		return new WebAudioStreamHandle(sampleRate, channels, capacity);
		#elseif (lime_cffi && lime_openal)
		return new LimeAudioStreamHandle(sampleRate, channels, capacity);
		#else
		throw new gx.errors.StateError("Audio streams need OpenAL or Web Audio, and this build has neither.");
		#end
	}

	public function readFrames(data:AudioClipData, startFrame:Int, frameCount:Int, out:haxe.ds.Vector<Float>):Int
	{
		var buffer:AudioBuffer = data != null && Std.isOfType(data.nativeData, AudioBuffer) ? cast data.nativeData : null;
		#if (lime_cffi && lime_vorbis)
		// A streamed clip has no decoded data: its frames come from a reader of its own on the same file
		if (buffer != null && buffer.data == null && data.streaming)
		{
			var reader = streamReaders.get(data);
			if (reader == null && !streamReaders.exists(data))
			{
				reader = LimeStreamReader.open(resolveFilePath(data.sourcePath), buffer.channels);
				// Null too (not Ogg Vorbis, or no file), so it isn't tried again every call
				streamReaders.set(data, reader);
			}
			return reader != null ? reader.read(startFrame, frameCount, out) : 0;
		}
		#end
		#if (js && html5)
		if (data != null && data.samples != null) return readSamples(data.samples, startFrame, frameCount, out);
		#end
		if (buffer == null || buffer.data == null || buffer.channels <= 0) return 0;
		var bytes:lime.utils.UInt8Array = buffer.data;
		var channels = buffer.channels;
		var sampleBytes = buffer.bitsPerSample >> 3;
		if (sampleBytes != 1 && sampleBytes != 2 && sampleBytes != 4) return 0;
		var frameBytes = channels * sampleBytes;
		var available = Std.int(bytes.length / frameBytes) - startFrame;
		var frames = frameCount < available ? frameCount : available;
		if (frames <= 0) return 0;
		var limit = Std.int(out.length / channels);
		if (frames > limit) frames = limit;
		var offset = startFrame * frameBytes;
		var n = frames * channels;
		for (i in 0...n)
		{
			var o = offset + i * sampleBytes;
			out[i] = switch (sampleBytes)
			{
				// 8-bit PCM is unsigned, 16-bit signed little-endian, 32-bit IEEE float
				case 1:
					// As an `Int`: a byte is a `UInt`, which takes a sample below zero for a huge one
					var v:Int = bytes[o];
					(v - 128) / 128.0;
				case 2:
					var v:Int = bytes[o] | (bytes[o + 1] << 8);
					(v >= 32768 ? v - 65536 : v) / 32768.0;
				default: haxe.io.FPHelper.i32ToFloat(bytes[o] | (bytes[o + 1] << 8) | (bytes[o + 2] << 16) | (bytes[o + 3] << 24));
			}
		}
		return frames;
	}

	public function disposeClip(data:AudioClipData):Void
	{
		if (data != null)
		{
			var index = loadedClips.indexOf(data);
			if (index >= 0) loadedClips.splice(index, 1);
			#if (lime_cffi && lime_vorbis)
			var reader = streamReaders.get(data);
			if (reader != null) reader.dispose();
			streamReaders.remove(data);
			#end
		}
		var buffer:AudioBuffer = cast data.nativeData;
		#if (js && html5)
		data.samples = null;
		#end
		if (buffer == null) return;
		buffer.dispose();
	}

	public function prepareDeviceRecovery():Void
	{
		for (clip in loadedClips)
		{
			if (clip == null) continue;
			var buffer:AudioBuffer = cast clip.nativeData;
			LimeOpenALAudioTools.invalidateBufferHandle(buffer);
		}
	}

	public function streamClip(path:String, onComplete:AudioClipData->Void, onError:Dynamic->Void):Void
	{
		#if (sys && lime_cffi)
		// Lime streams from a file (SDL_sound, else libvorbis) and falls back to decoding it all. It opens files through
		// SDL, which reads one inside an Android package too, so a song there streams as one on disk does, where it was
		// decoded whole: tens of MB a song. An embedded asset has no file, and streams from its bytes below
		var resolvedPath = resolveFilePath(path);
		if (resolvedPath != null && (sys.FileSystem.exists(resolvedPath) || gx._internal.lime.assets.PackagedFiles.isPackaged(resolvedPath)))
		{
			var buffer = try AudioBuffer.fromFileStream(resolvedPath) catch (error:Dynamic)
			{
				onError(error);
				return;
			}
			if (buffer != null) onComplete(createClipData(buffer, path));
			else onError(new AssetError("Could not stream sound `" + path + "`."));
			return;
		}
		#end
		#if ((sys && lime_cffi) || (js && html5))
		// Lime streams an asset that is no file too: in a browser through an audio element, which holds no samples, and on
		// native from the bytes of an embedded one
		if (isManagedAudioAsset(path))
		{
			Assets.loadAudioBufferStream(path, false).onComplete(function(buffer)
			{
				if (buffer != null) onComplete(createClipData(buffer, path));
				else onError(new AssetError("Could not stream sound `" + path + "`."));
			}).onError(onError);
			return;
		}
		#end
		loadClip(path, onComplete, onError);
	}

	public function loadClip(path:String, onComplete:AudioClipData->Void, onError:Dynamic->Void):Void
	{
		#if (js && html5)
		loadHtml5Clip(path, onComplete, onError);
		return;
		#end

		#if sys
		if (isManagedAudioAsset(path))
		{
			Assets.loadAudioBuffer(path).onComplete(function(buffer)
			{
				if (buffer != null)
				{
					onComplete(createClipData(buffer, path));
					return;
				}

				loadClipFromResolvedFile(path, onComplete, onError);
			}).onError(function(_:Dynamic)
			{
				loadClipFromResolvedFile(path, onComplete, onError);
			});
			return;
		}

		loadClipFromResolvedFile(path, onComplete, onError);
		return;
		#else

		if (isManagedAudioAsset(path))
		{
			Assets.loadAudioBuffer(path).onComplete(function(buffer)
			{
				if (buffer != null) onComplete(createClipData(buffer, path));
				else onError(new AssetError("Could not load sound `" + path + "` from Lime assets."));
			}).onError(onError);
			return;
		}

		AudioBuffer.loadFromFile(path).onComplete(function(buffer)
		{
			if (buffer != null) onComplete(createClipData(buffer, path));
			else onError(new AssetError("Could not load sound `" + path + "`."));
		}).onError(onError);
		#end
	}

	#if sys
	private function loadClipFromResolvedFile(path:String, onComplete:AudioClipData->Void, onError:Dynamic->Void):Void
	{
		var resolvedPath = resolveFilePath(path);
		try
		{
			var buffered = AudioBuffer.fromFile(resolvedPath);
			if (buffered != null)
			{
				onComplete(createClipData(buffered, path));
				return;
			}

			var bytes = gx._internal.lime.assets.PackagedFiles.getBytes(resolvedPath);
			buffered = AudioBuffer.fromBytes(bytes);
			if (buffered != null)
			{
				onComplete(createClipData(buffered, path));
				return;
			}

			onError(new AssetError("Could not load sound `" + path + "`."));
			return;
		}
		catch (error:Dynamic)
		{
			onError(error);
			return;
		}
	}
	#end

	#if (js && html5)
	private function loadHtml5Clip(path:String, onComplete:AudioClipData->Void, onError:Dynamic->Void):Void
	{
		loadHtml5PlayableBuffer(path, function(buffer)
		{
			var howl:Howl = buffer.src;
			if (howl == null || howl.state() == "loaded")
			{
				onComplete(createClipData(buffer, path));
				return;
			}

			// An embedded sound is handed over while the browser still decodes it
			howl.once("load", function() onComplete(createClipData(buffer, path)));
			howl.once("loaderror", function(_:Dynamic, error:Dynamic) onError(error));
			if (howl.state() == "unloaded") howl.load();
		}, onError);
	}

	private function loadHtml5PlayableBuffer(path:String, onComplete:AudioBuffer->Void, onError:Dynamic->Void):Void
	{
		if (isManagedAudioAsset(path))
		{
			Assets.loadAudioBuffer(path).onComplete(function(buffer)
			{
				if (buffer != null) onComplete(buffer);
				else onError(new AssetError("Could not load sound `" + path + "` from Lime assets."));
			}).onError(onError);
			return;
		}

		AudioBuffer.loadFromFile(path).onComplete(function(buffer)
		{
			if (buffer != null) onComplete(buffer);
			else onError(new AssetError("Could not load sound `" + path + "`."));
		}).onError(onError);
	}

	/**
	 * Has Howler use the sound system it makes with the first sound. Unless that runs at 44,100 samples a second, as few
	 * do, it makes another at once, for a fault of Safari's on phones and tablets.
	 */
	private static function keepSoundSystem():Void
	{
		if (js.Syntax.typeof(Howler) == "undefined") return;
		var navigator = js.Browser.navigator;
		var touched = ~/iP(hone|od|ad)/.match(navigator.platform) || (navigator.platform == "MacIntel" && navigator.maxTouchPoints > 1);
		if (!touched) (cast Howler : Dynamic)._mobileUnloaded = true;
	}

	/**
	 * The samples `buffer` plays from, as the browser decoded them; null for one played through an audio element, which
	 * holds none. Howler keeps them to itself but for giving them to a sound that is to play, so it is asked to set up
	 * one that never does.
	 */
	private static function samplesOf(buffer:AudioBuffer):js.html.audio.AudioBuffer
	{
		var howl:Dynamic = buffer != null ? buffer.src : null;
		if (howl == null || howl._webAudio != true) return null;
		var node:Dynamic = Howler.ctx.createGain();
		howl._refreshBuffer({_node: node, _rate: 1});
		return node.bufferSource.buffer;
	}

	private static function readSamples(samples:js.html.audio.AudioBuffer, startFrame:Int, frameCount:Int, out:haxe.ds.Vector<Float>):Int
	{
		var channels = samples.numberOfChannels;
		var available = samples.length - startFrame;
		var frames = frameCount < available ? frameCount : available;
		var limit = Std.int(out.length / channels);
		if (frames > limit) frames = limit;
		if (frames <= 0) return 0;
		// Copied out a part at a time: to take a whole channel, the browser may make a copy of all of it
		if (channelSamples == null) channelSamples = new Float32Array(CHANNEL_SAMPLES);
		for (channel in 0...channels)
		{
			var index = channel;
			var frame = 0;
			while (frame < frames)
			{
				samples.copyFromChannel(channelSamples, channel, startFrame + frame);
				var count = frames - frame;
				if (count > CHANNEL_SAMPLES) count = CHANNEL_SAMPLES;
				for (i in 0...count)
				{
					// What was compressed can come out a little over
					var sample:Float = channelSamples[i];
					out[index] = sample > 1.0 ? 1.0 : (sample < -1.0 ? -1.0 : sample);
					index += channels;
				}
				frame += count;
			}
		}
		return frames;
	}
	#end

	public function setDistanceModel(value:AudioDistanceModel):Void
	{
		distanceModelValue = value != null ? value : AudioDistanceModel.INVERSE_CLAMPED;
		#if (lime_cffi && lime_openal)
		AL.distanceModel(resolveDistanceModel(distanceModelValue));
		#end
	}

	public function setDopplerFactor(value:Float):Void
	{
		#if (lime_cffi && lime_openal)
		AL.dopplerFactor(value);
		#end
	}

	public function setListener(listener:AudioListener):Void
	{
		if (listener == null) return;
		listenerX = listener.x;
		listenerY = listener.y;
		listenerZ = listener.z;

		#if (lime_cffi && lime_openal)
		AL.listener3f(AL.POSITION, listener.x, listener.y, listener.z);
		AL.listener3f(AL.VELOCITY, 0.0, 0.0, 0.0);
		AL.listenerfv(AL.ORIENTATION, [listener.forwardX, listener.forwardY, listener.forwardZ, listener.upX, listener.upY, listener.upZ]);
		#end
	}

	public function setSpeedOfSound(value:Float):Void
	{
		#if (lime_cffi && lime_openal)
		AL.speedOfSound(value);
		#end
	}

	/**
	 * Collects the sources this backend's voices play or resume while `start` runs and starts them with one
	 * `AudioSource.playTogether` (one alSourcePlayv: the same mixer update, sample-aligned) when the outermost call
	 * returns; a nested call adds to the outer one's list. Only this backend's voices are collected, not every Lime
	 * source. A voice paused, stopped or disposed inside `start` is left out. If `start` throws, what it played still
	 * starts, as it would have without `startTogether`, and the error is thrown on.
	 */
	public function startTogether(start:Void->Void):Void
	{
		togetherDepth++;
		if (togetherDepth == 1) together = [];
		var error:Dynamic = null, failed = false;
		try
		{
			start();
		}
		catch (e:Dynamic)
		{
			error = e;
			failed = true;
		}
		togetherDepth--;
		if (togetherDepth == 0)
		{
			var sources = together;
			together = null;
			if (sources.length > 0) AudioSource.playTogether(sources);
		}
		if (failed) throw error;
	}

	/** Plays `source` now, or with the rest when the outermost `startTogether` returns. */
	@:allow(gx._internal.lime.audio.LimeAudioVoiceHandle)
	private function playSource(source:AudioSource):Void
	{
		if (together == null) source.play();
		else if (together.indexOf(source) < 0) together.push(source);
	}

	/** Leaves `source` out of the sources waiting for `startTogether` to return, when it is one. */
	@:allow(gx._internal.lime.audio.LimeAudioVoiceHandle)
	private function cancelTogether(source:AudioSource):Void
	{
		if (together != null) together.remove(source);
	}

	@:allow(gx._internal.lime.audio.LimeAudioVoiceHandle)
	private function __restoreDistanceModel():Void
	{
		#if (lime_cffi && lime_openal)
		AL.distanceModel(resolveDistanceModel(distanceModelValue));
		#end
	}

	private function estimateLength(buffer:AudioBuffer):Float
	{
		if (buffer == null) return 0.0;

		if (buffer.data != null && buffer.sampleRate > 0 && buffer.channels > 0 && buffer.bitsPerSample > 0)
		{
			var sampleCount = (buffer.data.length * 8.0) / (buffer.channels * buffer.bitsPerSample);
			return sampleCount / buffer.sampleRate;
		}

		#if (js && html5)
		// Infinite while the browser can't tell, as for a file its server doesn't give the length of
		var milliseconds = buffer.duration;
		return Math.isFinite(milliseconds) ? milliseconds / 1000.0 : 0.0;
		#else
		var source = new AudioSource(buffer);
		var length = source.length;
		source.dispose();
		return length / 1000.0;
		#end
	}

	private function createClipData(buffer:AudioBuffer, path:String):AudioClipData
	{
		var streaming = buffer == null || buffer.data == null;
		#if (js && html5)
		var samples = samplesOf(buffer);
		if (samples != null)
		{
			buffer.bitsPerSample = 32;
			buffer.channels = samples.numberOfChannels;
			buffer.sampleRate = Std.int(samples.sampleRate);
			streaming = false;
		}
		#end
		var clip = new AudioClipData(buffer, estimateLength(buffer), buffer.sampleRate, buffer.channels, buffer.bitsPerSample, path, streaming);
		#if (js && html5)
		clip.samples = samples;
		#end
		loadedClips.push(clip);
		return clip;
	}

	private static function resolveDistanceModel(value:AudioDistanceModel):Int
	{
		#if !(lime_cffi && lime_openal)
		return 0;
		#else
		return switch (value)
		{
			case NONE: AL.NONE;
			case INVERSE: AL.INVERSE_DISTANCE;
			case INVERSE_CLAMPED: AL.INVERSE_DISTANCE_CLAMPED;
			case LINEAR: AL.LINEAR_DISTANCE;
			case LINEAR_CLAMPED: AL.LINEAR_DISTANCE_CLAMPED;
			case EXPONENT: AL.EXPONENT_DISTANCE;
			case EXPONENT_CLAMPED: AL.EXPONENT_DISTANCE_CLAMPED;
			default: AL.INVERSE_DISTANCE_CLAMPED;
		}
		#end
	}

	#if sys
	private static function resolveFilePath(path:String):String
	{
		if (path == null || path.length == 0) return path;

		var assetPath = getManagedAudioAssetPath(path);
		if (assetPath != null && assetPath.length > 0) return assetPath;
		if (Path.isAbsolute(path) || sys.FileSystem.exists(path)) return path;

		var programDirectory = Path.directory(Sys.programPath());
		var candidate = Path.join([programDirectory, path]);
		return sys.FileSystem.exists(candidate) ? candidate : path;
	}
	#end

	private static inline function isManagedAudioAsset(path:String):Bool
	{
		return getManagedAudioAssetType(path) != null;
	}

	private static inline function getManagedAudioAssetPath(path:String):String
	{
		return isManagedAudioAsset(path) ? Assets.getPath(path) : null;
	}

	private static function getManagedAudioAssetType(path:String):Null<AssetType>
	{
		if (path == null || path.length == 0) return null;
		if (Assets.exists(path, AssetType.SOUND)) return AssetType.SOUND;
		if (Assets.exists(path, AssetType.MUSIC)) return AssetType.MUSIC;
		return null;
	}
}
