package gx.video;

import gx.audio.AudioEngine;
import gx.audio.SoundTransform;
import gx.errors.ArgumentError;
import gx.errors.NotSupportedError;
import gx.video._internal.NativeVideoBackend;
import gx.video._internal.NativeVideoFrameMode;
import gx.video._internal.NativeVideoSourceResolver;

#if cpp
import cpp.Pointer;
import cpp.UInt8;
#end
#if (cpp || hl)
import haxe.atomic.AtomicBool;
import haxe.io.Bytes;
import lime.media.openal.AL;
import lime.media.openal.ALBuffer;
import lime.media.openal.ALSource;
import lime.utils.UInt8Array;
import sys.thread.Lock;
import sys.thread.Thread;
#end

/**
 * Native video playback backend used by {@link gx.video.Video} on supported targets.
 *
 * This class exposes lower-level native playback control for apps that need to manage the
 * decoder separately from the display object. Most projects should prefer {@link Video}
 * unless they need to share or preconfigure a backend instance explicitly.
 */
@:allow(gx.video.Video)
@:allow(gx._internal.lime.rendering.GLRenderContext)
@:allow(gx._internal.lime.rendering.VulkanRenderContext)
class NativeVideo
{
	/** Returns `true` when the current target includes native video backend support. */
	public static inline final isSupported:Bool = #if ((cpp && (windows || mac || linux || ios || android)) || (hl && (windows || mac || linux))) true #else false #end;

	@:dox(hide)
	public static var AUDIO_BUFFER_COUNT:Int = 3;
	@:dox(hide)
	public static var AUDIO_BUFFER_SIZE:Int = 4096;
	@:dox(hide)
	public static var AV_HARD_RESYNC_MS:Int = 1000;
	@:dox(hide)
	public static var AV_RESYNC_COOLDOWN_MS:Int = 500;
	@:dox(hide)
	public static var AV_CATCHUP_MAX_FRAMES:Int = 8;
	@:dox(hide)
	public static var AUDIO_THREAD_STOP_WAIT_SECONDS:Float = 1.0;
	@:dox(hide)
	public static var AUDIO_CLOCK_RUNAWAY_GRACE_SECONDS:Float = 0.03;
	@:dox(hide)
	public static var AUDIO_CLOCK_RUNAWAY_MULTIPLIER:Float = 1.75;
	@:dox(hide)
	public static var AUDIO_CLOCK_BACKWARD_TOLERANCE_SECONDS:Float = 0.1;

	/** Current playback position in seconds. */
	public var currentTime(get, set):Float;
	/** Total duration in seconds when known, or `0` when unavailable. */
	public var duration(get, never):Float;
	/** Enables or disables hardware decoding when the backend supports it. */
	public var hardwareDecodingEnabled(get, set):Bool;
	/** Returns `true` while the native backend is actively playing. */
	public var isPlaying(get, never):Bool;
	/** Last internal auto-pause reason recorded by the backend, mainly for diagnostics. */
	public var lastAutoPauseReason(default, null):String;
	/** Sound transform applied to native audio playback. */
	public var soundTransform(get, set):SoundTransform;
	/** Original path or asset id passed to {@link load}. */
	public var source(default, null):String;
	/** Natural source height in pixels when known. */
	public var videoHeight(get, never):Int;
	/** Natural source width in pixels when known. */
	public var videoWidth(get, never):Int;
	private var resolvedSource:String;

	#if (cpp || hl)
	private var audioBitsPerSample:Int = 0;
	private var audioChannelFormat:Int = 0;
	private var audioChannels:Int = 0;
	private var audioClockPrimed:Bool = false;
	private var audioClockSampleStamp:Float = 0.0;
	private var audioClockSampleValue:Float = 0.0;
	private var audioFallbackBaseTime:Float = 0.0;
	private var audioFallbackDueToClockFailure:Bool = false;
	private var audioFallbackStartStamp:Float = 0.0;
	private var audioPlaybackEnded:Bool = false;
	private var audioSampleRate:Int = 0;
	private var audioPlaybackBaseTime:Float = 0.0;
	private var audioThread:Thread;
	private var audioThreadActive:AtomicBool;
	private var audioThreadAlive:AtomicBool;
	private var audioThreadShutdown:AtomicBool;
	private var audioThreadTransformDirty:AtomicBool;
	private var audioThreadFlushRequested:AtomicBool;
	private var audioThreadReleaseRequested:AtomicBool;
	private var audioThreadWake:Lock;
	private var currentTimeValue:Float = 0.0;
	private var durationMs:Int = 0;
	private var ended:Bool = false;
	private var frameDurationMS:Int = 0;
	private var frameRate:Float = 0.0;
	private var frameRefreshRequested:Bool = false;
	private var handle:Int = 0;
	private var hardwareDecodingEnabledValue:Bool = true;
	private var isPlayingValue:AtomicBool;
	private var lastResyncAtMS:Int = -1000000;
	private var sampleBuffer:Bytes;
	private var sampleBufferView:UInt8Array;
	private var rgbaFrameBuffer:Bytes;
	private var rgbaFrameView:UInt8Array;
	private var yFrameBuffer:Bytes;
	private var yFrameView:UInt8Array;
	private var uvFrameBuffer:Bytes;
	private var uvFrameView:UInt8Array;
	private var frameSerial:Int = 0;
	private var frameMode:NativeVideoFrameMode = NativeVideoFrameMode.GPU_SURFACE;
	private var lastVideoPositionMs:Int = -1;
	private var managedTextureIdY:Int = 0;
	private var managedTextureIdUV:Int = 0;
	private var managedTextureIdRGBA:Int = 0;
	private var secondsPerBuffer:Float = 0.0;
	private var soundTransformValue:SoundTransform;
	private var sourceContextGeneration:Int = -1;
	private var sourceTextureHeight:Int = 0;
	private var sourceTextureWidth:Int = 0;
	private var surfaceKindValue:Int = NativeVideoBackend.SURFACE_KIND_CPU_RGBA;
	private var alAudioBuffers:Array<ALBuffer>;
	private var alSource:ALSource;
	#if cpp
	private var sampleBufferPointer:Pointer<UInt8>;
	private var rgbaFramePointer:Pointer<UInt8>;
	private var yFramePointer:Pointer<UInt8>;
	private var uvFramePointer:Pointer<UInt8>;
	#end
	#else
	private var currentTimeValue:Float = 0.0;
	private var durationMs:Int = 0;
	private var hardwareDecodingEnabledValue:Bool = true;
	private var soundTransformValue:SoundTransform;
	private var sourceTextureHeight:Int = 0;
	private var sourceTextureWidth:Int = 0;
	#end

