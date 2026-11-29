package gx.audio;

import haxe.MainLoop;
import haxe.Timer;
import gx.audio._internal.AudioBackend;
import gx.audio._internal.AudioStreamHandle;
import gx.audio._internal.RecoverableAudioBackend;
import gx.audio._internal.StreamingAudioBackend;
import gx.errors.StateError;
import gx._internal.lime.audio.LimeAudioBackend;
import gx._internal.lime.audio.LimeOpenALAudioTools;
import gx.video.NativeVideo;

/**
 * Main audio entry point for loading sounds and managing playback.
 */
class AudioEngine
{
	/** Lazily created shared audio engine. */
	public static var shared(get, never):AudioEngine;
	/** Returns `true` when Graphaxe can attempt an in-process native audio device/context reset. */
	public static var supportsDeviceRecovery(get, never):Bool;
	/** Enables automatic queued device recovery when native audio operations detect likely device loss. */
	public static var autoRecoverOnDeviceLoss:Bool = true;
	/** Minimum delay between automatic recovery attempts, in seconds. */
	public static var autoRecoveryCooldownSeconds:Float = 2.0;

	/** Distance attenuation model used for spatial voices. */
	public var distanceModel(get, set):AudioDistanceModel;
	/** Doppler factor used for spatial pitch shifting. */
	public var dopplerFactor(get, set):Float;
	/** Global listener used for spatial playback. */
	public var listener(default, null):AudioListener;
	/** Root mixer group. */
	public var master(default, null):AudioGroup;
	/** Default mixer group for music playback. */
	public var music(default, null):AudioGroup;
	/** Convenience alias for `master.muted`. */
	public var muted(get, set):Bool;
	/** Default mixer group for sound effects playback. */
	public var soundEffects(default, null):AudioGroup;
	/** Speed of sound used by spatial calculations. */
	public var speedOfSound(get, set):Float;
	/** Number of currently active voices. */
	public var voiceCount(get, never):Int;
	/** Convenience alias for `master.volume`. */
	public var volume(get, set):Float;

	@:allow(gx.audio.Sound)
	private var backend:AudioBackend;

	private static var sharedValue:AudioEngine;
	private static var liveEngines:Array<AudioEngine> = [];
	private static var pendingRecoveryEngines:Array<AudioEngine> = [];
	private static var pendingRecoveryVideos:Array<NativeVideo> = [];
	private static var recoveryQueued:Bool = false;
	private static var recoveryInProgress:Bool = false;
	private static var lastAutoRecoveryAt:Float = Math.NEGATIVE_INFINITY;
	private var activeVoices:Array<AudioVoice> = [];
	private var activeStreams:Array<AudioStream> = [];
	@:allow(gx.audio.AudioStream)
	private var disposed:Bool = false;
	private var distanceModelValue:AudioDistanceModel = AudioDistanceModel.INVERSE_CLAMPED;
	private var dopplerFactorValue:Float = 1.0;
	private var speedOfSoundValue:Float = 343.3;

	/**
	 * Creates a new audio engine.
	 *
	 * @param backend Optional backend override. When omitted, the default Lime backend is used.
	 */
	public function new(?backend:AudioBackend)
	{
		this.backend = backend != null ? backend : new LimeAudioBackend();
		if (liveEngines.indexOf(this) < 0) liveEngines.push(this);
		listener = new AudioListener(this);
		master = new AudioGroup(this, "master", null);
		music = new AudioGroup(this, "music", master);
		soundEffects = new AudioGroup(this, "sfx", master);
		this.backend.setListener(listener);
		this.backend.setDistanceModel(distanceModelValue);
		this.backend.setDopplerFactor(dopplerFactorValue);
		this.backend.setSpeedOfSound(speedOfSoundValue);
	}

	/**
	 * Creates a named mixer group.
	 *
	 * @param name Group name for debugging and organization.
	 * @param parent Optional parent group. Defaults to `master`.
	 * @return The created group.
	 */
	public function createGroup(name:String, ?parent:AudioGroup):AudioGroup
	{
		return new AudioGroup(this, name, parent != null ? parent : master);
	}

