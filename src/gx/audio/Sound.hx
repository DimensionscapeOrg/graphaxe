package gx.audio;

import gx.audio._internal.AudioBackend;
import gx.audio._internal.AudioClipData;

/**
 * Loaded sound asset that can produce playback channels or voices.
 */
class Sound implements ISound
{
	/** Number of audio channels in the source data. */
	public var channels(get, never):Int;
	/** Owning audio engine used for playback. */
	public var engine(default, set):AudioEngine;
	/** Duration in seconds. */
	public var length(get, never):Float;
	/** Source path used to load the sound. */
	public var path(get, never):String;
	/** Source sample rate. */
	public var sampleRate(get, never):Int;
	/** Whether the backend treats this sound as streaming data. */
	public var streaming(get, never):Bool;

	@:allow(gx.audio.AudioEngine)
	@:allow(gx.audio.AudioVoice)
	private var __data:AudioClipData;

	@:allow(gx.audio.AudioEngine)
	@:allow(gx.audio.AudioVoice)
	private var __playbackBackend:AudioBackend;

	private var loadBackend:AudioBackend;

	@:allow(gx.audio.AudioEngine)
	private function new(engine:AudioEngine, backend:AudioBackend, data:AudioClipData)
	{
		this.engine = engine;
		this.loadBackend = backend;
		this.__playbackBackend = backend;
		this.__data = data;
	}

	/**
	 * Loads a sound using the supplied engine or the shared engine.
	 */
	public static function load(path:String, onComplete:Sound->Void, ?onError:Dynamic->Void, ?engine:AudioEngine):Void
	{
		var resolved = engine != null ? engine : AudioEngine.shared;
		resolved.load(path, onComplete, onError);
	}

	/**
	 * Loads a sound for streamed playback (see `AudioEngine.stream`) using the supplied engine or the shared engine.
	 */
	public static function stream(path:String, onComplete:Sound->Void, ?onError:Dynamic->Void, ?engine:AudioEngine):Void
	{
		var resolved = engine != null ? engine : AudioEngine.shared;
		resolved.stream(path, onComplete, onError);
	}

	/** @inheritDoc */
	public function dispose():Void
	{
		if (__data == null) return;
		loadBackend.disposeClip(__data);
		__data = null;
	}

	/** @inheritDoc */
	public function play(startTime:Float = 0.0, loops:Int = 0, ?transform:SoundTransform):SoundChannel
	{
		if (__data == null || engine == null) return null;
		return engine.__playSimple(this, startTime, loops, transform);
	}

	/**
	 * Starts a spatial playback instance at the specified coordinates.
	 */
	public function playAt(x:Float, y:Float = 0.0, z:Float = 0.0, ?options:PlaybackOptions):AudioVoice
	{
		var resolved = PlaybackOptions.__acquire();
		if (options != null) resolved.copyFrom(options);
		resolved.spatial = true;
		resolved.x = x;
		resolved.y = y;
		resolved.z = z;
		if (__data == null || engine == null)
		{
			resolved.__recycle();
			return null;
		}
		return engine.__playOwnedOptions(this, resolved, null);
	}

	/**
	 * Starts playback using a playback options object.
	 */
	public function playWith(?options:PlaybackOptions):AudioVoice
	{
		if (__data == null || engine == null) return null;
		return engine.play(this, options);
	}

	/**
	 * Copies decoded sample frames into `out` for analysis (visualizers, level meters): up to `frameCount` frames from
	 * `startFrame`, interleaved by channel and scaled to -1..1. Nothing is allocated, so it can run every frame.
	 *
	 * A loaded sound's samples can be read at once on every target. On the web they are the ones the browser plays from,
	 * so they cost no memory of their own, and their `sampleRate` is the browser's rather than the file's.
	 *
	 * @param startFrame First frame to read; a frame holds one sample per channel.
	 * @param frameCount Frames wanted; `out` must hold at least `frameCount * channels` values.
	 * @param out Destination for the interleaved samples.
	 * @return The frames copied: fewer near the end, and `0` when the decoded samples are not available (a streamed
	 *         sound other than Ogg Vorbis, one the browser plays through an audio element, or a disposed sound).
	 */
	public function readFrames(startFrame:Int, frameCount:Int, out:haxe.ds.Vector<Float>):Int
	{
		if (__data == null || loadBackend == null || frameCount <= 0 || startFrame < 0) return 0;
		return loadBackend.readFrames(__data, startFrame, frameCount, out);
	}

	function get_channels():Int
	{
		return __data != null ? __data.channels : 0;
	}

	function set_engine(value:AudioEngine):AudioEngine
	{
		engine = value;
		if (engine != null) __playbackBackend = engine.backend;
		return engine;
	}

	function get_length():Float
	{
		return __data != null ? __data.length : 0.0;
	}

	function get_path():String
	{
		return __data != null ? __data.sourcePath : null;
	}

	function get_sampleRate():Int
	{
		return __data != null ? __data.sampleRate : 0;
	}

	function get_streaming():Bool
	{
		return __data != null ? __data.streaming : false;
	}
}