	/** Creates a new native video backend instance. */
	public function new()
	{
		soundTransformValue = new SoundTransform();
		lastAutoPauseReason = null;
		#if (cpp || hl)
		isPlayingValue = new AtomicBool(false);
		audioThreadActive = new AtomicBool(false);
		audioThreadAlive = new AtomicBool(false);
		audioThreadShutdown = new AtomicBool(false);
		audioThreadTransformDirty = new AtomicBool(false);
		audioThreadFlushRequested = new AtomicBool(false);
		audioThreadReleaseRequested = new AtomicBool(false);
		audioThreadWake = new Lock();
		#end
	}

	/** Releases the currently loaded source and any native decoder resources. */
	public function dispose():Void
	{
		unload(true);
	}

	/**
	 * Loads a native video source.
	 *
	 * @param path The path or asset id to load.
	 * @throws NotSupportedError When native video support is unavailable or the source cannot be decoded.
	 * @throws ArgumentError When `path` is empty.
	 */
	public function load(path:String):Void
	{
		if (!isSupported)
		{
			throw new NotSupportedError("NativeVideo is currently only supported on native desktop/mobile targets with a native backend.");
		}
		if (path == null || path == "")
		{
			throw new ArgumentError("NativeVideo path must not be empty.");
		}

		#if (cpp || hl)
		if (source != null || audioThread != null || alSource != null || sourceTextureWidth > 0 || sourceTextureHeight > 0)
		{
			unload(false);
		}
		lastAutoPauseReason = null;
		ensureBackendHandle();
		NativeVideoBackend.videoSetHardwareDecodingEnabled(handle, hardwareDecodingEnabledValue);
		var nativePath = NativeVideoSourceResolver.resolve(path);

		if (!NativeVideoBackend.videoLoad(handle, nativePath))
		{
			throw new NotSupportedError("Video not supported: " + path);
		}

		source = path;
		resolvedSource = nativePath;
		surfaceKindValue = NativeVideoBackend.videoGetSurfaceKind(handle);
		sourceTextureWidth = NativeVideoBackend.videoGetFrameWidth(handle);
		sourceTextureHeight = NativeVideoBackend.videoGetFrameHeight(handle);
		if (sourceTextureWidth <= 0 || sourceTextureHeight <= 0)
		{
			unload(false);
			throw new NotSupportedError("Video not supported: " + path);
		}
		loadMetaData();
		currentTimeValue = 0.0;
		ended = false;
		frameSerial = 0;
		lastVideoPositionMs = -1;
		frameRefreshRequested = true;
		sourceContextGeneration = -1;
		reapplyManagedTextureBindings();
		soundTransform = soundTransformValue;
		#end
	}

	/** Pauses playback without unloading the current source. */
	public function pause():Void
	{
		#if (cpp || hl)
		if (source == null || handle <= 0 || !isPlaying) return;
		setPlayingState(false, "pause()");
		requestAudioThreadWake();
		#end
	}

	/** Starts or resumes playback from the current position. */
	public function play():Void
	{
		#if (cpp || hl)
		if (source == null || handle <= 0) return;
		if (ended && currentTimeValue >= duration)
		{
			currentTime = 0.0;
		}
		resetPlaybackStopFlags();
		setPlayingState(true, "play()");
		if (canPlayAudio())
		{
			ensureAudioThread();
			requestAudioThreadWake();
		}
		#end
	}

	/** Stops playback while keeping the current source loaded. */
	public function stop():Void
	{
		#if (cpp || hl)
		if (source == null || handle <= 0) return;
		setPlayingState(false, "stop()");
		requestAudioThreadWake();
		#end
	}

	/**
	 * Drops and recreates the native OpenAL playback session for this video after a device/context reset.
	 *
	 * Returns `true` when the video had native audio resources to recover.
	 */
	public function recoverAudioDevice():Bool
	{
		#if (cpp || hl)
		if (source == null || handle <= 0 || !canPlayAudio()) return false;

		var resumePlaying = isPlaying;
		stopAudioPlaybackThread(true, false);
		lastAutoPauseReason = null;
		resetPlaybackStopFlags();

		if (resumePlaying)
		{
			requestAudioBufferRefresh();
			runAudioThread();
		}

		return true;
		#else
		return false;
		#end
	}