	/** Stops all voices and disposes the engine. */
	public function dispose():Void
	{
		if (disposed) return;
		disposed = true;
		while (pendingRecoveryEngines.remove(this)) {}
		stopAll();
		activeVoices = [];
		for (stream in activeStreams.copy()) stream.dispose();
		activeStreams = [];
		var liveIndex = liveEngines.indexOf(this);
		if (liveIndex >= 0) liveEngines.splice(liveIndex, 1);
	}

	/**
	 * Loads a sound asynchronously.
	 *
	 * @param path Source path understood by the backend.
	 * @param onComplete Called with the loaded sound.
	 * @param onError Optional error callback.
	 */
	public function load(path:String, onComplete:Sound->Void, ?onError:Dynamic->Void):Void
	{
		if (disposed)
		{
			if (onError != null) onError("AudioEngine has been disposed");
			return;
		}

		backend.loadClip(path, function(data)
		{
			if (onComplete != null) onComplete(new Sound(this, backend, data));
		}, onError != null ? onError : function(_:Dynamic) {});
	}

	/**
	 * Loads a sound for streamed playback: it is decoded a little at a time while it plays instead of all at once, so
	 * a long track (music, a song) costs a few buffers of memory rather than its whole decoded length. Each voice reads
	 * the file on its own. Short effects that play often are better loaded fully with `load()`. Where the backend
	 * cannot stream the file it is loaded fully, and `Sound.streaming` is `false`.
	 *
	 * In a browser a streamed sound plays through an audio element as it downloads. It has no pan or position, loops
	 * with a short gap, and starts in turn rather than on one sample with others; its samples cannot be read
	 * (`Sound.readFrames`); and its `length` is 0 where the server doesn't tell how long the file is.
	 */
	public function stream(path:String, onComplete:Sound->Void, ?onError:Dynamic->Void):Void
	{
		if (disposed)
		{
			if (onError != null) onError("AudioEngine has been disposed");
			return;
		}

		backend.streamClip(path, function(data)
		{
			if (onComplete != null) onComplete(new Sound(this, backend, data));
		}, onError != null ? onError : function(_:Dynamic) {});
	}

	/** Alias for `load()`. */
	public function loadSound(path:String, onComplete:Sound->Void, ?onError:Dynamic->Void):Void
	{
		load(path, onComplete, onError);
	}

	/**
	 * Every engine created and not yet disposed: each runtime's, the shared one and any an app made itself. The array
	 * is a copy.
	 */
	public static function getEngines():Array<AudioEngine>
	{
		return liveEngines.copy();
	}

	/**
	 * The voices this engine is playing or holding paused, in no particular order: for tools and debug overlays that
	 * list what is sounding. A voice leaves the list when it stops or completes. The array is a copy, so changing it
	 * changes nothing.
	 */
	public function getVoices():Array<AudioVoice>
	{
		return activeVoices.copy();
	}

	/**
	 * The streams made on this engine and not yet disposed, playing or not. The array is a copy, so changing it changes
	 * nothing.
	 */
	public function getStreams():Array<AudioStream>
	{
		return activeStreams.copy();
	}

	/** Plays a sound through the `soundEffects` group. */
	public function playEffect(sound:Sound, ?options:PlaybackOptions):AudioVoice
	{
		return playInternal(sound, options, soundEffects);
	}

	/** Plays a sound through the `music` group. */
	public function playMusic(sound:Sound, ?options:PlaybackOptions):AudioVoice
	{
		return playInternal(sound, options, music);
	}

	/** Pauses all active voices and playing streams, optionally filtered to a mixer group subtree. */
	public function pauseAll(?group:AudioGroup):Void
	{
		for (voice in activeVoices)
		{
			if (group == null || isGroupDescendantOf(voice.group, group)) voice.pause();
		}
		for (stream in activeStreams.copy())
		{
			if (group == null || isGroupDescendantOf(stream.group, group)) stream.pause();
		}
	}

