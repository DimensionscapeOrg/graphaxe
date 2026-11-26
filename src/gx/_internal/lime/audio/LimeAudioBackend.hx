package gx._internal.lime.audio;

import haxe.io.Path;
#if (js && html5)
import haxe.io.Bytes;
#end
import lime.media.AudioBuffer;
import lime.media.AudioSource;
#if (js && html5)
import lime.media.WebAudioContext;
#end
#if (js && html5)
import lime.net.HTTPRequest;
import lime.utils.UInt8Array;
#end
import lime.utils.AssetType;
import lime.utils.Assets;
import gx.audio.AudioDistanceModel;
import gx.audio.AudioListener;
import gx.audio.PlaybackOptions;
import gx.audio._internal.AudioBackend;
import gx.audio._internal.AudioClipData;
import gx.audio._internal.AudioVoiceHandle;
import gx.audio._internal.RecoverableAudioBackend;
import gx.errors.AssetError;
#if (lime_cffi && lime_openal)
import lime.media.openal.AL;
#end

class LimeAudioBackend implements AudioBackend implements RecoverableAudioBackend
{
	public var listenerX(default, null):Float = 0.0;
	public var listenerY(default, null):Float = 0.0;
	public var listenerZ(default, null):Float = 0.0;

	#if (js && html5)
	private static var html5DecodeContext:WebAudioContext;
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

	public function new() {}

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
		if (buffer == null) return;
		buffer.dispose();
		#if (js && html5)
		// Lime's cache holds on to a disposed sound until it is loaded again, and on the web with its samples
		buffer.data = null;
		#end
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
		// Lime streams from a file (SDL_sound, else libvorbis) and falls back to decoding it all; an embedded asset has
		// no file to stream from, so it loads as usual
		var resolvedPath = resolveFilePath(path);
		if (resolvedPath != null && sys.FileSystem.exists(resolvedPath))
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
			if (buffer == null)
			{
				onError(new AssetError("Could not load sound `" + path + "`."));
				return;
			}

			loadHtml5Bytes(path, function(bytes)
			{
				decodeHtml5Pcm(path, bytes, function(decoded)
				{
					if (decoded != null)
					{
						populateHtml5BufferFromDecodedPcm(buffer, decoded);
					}
					onComplete(createClipData(buffer, path));
				}, function(_:Dynamic)
				{
					onComplete(createClipData(buffer, path));
				});
			}, function(_:Dynamic)
			{
				onComplete(createClipData(buffer, path));
			});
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

	private function loadHtml5Bytes(path:String, onComplete:Bytes->Void, onError:Dynamic->Void):Void
	{
		if (path != null && path.length > 0 && Assets.exists(path))
		{
			Assets.loadBytes(path).onComplete(function(bytes)
			{
				if (bytes != null && bytes.length > 0) onComplete(bytes);
				else onError(new AssetError("Could not load audio bytes `" + path + "` from Lime assets."));
			}).onError(onError);
			return;
		}

		new HTTPRequest<Bytes>().load(path).onComplete(function(bytes)
		{
			if (bytes != null && bytes.length > 0) onComplete(bytes);
			else onError(new AssetError("Could not load audio bytes `" + path + "`."));
		}).onError(onError);
	}

	private function decodeHtml5Pcm(path:String, bytes:Bytes, onComplete:Dynamic->Void, onError:Dynamic->Void):Void
	{
		if (bytes == null || bytes.length == 0)
		{
			onError(new AssetError("Could not decode empty audio bytes for `" + path + "`."));
			return;
		}

		var context = getHtml5DecodeContext();
		if (context == null)
		{
			onError(new AssetError("Could not create a Web Audio decode context for `" + path + "`."));
			return;
		}

		var copy = Bytes.alloc(bytes.length);
		copy.blit(0, bytes, 0, bytes.length);
		var sourceData:Dynamic = copy.getData();
		var arrayBuffer:Dynamic = untyped sourceData.buffer != null ? sourceData.buffer : sourceData;

		try
		{
			context.decodeAudioData(cast arrayBuffer, function(decoded)
			{
				onComplete(decoded);
			}, function(error)
			{
				onError(error);
			});
		}
		catch (error:Dynamic)
		{
			onError(error);
		}
	}

	private function populateHtml5BufferFromDecodedPcm(buffer:AudioBuffer, decoded:Dynamic):Void
	{
		if (buffer == null || decoded == null) return;

		var channelCount = Std.int(decoded.numberOfChannels);
		var sampleCount = Std.int(decoded.length);
		var sampleRate = Std.int(decoded.sampleRate);
		if (channelCount <= 0 || sampleCount <= 0 || sampleRate <= 0) return;

		var pcmBytes = Bytes.alloc(sampleCount * channelCount * 2);
		var pcm = UInt8Array.fromBytes(pcmBytes);
		var channels:Array<Dynamic> = [];
		for (channel in 0...channelCount)
		{
			channels.push(decoded.getChannelData(channel));
		}

		var writeIndex = 0;
		for (sampleIndex in 0...sampleCount)
		{
			for (channel in 0...channelCount)
			{
				var sample:Float = channels[channel][sampleIndex];
				if (sample < -1.0) sample = -1.0;
				else if (sample > 1.0) sample = 1.0;

				var value = sample < 0.0 ? Std.int(sample * 32768.0) : Std.int(sample * 32767.0);
				if (value < 0) value += 65536;

				pcm[writeIndex++] = value & 0xFF;
				pcm[writeIndex++] = (value >> 8) & 0xFF;
			}
		}

		buffer.bitsPerSample = 16;
		buffer.channels = channelCount;
		buffer.sampleRate = sampleRate;
		buffer.data = pcm;
	}

	private static function getHtml5DecodeContext():WebAudioContext
	{
		if (html5DecodeContext != null) return html5DecodeContext;
		try
		{
			html5DecodeContext = new WebAudioContext();
		}
		catch (_:Dynamic)
		{
			html5DecodeContext = null;
		}
		return html5DecodeContext;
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

		var source = new AudioSource(buffer);
		var length = source.length;
		source.dispose();
		return length / 1000.0;
	}

	private function createClipData(buffer:AudioBuffer, path:String):AudioClipData
	{
		var clip = new AudioClipData(buffer, estimateLength(buffer), buffer.sampleRate, buffer.channels, buffer.bitsPerSample, path,
			buffer == null || buffer.data == null);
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