	/**
	 * Unloads the current source and optionally disposes the native backend handle.
	 *
	 * @param _dispose Set to `true` to shut down the backend handle completely.
	 */
	public function unload(_dispose:Bool = false):Void
	{
		stop();
		#if (cpp || hl)
		stopAudioPlaybackThread(true, _dispose);
		resetPlaybackStopFlags();

		if (handle > 0)
		{
			if (_dispose)
			{
				NativeVideoBackend.videoShutdown(handle);
				handle = 0;
			}
			else
			{
				NativeVideoBackend.videoUnload(handle);
			}
		}

		source = null;
		resolvedSource = null;
		currentTimeValue = 0.0;
		audioFallbackBaseTime = 0.0;
		audioFallbackStartStamp = 0.0;
		audioPlaybackEnded = false;
		audioPlaybackBaseTime = 0.0;
		audioFallbackDueToClockFailure = false;
		audioClockPrimed = false;
		audioClockSampleStamp = 0.0;
		audioClockSampleValue = 0.0;
		durationMs = 0;
		frameRate = 0.0;
		frameDurationMS = 0;
		audioChannels = 0;
		audioSampleRate = 0;
		audioBitsPerSample = 0;
		sampleBuffer = null;
		#if cpp
		sampleBufferPointer = null;
		#end
		sampleBufferView = null;
		alAudioBuffers = null;
		alSource = null;
		sourceTextureWidth = 0;
		sourceTextureHeight = 0;
		sourceContextGeneration = -1;
		rgbaFrameBuffer = null;
		#if cpp
		rgbaFramePointer = null;
		yFramePointer = null;
		uvFramePointer = null;
		#end
		rgbaFrameView = null;
		yFrameBuffer = null;
		yFrameView = null;
		uvFrameBuffer = null;
		uvFrameView = null;
		frameSerial = 0;
		lastVideoPositionMs = -1;
		frameRefreshRequested = false;
		frameMode = NativeVideoFrameMode.GPU_SURFACE;
		managedTextureIdY = 0;
		managedTextureIdUV = 0;
		managedTextureIdRGBA = 0;
		surfaceKindValue = NativeVideoBackend.SURFACE_KIND_CPU_RGBA;
		#else
		source = null;
		resolvedSource = null;
		currentTimeValue = 0.0;
		durationMs = 0;
		sourceTextureWidth = 0;
		sourceTextureHeight = 0;
		#end
	}

	private function __didReachEnd():Bool
	{
		#if (cpp || hl)
		return ended;
		#else
		return false;
		#end
	}

	private function __ensureContextGeneration(generation:Int):Void
	{
		#if (cpp || hl)
		if (source == null) return;
		if (sourceContextGeneration < 0)
		{
			sourceContextGeneration = generation;
			return;
		}
		if (sourceContextGeneration == generation) return;

		var sourcePath = source;
		var resumeTime = currentTimeValue;
		var resumePlaying = isPlaying;
		load(sourcePath);
		sourceContextGeneration = generation;
		if (resumeTime > 0.0) currentTime = resumeTime;
		if (resumePlaying) play();
		#end
	}

	private function __ensureFrameReadyForRender(generation:Int):Void
	{
		#if (cpp || hl)
		if (source == null || handle <= 0) return;
		__ensureContextGeneration(generation);
		if (source == null || handle <= 0) return;
		if (!frameRefreshRequested && frameSerial != 0) return;
		if (advanceFrame())
		{
			frameRefreshRequested = false;
		}
		#end
	}

	private function __getTextureIdY():Int
	{
		#if (cpp || hl)
		return handle > 0 ? NativeVideoBackend.getTextureIdY(handle) : 0;
		#else
		return 0;
		#end
	}

	private function __getTextureIdUV():Int
	{
		#if (cpp || hl)
		return handle > 0 ? NativeVideoBackend.getTextureIdUV(handle) : 0;
		#else
		return 0;
		#end
	}

	private function __getTextureIdRGBA():Int
	{
		#if (cpp || hl)
		return handle > 0 ? NativeVideoBackend.getTextureIdRGBA(handle) : 0;
		#else
		return 0;
		#end
	}

	private function __getSurfaceKind():Int
	{
		#if (cpp || hl)
		return surfaceKindValue;
		#else
		return NativeVideoBackend.SURFACE_KIND_CPU_RGBA;
		#end
	}

	private function __getFrameSerial():Int
	{
		#if (cpp || hl)
		return frameSerial;
		#else
		return 0;
		#end
	}

	private function __getRGBAFrameView():Dynamic
	{
		#if (cpp || hl)
		return rgbaFrameView;
		#else
		return null;
		#end
	}

	private function __getYFrameView():Dynamic
	{
		#if (cpp || hl)
		return yFrameView;
		#else
		return null;
		#end
	}

	private function __getUVFrameView():Dynamic
	{
		#if (cpp || hl)
		return uvFrameView;
		#else
		return null;
		#end
	}

	private function __setFrameMode(value:NativeVideoFrameMode):Void
	{
		#if (cpp || hl)
		if (value == null)
		{
			value = NativeVideoFrameMode.GPU_SURFACE;
		}

		if (frameMode == value) return;
		frameMode = value;
		if (frameMode.usesCpuConversion())
		{
			ensureRGBAFrameBuffer();
		}
		if (frameMode == NativeVideoFrameMode.CPU_YUV_UPLOAD)
		{
			ensureYUVFrameBuffers();
		}
		refreshFrameForFrameMode();
		#end
	}

	private function __bindManagedYUVTextures(textureY:Dynamic, textureUV:Dynamic):Void
	{
		#if (cpp || hl)
		var nextTextureIdY = extractManagedTextureId(textureY);
		var nextTextureIdUV = extractManagedTextureId(textureUV);
		if (managedTextureIdY == nextTextureIdY && managedTextureIdUV == nextTextureIdUV) return;

		managedTextureIdY = nextTextureIdY;
		managedTextureIdUV = nextTextureIdUV;
		if (handle > 0)
		{
			NativeVideoBackend.setTextureIdY(handle, managedTextureIdY);
			NativeVideoBackend.setTextureIdUV(handle, managedTextureIdUV);
		}
		#end
	}

	private function __bindManagedRGBATexture(texture:Dynamic):Void
	{
		#if (cpp || hl)
		var nextTextureId = extractManagedTextureId(texture);
		if (managedTextureIdRGBA == nextTextureId) return;

		managedTextureIdRGBA = nextTextureId;
		if (handle > 0)
		{
			NativeVideoBackend.setTextureIdRGBA(handle, managedTextureIdRGBA);
		}
		#end
	}

	private function __clearManagedTextureBindings():Void
	{
		#if (cpp || hl)
		managedTextureIdY = 0;
		managedTextureIdUV = 0;
		managedTextureIdRGBA = 0;
		if (handle > 0)
		{
			NativeVideoBackend.setTextureIdY(handle, 0);
			NativeVideoBackend.setTextureIdUV(handle, 0);
			NativeVideoBackend.setTextureIdRGBA(handle, 0);
		}
		#end
	}