	/**
	 * Runs `start`, and every voice it plays or resumes starts in the same audio update, so they begin together to the
	 * sample (a song's instrumental and vocal tracks). Without it each start lands in whichever update it happens to
	 * reach, a mixer period (10-20 ms) apart. Backends that can't start voices together start them as `start` plays them.
	 */
	public function startTogether(start:Void->Void):Void
	{
		backend.startTogether(start);
	}

	/** Plays a sound through its resolved group or the engine default. */
	public function play(sound:Sound, ?options:PlaybackOptions):AudioVoice
	{
		return playInternal(sound, options, null);
	}

	/** Resumes all paused voices and paused streams, optionally filtered to a mixer group subtree. */
	public function resumeAll(?group:AudioGroup):Void
	{
		for (voice in activeVoices)
		{
			if (group == null || isGroupDescendantOf(voice.group, group)) voice.resume();
		}
		for (stream in activeStreams.copy())
		{
			if (group == null || isGroupDescendantOf(stream.group, group)) stream.__resumeIfPaused();
		}
	}

	/** Stops all active voices and streams (a stream drops what it has queued), optionally filtered to a mixer group subtree. */
	public function stopAll(?group:AudioGroup):Void
	{
		var index = activeVoices.length - 1;
		while (index >= 0)
		{
			var voice = activeVoices[index];
			if (group == null || isGroupDescendantOf(voice.group, group)) voice.stop();
			index--;
		}
		for (stream in activeStreams.copy())
		{
			if (group == null || isGroupDescendantOf(stream.group, group)) stream.stop();
		}
	}

	function get_distanceModel():AudioDistanceModel
	{
		return distanceModelValue;
	}

	function set_distanceModel(value:AudioDistanceModel):AudioDistanceModel
	{
		distanceModelValue = value != null ? value : AudioDistanceModel.INVERSE_CLAMPED;
		backend.setDistanceModel(distanceModelValue);
		return distanceModelValue;
	}

	function get_dopplerFactor():Float
	{
		return dopplerFactorValue;
	}

	function set_dopplerFactor(value:Float):Float
	{
		if (value < 0.0) value = 0.0;
		dopplerFactorValue = value;
		backend.setDopplerFactor(dopplerFactorValue);
		return dopplerFactorValue;
	}

	function get_muted():Bool
	{
		return master.muted;
	}

	function set_muted(value:Bool):Bool
	{
		master.muted = value;
		return master.muted;
	}

	function get_speedOfSound():Float
	{
		return speedOfSoundValue;
	}

	function set_speedOfSound(value:Float):Float
	{
		if (value <= 0.0) value = 343.3;
		speedOfSoundValue = value;
		backend.setSpeedOfSound(speedOfSoundValue);
		return speedOfSoundValue;
	}

	function get_voiceCount():Int
	{
		return activeVoices.length;
	}

	function get_volume():Float
	{
		return master.volume;
	}

	function set_volume(value:Float):Float
	{
		master.volume = value;
		return master.volume;
	}

	private static function get_shared():AudioEngine
	{
		if (sharedValue == null) sharedValue = new AudioEngine();
		return sharedValue;
	}

	private static function get_supportsDeviceRecovery():Bool
	{
		return LimeOpenALAudioTools.supportsDeviceRecovery();
	}

	/**
	 * Attempts to recover the shared native OpenAL device/context without restarting the app.
	 *
	 * Any supplied engines have their active voices rebuilt against the fresh context. Optional
	 * native videos drop and recreate their OpenAL audio session resources as well.
	 *
	 * @param engines Optional engines to rebuild. When omitted, the shared engine is used if it exists.
	 * @param nativeVideos Optional native videos to refresh after the reset.
	 * @return `true` if the reset succeeded.
	 */
	public static function recoverDevice(?engines:Array<AudioEngine>, ?nativeVideos:Array<NativeVideo>):Bool
	{
		if (!supportsDeviceRecovery) return false;

		var resolvedEngines:Array<AudioEngine> = [];
		if (engines != null)
		{
			for (engine in engines)
			{
				if (engine != null && !engine.disposed && resolvedEngines.indexOf(engine) < 0) resolvedEngines.push(engine);
			}
		}
		else
		{
			for (engine in liveEngines)
			{
				if (engine != null && !engine.disposed && resolvedEngines.indexOf(engine) < 0) resolvedEngines.push(engine);
			}
			if (resolvedEngines.length == 0 && sharedValue != null) resolvedEngines.push(sharedValue);
		}

		for (engine in resolvedEngines)
		{
			engine.__prepareVoicesForDeviceRecovery();
		}

		for (engine in resolvedEngines)
		{
			var recoverable:RecoverableAudioBackend = Std.isOfType(engine.backend, RecoverableAudioBackend) ? cast engine.backend : null;
			if (recoverable != null) recoverable.prepareDeviceRecovery();
		}

		if (!LimeOpenALAudioTools.resetDeviceContext()) return false;

		for (engine in resolvedEngines)
		{
			engine.__restoreAfterDeviceRecovery();
		}

		if (nativeVideos != null)
		{
			for (video in nativeVideos)
			{
				if (video != null) video.recoverAudioDevice();
			}
		}

		return true;
	}