	private inline function reapplyManagedTextureBindings():Void
	{
		#if (cpp || hl)
		if (handle <= 0) return;
		NativeVideoBackend.setTextureIdY(handle, managedTextureIdY);
		NativeVideoBackend.setTextureIdUV(handle, managedTextureIdUV);
		NativeVideoBackend.setTextureIdRGBA(handle, managedTextureIdRGBA);
		#end
	}

	private static inline function extractManagedTextureId(texture:Dynamic):Int
	{
		if (texture == null) return 0;
		return @:privateAccess texture.id;
	}

	private function __updatePlaybackFrame():Void
	{
		#if (cpp || hl)
		if (!isPlaying) return;

		var audioPos = -1;
		if (canPlayAudio() && !audioPlaybackEnded)
		{
			audioPos = Std.int(currentTimeValue * 1000.0);
		}
		else
		{
			if (audioPlaybackEnded)
			{
				currentTimeValue = getAudioFallbackTime();
				audioPos = Std.int(currentTimeValue * 1000.0);
			}
			else
			{
				audioPos = NativeVideoBackend.videoGetAudioPosition(handle);
				if (audioPos >= 0)
				{
					currentTimeValue = audioPos * 0.001;
				}
				else
				{
					audioPos = Std.int(currentTimeValue * 1000.0);
				}
			}
		}

		var trustBackendTime = shouldTrustBackendTimeDuringAudioFallback();
		var videoPos = NativeVideoBackend.videoGetVideoPosition(handle);
		if (trustBackendTime && videoPos >= 0)
		{
			var videoSeconds = videoPos * 0.001;
			if (videoSeconds > currentTimeValue)
			{
				currentTimeValue = videoSeconds;
				audioPos = videoPos;
			}
		}
		var diff = audioPos - videoPos;
		if (diff >= AV_HARD_RESYNC_MS)
		{
			if (audioPos - lastResyncAtMS >= AV_RESYNC_COOLDOWN_MS)
			{
				lastResyncAtMS = audioPos;
				skipTo(audioPos);
				advanceFrame();
			}
			return;
		}

		if (frameDurationMS > 0 && diff > frameDurationMS)
		{
			var catchupFrames = Std.int(diff / frameDurationMS);
			if (catchupFrames > AV_CATCHUP_MAX_FRAMES) catchupFrames = AV_CATCHUP_MAX_FRAMES;
			while (catchupFrames-- > 0)
			{
				if (!advanceFrame()) return;
			}
		}

		if (frameDurationMS > 0 && diff < -(frameDurationMS * 2))
		{
			return;
		}

		if (!advanceFrame()) return;

		if (audioPlaybackEnded)
		{
			if (trustBackendTime)
			{
				var nextVideoPosition = NativeVideoBackend.videoGetVideoPosition(handle);
				if (nextVideoPosition >= 0)
				{
					var nextVideoTime = nextVideoPosition * 0.001;
					if (nextVideoTime > currentTimeValue) currentTimeValue = nextVideoTime;
				}
			}
			if (isNearPlaybackEnd())
			{
				finishPlayback();
			}
		}
		#end
	}

	private function get_currentTime():Float
	{
		return currentTimeValue;
	}

	private function set_currentTime(value:Float):Float
	{
		#if (cpp || hl)
		var nextValue = value;
		if (nextValue < 0.0) nextValue = 0.0;
		var maxTime = duration;
		if (maxTime > 0.0 && nextValue > maxTime) nextValue = maxTime;
		if (handle > 0)
		{
			skipTo(Std.int(nextValue * 1000.0));
			frameRefreshRequested = true;
		}
		currentTimeValue = nextValue;
		ended = false;
		return nextValue;
		#else
		currentTimeValue = value;
		return value;
		#end
	}

	private function get_duration():Float
	{
		return durationMs * 0.001;
	}

	private function get_isPlaying():Bool
	{
		#if (cpp || hl)
		return isPlayingValue.load();
		#else
		return false;
		#end
	}

	private function get_soundTransform():SoundTransform
	{
		return soundTransformValue;
	}

	private function set_soundTransform(value:SoundTransform):SoundTransform
	{
		soundTransformValue = value != null ? value : new SoundTransform();
		#if (cpp || hl)
		audioThreadTransformDirty.store(true);
		requestAudioThreadWake();
		#end
		return soundTransformValue;
	}

	private function get_videoWidth():Int
	{
		return sourceTextureWidth;
	}

	private function get_videoHeight():Int
	{
		return sourceTextureHeight;
	}

	private function get_hardwareDecodingEnabled():Bool
	{
		return hardwareDecodingEnabledValue;
	}

	private function set_hardwareDecodingEnabled(value:Bool):Bool
	{
		hardwareDecodingEnabledValue = value;
		return value;
	}

	#if (cpp || hl)
	private inline function advanceFrame():Bool
	{
		if (handle <= 0)
		{
			markAutoPaused("video frame update failed (no handle)", true, duration);
			return false;
		}

		var frameReady = switch (frameMode)
		{
			case CPU_UPLOAD:
				ensureRGBAFrameBuffer();
				updateRGBAFrameBuffer();
			case CPU_YUV_UPLOAD:
				ensureYUVFrameBuffers();
				updateYUVFrameBuffers();
			case NATIVE_RGBA_TEXTURE:
				NativeVideoBackend.videoUpdateRGBATexture(handle);
			default:
				NativeVideoBackend.videoUpdateFrame(handle);
		};

		if (!frameReady)
		{
			if (isNearPlaybackEnd())
			{
				finishPlayback();
				return false;
			}
			markAutoPaused("video frame update failed", true, duration);
			return false;
		}

		var nextVideoPosition = NativeVideoBackend.videoGetVideoPosition(handle);
		if (frameSerial == 0 || (nextVideoPosition >= 0 && nextVideoPosition != lastVideoPositionMs))
		{
			frameSerial++;
		}
		if (nextVideoPosition >= 0)
		{
			lastVideoPositionMs = nextVideoPosition;
		}
		ended = false;
		return true;
	}

	private inline function canPlayAudio():Bool
	{
		return audioSampleRate > 0 && (audioChannels == 1 || audioChannels == 2) && audioBitsPerSample >= 16;
	}

	private function stopAudioPlaybackThread(forceWait:Bool = false, shutdown:Bool = false):Void
	{
		if (shutdown)
		{
			audioThreadShutdown.store(true);
		}
		audioThreadFlushRequested.store(false);
		audioThreadReleaseRequested.store(true);
		audioThreadTransformDirty.store(false);
		audioPlaybackEnded = false;
		requestAudioThreadWake();

		if (forceWait)
		{
			waitForAudioThreadToExit(AUDIO_THREAD_STOP_WAIT_SECONDS);
			waitForAudioResourceRelease(AUDIO_THREAD_STOP_WAIT_SECONDS);
			if (shutdown)
			{
				waitForAudioThreadShutdown(AUDIO_THREAD_STOP_WAIT_SECONDS);
				if (!audioThreadAlive.load())
				{
					audioThread = null;
				}
			}
		}
	}

	private function clearAudioBuffers():Bool
	{
		if (alSource == null || alAudioBuffers == null || alAudioBuffers.length == 0 || sampleBuffer == null) return false;

		var shouldResume = isPlaying;
		AL.sourceStop(alSource);
		AL.sourcei(alSource, AL.BUFFER, null);

		if (!prefillAudioBuffers())
		{
			return false;
		}

		applySoundTransformToSource();
		if (shouldResume && isPlaying)
		{
			AL.sourcePlay(alSource);
		}

		return AL.getSourcei(alSource, AL.BUFFERS_QUEUED) > 0;
	}

	private function createAudioBuffers():Void
	{
		alAudioBuffers = AL.genBuffers(AUDIO_BUFFER_COUNT);
	}

	private function ensureAudioSessionResources():Bool
	{
		if (alSource == null)
		{
			alSource = AL.createSource();
		}
		if (alSource == null)
		{
			return false;
		}

		if (alAudioBuffers == null || alAudioBuffers.length != AUDIO_BUFFER_COUNT)
		{
			AL.sourceStop(alSource);
			AL.sourcei(alSource, AL.BUFFER, null);
			if (alAudioBuffers != null)
			{
				for (buffer in alAudioBuffers)
				{
					if (buffer != null) AL.deleteBuffer(buffer);
				}
			}
			createAudioBuffers();
		}

		return alAudioBuffers != null && alAudioBuffers.length == AUDIO_BUFFER_COUNT;
	}

	private function disposeALResources():Void
	{
		var sourceValue = alSource;
		var buffers = alAudioBuffers;

		alSource = null;
		alAudioBuffers = null;

		if (sourceValue != null) AL.sourceStop(sourceValue);
		if (buffers != null)
		{
			for (buffer in buffers)
			{
				if (buffer != null) AL.deleteBuffer(buffer);
			}
		}
		if (sourceValue != null) AL.deleteSource(sourceValue);
	}

	private inline function releaseAudioResourcesIfRequested():Void
	{
		if (!audioThreadReleaseRequested.load()) return;
		audioThreadReleaseRequested.store(false);
		disposeALResources();
	}

	private inline function pauseAudioPlaybackSession():Void
	{
		updateCurrentTimeFromAudioSource();
		if (alSource == null) return;

		if (AL.getSourcei(alSource, AL.SOURCE_STATE) == AL.PLAYING)
		{
			AL.sourcePause(alSource);
		}
	}

	private inline function requestAudioThreadWake():Void
	{
		if (audioThreadWake != null)
		{
			audioThreadWake.release();
		}
	}

	private inline function requestAudioBufferRefresh():Void
	{
		audioPlaybackBaseTime = currentTimeValue;
		audioPlaybackEnded = false;
		audioFallbackDueToClockFailure = false;
		audioFallbackBaseTime = currentTimeValue;
		audioFallbackStartStamp = Sys.time();
		resetAudioClockMonitor();
		audioThreadFlushRequested.store(true);
		requestAudioThreadWake();
	}

	private inline function ensureAudioThread():Void
	{
		if (audioThread != null || audioThreadAlive.load()) return;
		audioThreadShutdown.store(false);
		audioThread = Thread.create(audioThreadMain);
	}

	private function audioThreadMain():Void
	{
		gx.telemetry.Profile.excludeCurrentThread();
		audioThreadAlive.store(true);
		try
		{
			while (!audioThreadShutdown.load())
			{
				while (!audioThreadShutdown.load() && (!isPlaying || !canPlayAudio() || audioPlaybackEnded || source == null || handle <= 0))
				{
					audioThreadActive.store(false);
					releaseAudioResourcesIfRequested();
					audioThreadWake.wait();
				}

				if (audioThreadShutdown.load()) break;
				if (!startAudioPlaybackSession())
				{
					continue;
				}

				audioThreadActive.store(true);
				try
				{
					while (!audioThreadShutdown.load() && isPlaying && source != null && handle > 0)
					{
						if (!processAudioPlaybackStep()) break;
						if (!isPlaying || audioThreadShutdown.load()) break;
						Sys.sleep(getAudioThreadSleepSeconds());
					}
				}
				catch (_:Dynamic) {}

				updateCurrentTimeFromAudioSource();
				releaseAudioResourcesIfRequested();
				if (!audioThreadShutdown.load() && source != null && handle > 0 && canPlayAudio() && !audioPlaybackEnded && lastAutoPauseReason == null)
				{
					pauseAudioPlaybackSession();
				}
				else
				{
					disposeALResources();
				}
				audioThreadActive.store(false);
			}
		}
		catch (_:Dynamic)
		{
		}

		disposeALResources();
		audioThreadActive.store(false);
		audioThreadAlive.store(false);
		audioThread = null;
	}