	/**
	 * Queues a main-thread audio device recovery attempt if native audio likely lost its device/context.
	 *
	 * This method is debounced and does nothing when device recovery is unsupported or disabled.
	 */
	public static function requestAutoRecovery(?engine:AudioEngine, ?nativeVideo:NativeVideo):Bool
	{
		if (!autoRecoverOnDeviceLoss || !supportsDeviceRecovery) return false;
		if (!LimeOpenALAudioTools.hasRecoverableFailure()) return false;
		if (engine != null && engine.disposed) engine = null;

		var now = Timer.stamp();
		if (recoveryInProgress || recoveryQueued) return true;
		if (now - lastAutoRecoveryAt < autoRecoveryCooldownSeconds) return false;

		if (engine != null && pendingRecoveryEngines.indexOf(engine) < 0) pendingRecoveryEngines.push(engine);
		if (nativeVideo != null && pendingRecoveryVideos.indexOf(nativeVideo) < 0) pendingRecoveryVideos.push(nativeVideo);
		recoveryQueued = true;

		MainLoop.runInMainThread(function():Void
		{
			processPendingAutoRecovery();
		});
		return true;
	}

	@:allow(gx.audio.AudioGroup)
	private function __notifyGroupChanged(group:AudioGroup):Void
	{
		for (voice in activeVoices)
		{
			if (isGroupDescendantOf(voice.group, group)) voice.__refreshHandle();
		}
		for (stream in activeStreams)
		{
			if (isGroupDescendantOf(stream.group, group)) stream.__refreshHandle();
		}
	}

	@:allow(gx.audio.AudioStream)
	private function __addStream(stream:AudioStream):Void
	{
		activeStreams.push(stream);
	}

	@:allow(gx.audio.AudioStream)
	private function __removeStream(stream:AudioStream):Void
	{
		activeStreams.remove(stream);
	}

	/** A new backend stream, or null when the device would not give one (recovery is requested). */
	@:allow(gx.audio.AudioStream)
	private function __createStreamHandle(sampleRate:Int, channels:Int, capacity:Int):AudioStreamHandle
	{
		var streaming:StreamingAudioBackend = Std.isOfType(backend, StreamingAudioBackend) ? cast backend : null;
		if (streaming == null) throw new StateError("This audio engine's backend cannot play streams.");
		try
		{
			return streaming.createStream(sampleRate, channels, capacity);
		}
		catch (_:Dynamic)
		{
			requestAutoRecovery(this);
			return null;
		}
	}

	@:allow(gx.audio.AudioListener)
	private function __notifyListenerChanged():Void
	{
		backend.setListener(listener);
		for (voice in activeVoices) voice.__refreshHandle();
	}

	@:allow(gx.audio.AudioVoice)
	private function __removeVoice(voice:AudioVoice):Void
	{
		var index = voice.__getEngineIndex();
		if (index < 0 || index >= activeVoices.length || activeVoices[index] != voice)
		{
			index = activeVoices.indexOf(voice);
			if (index < 0) return;
		}

		var lastIndex = activeVoices.length - 1;
		var lastVoice = activeVoices[lastIndex];
		activeVoices.pop();
		voice.__setEngineIndex(-1);

		if (index < lastIndex)
		{
			activeVoices[index] = lastVoice;
			lastVoice.__setEngineIndex(index);
		}
	}