	private function startAudioPlaybackSession():Bool
	{
		var bytesPerSample = audioBitsPerSample >> 3;
		var bytesPerFrame = bytesPerSample * audioChannels;
		var framesPerBuffer = bytesPerFrame > 0 ? Std.int(AUDIO_BUFFER_SIZE / bytesPerFrame) : 0;
		secondsPerBuffer = (framesPerBuffer > 0 && audioSampleRate > 0) ? framesPerBuffer / audioSampleRate : 0.05;
		if (sampleBuffer == null || sampleBuffer.length != AUDIO_BUFFER_SIZE)
		{
			sampleBuffer = Bytes.alloc(AUDIO_BUFFER_SIZE);
			#if cpp
			sampleBufferPointer = Pointer.ofArray(sampleBuffer.getData());
			#end
			sampleBufferView = UInt8Array.fromBytes(sampleBuffer);
		}

		audioChannelFormat = switch (audioChannels)
		{
			case 1: AL.FORMAT_MONO16;
			case 2: AL.FORMAT_STEREO16;
			default: 0;
		}

		if (audioChannelFormat == 0)
		{
			disposeALResources();
			return false;
		}

		if (!ensureAudioSessionResources())
		{
			disposeALResources();
			return false;
		}

		if (audioThreadFlushRequested.load())
		{
			audioThreadFlushRequested.store(false);
			if (!clearAudioBuffers())
			{
				if (audioPlaybackEnded)
				{
					return false;
				}
				markAutoPaused("audio refill failed", true, duration);
				return false;
			}
		}
		else if (AL.getSourcei(alSource, AL.BUFFERS_QUEUED) <= 0)
		{
			audioPlaybackBaseTime = currentTimeValue;
			audioPlaybackEnded = false;
			audioFallbackDueToClockFailure = false;
			audioFallbackBaseTime = currentTimeValue;
			audioFallbackStartStamp = Sys.time();
			resetAudioClockMonitor();
			if (!prefillAudioBuffers())
			{
				if (audioPlaybackEnded)
				{
					return false;
				}
				markAutoPaused("audio refill failed", true, duration);
				return false;
			}
		}

		applySoundTransformToSource();
		if (AL.getSourcei(alSource, AL.BUFFERS_QUEUED) <= 0)
		{
			if (audioPlaybackEnded)
			{
				return false;
			}
			disposeALResources();
			return false;
		}

		AL.sourcePlay(alSource);
		if (!updateCurrentTimeFromAudioSource() && audioFallbackDueToClockFailure)
		{
			return false;
		}
		return true;
	}

	private function processAudioPlaybackStep():Bool
	{
		if (audioThreadTransformDirty.load())
		{
			audioThreadTransformDirty.store(false);
			applySoundTransformToSource();
		}

		if (audioThreadFlushRequested.load())
		{
			audioThreadFlushRequested.store(false);
			if (!clearAudioBuffers())
			{
				if (!audioPlaybackEnded)
				{
					markAutoPaused("audio refill failed", true, duration);
				}
				return false;
			}
		}

		var state = AL.getSourcei(alSource, AL.SOURCE_STATE);
		var processed = AL.getSourcei(alSource, AL.BUFFERS_PROCESSED);
		if (processed > 0)
		{
			audioPlaybackBaseTime += processed * secondsPerBuffer;
		}

		for (_ in 0...processed)
		{
			var buffer = AL.sourceUnqueueBuffer(alSource);
			var index = alAudioBuffers.indexOf(buffer);
			if (index >= 0)
			{
				if (fillBuffer(index))
				{
					AL.sourceQueueBuffer(alSource, buffer);
				}
				else
				{
					if (!audioPlaybackEnded)
					{
						markAutoPaused("audio refill failed", true, duration);
					}
					break;
				}
			}
		}

		if (!isPlaying) return false;

		var queued = AL.getSourcei(alSource, AL.BUFFERS_QUEUED);
		if (audioPlaybackEnded && queued <= 0)
		{
			updateCurrentTimeFromAudioSource();
			return false;
		}

		if (state != AL.PLAYING && queued > 0)
		{
			AL.sourcePlay(alSource);
		}

		if (!updateCurrentTimeFromAudioSource() && audioFallbackDueToClockFailure)
		{
			return false;
		}
		return true;
	}

	private inline function applySoundTransformToSource():Void
	{
		if (alSource == null) return;
		AL.sourcef(alSource, AL.GAIN, soundTransformValue.volume);
		AL.source3f(alSource, AL.POSITION, soundTransformValue.pan, 0.0, 0.0);
	}

	private inline function updateCurrentTimeFromAudioSource():Bool
	{
		if (alSource == null) return false;

		var timeValue = audioPlaybackBaseTime + AL.getSourcef(alSource, AL.SEC_OFFSET);
		if (timeValue < 0.0) timeValue = 0.0;
		var maxTime = duration;
		if (maxTime > 0.0 && timeValue > maxTime) timeValue = maxTime;

		if (!acceptAudioClockSample(timeValue))
		{
			beginAudioClockFailureFallback();
			return false;
		}

		currentTimeValue = timeValue;
		return true;
	}

	private inline function getAudioFallbackTime():Float
	{
		var timeValue = audioFallbackBaseTime + (Sys.time() - audioFallbackStartStamp);
		var maxTime = duration;
		if (maxTime > 0.0 && timeValue > maxTime) timeValue = maxTime;
		return timeValue;
	}

	private inline function getPlaybackEndTolerance():Float
	{
		var tolerance = 0.15;
		if (secondsPerBuffer > tolerance) tolerance = secondsPerBuffer;
		if (frameDurationMS > 0)
		{
			var frameTolerance = (frameDurationMS * 4) * 0.001;
			if (frameTolerance > tolerance) tolerance = frameTolerance;
		}
		return tolerance;
	}

	private function isNearPlaybackEnd():Bool
	{
		var maxTime = duration;
		if (maxTime <= 0.0) return false;

		var reference = currentTimeValue;
		if (audioPlaybackEnded)
		{
			var fallbackTime = getAudioFallbackTime();
			if (fallbackTime > reference) reference = fallbackTime;
		}

		if (shouldTrustBackendTimeDuringAudioFallback())
		{
			var videoPos = NativeVideoBackend.videoGetVideoPosition(handle);
			if (videoPos >= 0)
			{
				var videoTime = videoPos * 0.001;
				if (videoTime > reference) reference = videoTime;
			}

			var audioPos = NativeVideoBackend.videoGetAudioPosition(handle);
			if (audioPos >= 0)
			{
				var audioTime = audioPos * 0.001;
				if (audioTime > reference) reference = audioTime;
			}
		}

		return reference >= maxTime - getPlaybackEndTolerance();
	}

	private function beginAudioEndFallback():Void
	{
		lastAutoPauseReason = null;
		beginAudioFallback(false);
	}

	private inline function finishPlayback():Void
	{
		var maxTime = duration;
		if (maxTime > 0.0)
		{
			currentTimeValue = maxTime;
		}
		ended = true;
		lastAutoPauseReason = null;
		audioPlaybackEnded = false;
		setPlayingState(false, "complete()");
	}

	private inline function getAudioThreadSleepSeconds():Float
	{
		var interval = secondsPerBuffer * 0.25;
		if (interval < 0.005) interval = 0.005;
		if (interval > 0.02) interval = 0.02;
		return interval;
	}

	private inline function ensureBackendHandle():Void
	{
		if (handle > 0) return;
		handle = NativeVideoBackend.videoCreate();
		if (handle <= 0)
		{
			throw new NotSupportedError("Could not initialize the native video backend.");
		}
	}

	private function fillBuffer(index:Int):Bool
	{
		var buffer = alAudioBuffers[index];
		var bytesAvailable = readAudioSamples();
		if (bytesAvailable <= 0)
		{
			if (isNearPlaybackEnd())
			{
				beginAudioEndFallback();
			}
			else
			{
				lastAutoPauseReason = "audio refill failed";
			}
			return false;
		}

		AL.bufferData(buffer, audioChannelFormat, sampleBufferView, bytesAvailable, audioSampleRate);
		return true;
	}

	private function ensureRGBAFrameBuffer():Void
	{
		var width = sourceTextureWidth > 0 ? sourceTextureWidth : videoWidth;
		var height = sourceTextureHeight > 0 ? sourceTextureHeight : videoHeight;
		if (width <= 0 || height <= 0) return;

		var requiredLength = width * height * 4;
		if (rgbaFrameBuffer == null || rgbaFrameBuffer.length != requiredLength)
		{
			rgbaFrameBuffer = Bytes.alloc(requiredLength);
			#if cpp
			rgbaFramePointer = Pointer.ofArray(rgbaFrameBuffer.getData());
			#end
			rgbaFrameView = UInt8Array.fromBytes(rgbaFrameBuffer);
		}
	}

	private function ensureYUVFrameBuffers():Void
	{
		var width = sourceTextureWidth > 0 ? sourceTextureWidth : videoWidth;
		var height = sourceTextureHeight > 0 ? sourceTextureHeight : videoHeight;
		if (width <= 0 || height <= 0) return;

		var requiredYLength = width * height;
		var requiredUVLength = width * Std.int(height / 2);
		if (yFrameBuffer == null || yFrameBuffer.length != requiredYLength)
		{
			yFrameBuffer = Bytes.alloc(requiredYLength);
			#if cpp
			yFramePointer = Pointer.ofArray(yFrameBuffer.getData());
			#end
			yFrameView = UInt8Array.fromBytes(yFrameBuffer);
		}
		if (uvFrameBuffer == null || uvFrameBuffer.length != requiredUVLength)
		{
			uvFrameBuffer = Bytes.alloc(requiredUVLength);
			#if cpp
			uvFramePointer = Pointer.ofArray(uvFrameBuffer.getData());
			#end
			uvFrameView = UInt8Array.fromBytes(uvFrameBuffer);
		}
	}

	private function refreshFrameForFrameMode():Void
	{
		if (handle <= 0 || source == null) return;

		var resumeTime = Std.int(currentTimeValue * 1000.0);
		lastVideoPositionMs = -1;
		NativeVideoBackend.videoFramesSeekTo(handle, resumeTime);
		if (canPlayAudio())
		{
			requestAudioBufferRefresh();
		}
		frameRefreshRequested = true;
	}

	private function loadMetaData():Void
	{
		audioSampleRate = NativeVideoBackend.videoGetAudioSampleRate(handle);
		frameRate = NativeVideoBackend.videoGetFrameRate(handle);
		frameDurationMS = frameRate > 0.0 ? Std.int((1.0 / frameRate) * 1000.0) : 0;
		audioChannels = NativeVideoBackend.videoGetAudioChannelCount(handle);
		durationMs = NativeVideoBackend.videoGetDuration(handle);
		audioBitsPerSample = NativeVideoBackend.videoGetAudioBitsPerSample(handle);
		lastResyncAtMS = -1000000;
	}

	private function prefillAudioBuffers():Bool
	{
		if (alAudioBuffers == null) return false;
		var queuedCount = 0;
		for (index in 0...alAudioBuffers.length)
		{
			if (!fillBuffer(index)) break;
			AL.sourceQueueBuffer(alSource, alAudioBuffers[index]);
			queuedCount++;
		}
		return queuedCount > 0;
	}

	private function runAudioThread():Void
	{
		ensureAudioThread();
		requestAudioThreadWake();
	}

	private function skipTo(timeMs:Int):Void
	{
		if (handle <= 0) return;
		lastVideoPositionMs = -1;
		NativeVideoBackend.videoFramesSeekTo(handle, timeMs);
		currentTimeValue = timeMs * 0.001;
		audioPlaybackBaseTime = currentTimeValue;
		requestAudioBufferRefresh();
	}

	private function waitForAudioThreadToExit(timeoutSeconds:Float = 1.0):Void
	{
		var timeoutAt = Sys.time() + timeoutSeconds;
		while (audioThreadActive.load() && Sys.time() < timeoutAt)
		{
			Sys.sleep(0.005);
		}
	}