	private function isGroupDescendantOf(group:AudioGroup, ancestor:AudioGroup):Bool
	{
		var current = group;
		while (current != null)
		{
			if (current == ancestor) return true;
			current = current.parent;
		}
		return false;
	}

	@:allow(gx.audio.Sound)
	private function __playSimple(sound:Sound, startTime:Float, loops:Int, ?transform:SoundTransform):AudioVoice
	{
		if (disposed || sound == null) return null;

		var options = PlaybackOptions.__acquire();
		options.startTime = startTime;
		options.loops = loops;
		options.applyTransform(transform);
		return playOwned(sound, options, soundEffects);
	}

	@:allow(gx.audio.Sound)
	private function __playOwnedOptions(sound:Sound, options:PlaybackOptions, defaultGroup:AudioGroup):AudioVoice
	{
		if (disposed || sound == null)
		{
			options.__recycle();
			return null;
		}

		return playOwned(sound, options, defaultGroup);
	}

	private function playInternal(sound:Sound, options:PlaybackOptions, defaultGroup:AudioGroup):AudioVoice
	{
		if (disposed || sound == null) return null;

		var resolvedOptions = PlaybackOptions.__acquire();
		if (options != null) resolvedOptions.copyFrom(options);
		return playOwned(sound, resolvedOptions, defaultGroup);
	}

	private function playOwned(sound:Sound, resolvedOptions:PlaybackOptions, defaultGroup:AudioGroup):AudioVoice
	{
		if (resolvedOptions.group == null) resolvedOptions.group = defaultGroup != null ? defaultGroup : soundEffects;
		if (sound.engine != this) sound.engine = this;

		var voice:AudioVoice = null;
		try
		{
			var handle = sound.__playbackBackend.createVoice(sound.__data, resolvedOptions, function():Void
			{
				if (voice != null) voice.__complete();
			});
			voice = new AudioVoice(this, sound, handle, resolvedOptions);
			activeVoices.push(voice);
			voice.__setEngineIndex(activeVoices.length - 1);
			voice.__notifyStarted();
			voice.__refreshHandle();
			resolvedOptions.__recycle();
			return voice;
		}
		catch (error:Dynamic)
		{
			resolvedOptions.__recycle();
			throw error;
		}
	}

	private function __restoreAfterDeviceRecovery():Void
	{
		backend.setListener(listener);
		backend.setDistanceModel(distanceModelValue);
		backend.setDopplerFactor(dopplerFactorValue);
		backend.setSpeedOfSound(speedOfSoundValue);

		for (voice in activeVoices)
		{
			voice.__recoverAfterDeviceReset();
		}
		for (stream in activeStreams)
		{
			stream.__recoverAfterDeviceReset();
		}
	}

	private function __prepareVoicesForDeviceRecovery():Void
	{
		for (voice in activeVoices)
		{
			voice.__prepareForDeviceReset();
		}
		for (stream in activeStreams)
		{
			stream.__prepareForDeviceReset();
		}
	}

	private static function processPendingAutoRecovery():Void
	{
		if (!recoveryQueued || recoveryInProgress) return;
		recoveryQueued = false;
		recoveryInProgress = true;

		var engines = pendingRecoveryEngines.copy();
		var videos = pendingRecoveryVideos.copy();
		pendingRecoveryEngines.resize(0);
		pendingRecoveryVideos.resize(0);

		if (engines.length == 0)
		{
			for (engine in liveEngines)
			{
				if (engine != null && !engine.disposed) engines.push(engine);
			}
			if (engines.length == 0 && sharedValue != null) engines.push(sharedValue);
		}

		recoverDevice(engines, videos);
		lastAutoRecoveryAt = Timer.stamp();
		recoveryInProgress = false;

		if ((pendingRecoveryEngines.length > 0 || pendingRecoveryVideos.length > 0) && !recoveryQueued)
		{
			recoveryQueued = true;
			MainLoop.runInMainThread(function():Void
			{
				processPendingAutoRecovery();
			});
		}
	}
}