	private function waitForAudioThreadShutdown(timeoutSeconds:Float = 1.0):Void
	{
		var timeoutAt = Sys.time() + timeoutSeconds;
		while (audioThreadAlive.load() && Sys.time() < timeoutAt)
		{
			Sys.sleep(0.005);
		}
	}

	private function waitForAudioResourceRelease(timeoutSeconds:Float = 1.0):Void
	{
		var timeoutAt = Sys.time() + timeoutSeconds;
		while (audioThreadReleaseRequested.load() && audioThreadAlive.load() && Sys.time() < timeoutAt)
		{
			Sys.sleep(0.005);
		}

		if (audioThreadReleaseRequested.load() && !audioThreadAlive.load())
		{
			audioThreadReleaseRequested.store(false);
			disposeALResources();
		}
	}

	private function setPlayingState(value:Bool, ?_reason:String):Void
	{
		isPlayingValue.store(value);
	}

	private inline function readAudioSamples():Int
	{
		#if cpp
		return NativeVideoBackend.videoGetAudioSamples(handle, sampleBufferPointer, sampleBuffer.length);
		#elseif hl
		return NativeVideoBackend.videoGetAudioSamples(handle, sampleBuffer, sampleBuffer.length);
		#else
		return -1;
		#end
	}

	private inline function updateRGBAFrameBuffer():Bool
	{
		#if cpp
		return NativeVideoBackend.videoUpdateRGBAFrame(handle, rgbaFramePointer, rgbaFrameBuffer.length);
		#elseif hl
		return NativeVideoBackend.videoUpdateRGBAFrame(handle, rgbaFrameBuffer, rgbaFrameBuffer.length);
		#else
		return false;
		#end
	}

	private inline function updateYUVFrameBuffers():Bool
	{
		if (yFrameBuffer == null || uvFrameBuffer == null) return false;
		#if cpp
		return NativeVideoBackend.videoUpdateYUVFrame(handle, yFramePointer, yFrameBuffer.length, uvFramePointer, uvFrameBuffer.length);
		#elseif hl
		return NativeVideoBackend.videoUpdateYUVFrame(handle, yFrameBuffer, yFrameBuffer.length, uvFrameBuffer, uvFrameBuffer.length);
		#else
		return false;
		#end
	}

	private inline function resetPlaybackStopFlags():Void
	{
		ended = false;
		lastAutoPauseReason = null;
		audioPlaybackEnded = false;
		audioFallbackDueToClockFailure = false;
		audioFallbackBaseTime = currentTimeValue;
		audioFallbackStartStamp = Sys.time();
		resetAudioClockMonitor();
	}

	private inline function markAutoPaused(reason:String, markEnded:Bool, timeValue:Float):Void
	{
		lastAutoPauseReason = reason;
		ended = markEnded;
		currentTimeValue = timeValue;
		if (reason == "audio refill failed")
		{
			AudioEngine.requestAutoRecovery(null, this);
		}
		setPlayingState(false, "markAutoPaused(" + reason + ")");
	}

	private inline function resetAudioClockMonitor():Void
	{
		audioClockPrimed = false;
		audioClockSampleStamp = 0.0;
		audioClockSampleValue = currentTimeValue;
	}

	private inline function shouldTrustBackendTimeDuringAudioFallback():Bool
	{
		return audioPlaybackEnded && !audioFallbackDueToClockFailure;
	}

	private inline function acceptAudioClockSample(timeValue:Float):Bool
	{
		var now = Sys.time();
		if (!audioClockPrimed)
		{
			audioClockPrimed = true;
			audioClockSampleStamp = now;
			audioClockSampleValue = timeValue;
			return true;
		}

		var wallDelta = now - audioClockSampleStamp;
		if (wallDelta < 0.0)
		{
			audioClockSampleStamp = now;
			audioClockSampleValue = timeValue;
			return true;
		}

		var clockDelta = timeValue - audioClockSampleValue;
		var maxForwardDelta = wallDelta + AUDIO_CLOCK_RUNAWAY_GRACE_SECONDS;
		var scaledForwardDelta = wallDelta * AUDIO_CLOCK_RUNAWAY_MULTIPLIER;
		if (scaledForwardDelta > maxForwardDelta) maxForwardDelta = scaledForwardDelta;
		var bufferedGrace = secondsPerBuffer * 2.0;
		if (bufferedGrace > maxForwardDelta) maxForwardDelta = bufferedGrace;

		if (clockDelta < -AUDIO_CLOCK_BACKWARD_TOLERANCE_SECONDS || clockDelta > maxForwardDelta)
		{
			return false;
		}

		audioClockSampleStamp = now;
		audioClockSampleValue = timeValue;
		return true;
	}

	private inline function beginAudioFallback(dueToClockFailure:Bool, includeBackendAudioPosition:Bool = true):Void
	{
		audioPlaybackEnded = true;
		audioFallbackDueToClockFailure = dueToClockFailure;
		audioFallbackBaseTime = currentTimeValue;

		var videoPos = NativeVideoBackend.videoGetVideoPosition(handle);
		if (videoPos >= 0)
		{
			var videoTime = videoPos * 0.001;
			if (videoTime > audioFallbackBaseTime) audioFallbackBaseTime = videoTime;
		}

		if (includeBackendAudioPosition)
		{
			var audioPos = NativeVideoBackend.videoGetAudioPosition(handle);
			if (audioPos >= 0)
			{
				var audioTime = audioPos * 0.001;
				if (audioTime > audioFallbackBaseTime) audioFallbackBaseTime = audioTime;
			}
		}

		var maxTime = duration;
		if (maxTime > 0.0 && audioFallbackBaseTime > maxTime)
		{
			audioFallbackBaseTime = maxTime;
		}
		audioFallbackStartStamp = Sys.time();
		resetAudioClockMonitor();
	}

	private inline function beginAudioClockFailureFallback():Void
	{
		lastAutoPauseReason = null;
		beginAudioFallback(true, false);
		AudioEngine.requestAutoRecovery(null, this);
	}

	#end
}
