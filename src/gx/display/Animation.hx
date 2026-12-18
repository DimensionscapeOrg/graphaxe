package gx.display;

import lime.utils.Float32Array;
import gx.motion.IAdvanceable;
import gx.audio.ISound;
import gx.audio.SoundTransform;
import gx.errors.ArgumentError;
import gx.events.Event;
import gx.textures.Texture;

/**
 * Frame-based texture animation that can be advanced by a juggler or manually.
 *
 * Texture-array batching is configured on the underlying frame textures, not on `Animation`
 * itself. Assign compatible frame textures to a shared {@link gx.textures.TextureArrayFamily}
 * before constructing the animation when you want array-texture batching.
 *
 * @event Event.COMPLETE Dispatched when playback reaches the final frame of a cycle.
 */
class Animation extends Image implements IAdvanceable
{
	/**
	 * Creates an animation from a shared frame set.
	 *
	 * @param frames Shared animation frames.
	 * @param fps Playback speed in frames per second.
	 * @return New animation instance.
	 */
	public static function fromFrames(frames:AnimationFrames, fps:Float = 12.0):Animation
	{
		return new Animation(null, fps, frames);
	}

	/** Current zero-based frame index. */
	public var currentFrame(get, set):Int;
	/** Elapsed time inside the current frame. */
	public var currentTime(default, null):Float = 0.0;
	/** Playback speed in frames per second. */
	public var fps(get, set):Float;
	/** `true` when a non-looping animation has reached its final frame. */
	public var isComplete(get, never):Bool;
	/** `true` when the animation advances in {@link advanceTime}. */
	public var isPlaying(default, null):Bool = true;
	/** Whether playback wraps back to frame `0` after the final frame. */
	public var loop:Bool = true;
	/** If `true`, frame sounds are suppressed. */
	public var muted:Bool = false;
	/** Number of frames in the animation. */
	public var numFrames(get, never):Int;
	/** Sound transform used when playing frame sounds. */
	public var soundTransform(get, set):SoundTransform;
	/** Total animation duration in seconds. */
	public var totalTime(get, never):Float;

	private var actions:Array<Void->Void>;
	private var currentFrameID:Int = 0;
	private var defaultFrameDuration:Float;
	private var durations:Array<Float>;
	private var framesShared:Bool = false;
	private var frameSounds:Array<ISound>;
	private var frameLayouts:Array<Float32Array>;
	private var soundTransformValue:SoundTransform = new SoundTransform();
	private var textures:Array<Texture>;
	private var totalTimeValue:Float = 0.0;

	/**
	 * Creates an animation from either raw textures or shared frames.
	 *
	 * @param textures Frame textures in playback order when `sharedFrames` is not supplied.
	 * @param fps Playback speed in frames per second.
	 * @param sharedFrames Optional shared frame source.
	 * @throws ArgumentError If no frame textures are available.
	 */
	public function new(?textures:Array<Texture>, fps:Float = 12.0, ?sharedFrames:AnimationFrames)
	{
		var sourceTextures:Array<Texture>;
		var sourceLayouts:Array<Float32Array>;

		if (sharedFrames != null)
		{
			sourceTextures = sharedFrames.textures;
			sourceLayouts = sharedFrames.layouts;
			framesShared = true;
		}
		else
		{
			sourceTextures = textures != null ? textures.copy() : [];
			sourceLayouts = [];
			for (texture in sourceTextures)
			{
				sourceLayouts.push(createFrameLayout(texture));
			}
		}

		if (sourceTextures.length == 0)
		{
			throw new ArgumentError("Animation requires at least one texture.");
		}

		super(sourceTextures[0]);
		this.textures = sourceTextures;
		frameLayouts = sourceLayouts;
		defaultFrameDuration = fps > 0.0 ? 1.0 / fps : 1.0 / 12.0;
		durations = [];
		frameSounds = [];
		actions = [];
		for (_ in sourceTextures)
		{
			durations.push(defaultFrameDuration);
			frameSounds.push(null);
			actions.push(null);
		}
		totalTimeValue = defaultFrameDuration * sourceTextures.length;
	}

	/**
	 * Appends a frame.
	 *
	 * `soundOrDuration` accepts either a frame sound or a duration for convenience.
	 *
	 * @param texture Frame texture to append.
	 * @param soundOrDuration Optional frame sound or duration.
	 * @param duration Optional explicit frame duration in seconds.
	 */
	public function addFrame(texture:Texture, soundOrDuration:Dynamic = null, duration:Float = -1.0):Void
	{
		addFrameAt(textures.length, texture, resolveSound(soundOrDuration), resolveDuration(soundOrDuration, duration));
	}

	/**
	 * Inserts a frame at a specific index.
	 *
	 * @param frameID Destination frame index.
	 * @param texture Frame texture to insert.
	 * @param sound Optional frame sound.
	 * @param duration Optional frame duration in seconds.
	 */
	public function addFrameAt(frameID:Int, texture:Texture, ?sound:ISound, duration:Float = -1.0):Void
	{
		if (texture == null) return;
		if (frameID < 0) frameID = 0;
		if (frameID > textures.length) frameID = textures.length;

		ensureMutableFrames();
		textures.insert(frameID, texture);
		var resolvedDuration = duration > 0.0 ? duration : defaultFrameDuration;
		durations.insert(frameID, resolvedDuration);
		frameSounds.insert(frameID, sound);
		actions.insert(frameID, null);
		frameLayouts.insert(frameID, createFrameLayout(texture));
		totalTimeValue += resolvedDuration;

		if (frameID <= currentFrameID)
		{
			currentFrameID++;
		}
	}

	/**
	 * Removes a frame at an index.
	 *
	 * The final remaining frame is never removed.
	 *
	 * @param frameID Frame index to remove.
	 */
	public function removeFrameAt(frameID:Int):Void
	{
		if (textures.length <= 1 || frameID < 0 || frameID >= textures.length) return;
		ensureMutableFrames();
		totalTimeValue -= durations[frameID];
		textures.splice(frameID, 1);
		durations.splice(frameID, 1);
		frameSounds.splice(frameID, 1);
		actions.splice(frameID, 1);
		frameLayouts.splice(frameID, 1);

		if (currentFrameID >= textures.length)
		{
			currentFrameID = textures.length - 1;
		}

		applyCurrentFrame();
		currentTime = 0.0;
	}

	/**
	 * Returns the texture for a frame.
	 *
	 * @param frameID Frame index.
	 * @return Frame texture, or `null`.
	 */
	public function getFrameTexture(frameID:Int):Texture
	{
		return frameID >= 0 && frameID < textures.length ? textures[frameID] : null;
	}

	/**
	 * Replaces the texture for a frame.
	 *
	 * @param frameID Frame index.
	 * @param value New frame texture.
	 */
	public function setFrameTexture(frameID:Int, value:Texture):Void
	{
		if (frameID < 0 || frameID >= textures.length || value == null) return;
		ensureMutableFrames();
		textures[frameID] = value;
		frameLayouts[frameID] = createFrameLayout(value);
		if (frameID == currentFrameID) applyCurrentFrame();
	}

	/**
	 * Returns the duration of a frame.
	 *
	 * @param frameID Frame index.
	 * @return Frame duration in seconds, or `0`.
	 */
	public function getFrameDuration(frameID:Int):Float
	{
		return frameID >= 0 && frameID < durations.length ? durations[frameID] : 0.0;
	}

	/**
	 * Sets the duration of a frame.
	 *
	 * @param frameID Frame index.
	 * @param duration New frame duration in seconds.
	 */
	public function setFrameDuration(frameID:Int, duration:Float):Void
	{
		if (frameID < 0 || frameID >= durations.length) return;
		var resolvedDuration = duration > 0.0 ? duration : defaultFrameDuration;
		totalTimeValue += resolvedDuration - durations[frameID];
		durations[frameID] = resolvedDuration;
	}

	/**
	 * Returns the sound assigned to a frame.
	 *
	 * @param frameID Frame index.
	 * @return Frame sound, or `null`.
	 */
	public function getFrameSound(frameID:Int):ISound
	{
		return frameID >= 0 && frameID < frameSounds.length ? frameSounds[frameID] : null;
	}

	/**
	 * Assigns a sound to a frame.
	 *
	 * @param frameID Frame index.
	 * @param sound Frame sound, or `null`.
	 */
	public function setFrameSound(frameID:Int, sound:ISound):Void
	{
		if (frameID < 0 || frameID >= frameSounds.length) return;
		frameSounds[frameID] = sound;
	}

	/**
	 * Returns the action assigned to a frame.
	 *
	 * @param frameID Frame index.
	 * @return Frame action, or `null`.
	 */
	public function getFrameAction(frameID:Int):Void->Void
	{
		return frameID >= 0 && frameID < actions.length ? actions[frameID] : null;
	}

	/**
	 * Assigns an action callback to a frame.
	 *
	 * @param frameID Frame index.
	 * @param action Callback to run when the frame becomes current.
	 */
	public function setFrameAction(frameID:Int, action:Void->Void):Void
	{
		if (frameID < 0 || frameID >= actions.length) return;
		actions[frameID] = action;
	}

	/** Reverses frame order and updates the current frame to the mirrored index. */
	public function reverseFrames():Void
	{
		ensureMutableFrames();
		textures.reverse();
		durations.reverse();
		frameSounds.reverse();
		actions.reverse();
		frameLayouts.reverse();
		currentFrameID = textures.length - 1 - currentFrameID;
		applyCurrentFrame();
	}

	/**
	 * Advances playback.
	 *
	 * @param time Elapsed time in seconds.
	 */
	public function advanceTime(time:Float):Void
	{
		if (!isPlaying || textures.length <= 1 || time <= 0.0) return;

		var remaining = time;
		while (remaining > 0.0 && isPlaying)
		{
			var frameDuration = durations[currentFrameID];
			var restTimeInFrame = frameDuration - currentTime;

			if (remaining < restTimeInFrame)
			{
				currentTime += remaining;
				break;
			}

			remaining -= restTimeInFrame;
			currentTime = 0.0;

			if (currentFrameID == textures.length - 1)
			{
				var looped = loop;
				// Before the listeners hear of it, so it is complete to them, and one that plays it again isn't undone
				if (!looped) isPlaying = false;
				if (hasEventListener(Event.COMPLETE))
				{
					dispatch(Event.COMPLETE);
					// Disposed by a listener
					if (material == null) return;
				}
				if (!loop)
				{
					if (looped) isPlaying = false;
					return;
				}

				// Made to loop by a listener
				if (!looped) isPlaying = true;
				currentFrameID = 0;
			}
			else
			{
				currentFrameID++;
			}

			applyCurrentFrame();
			playFrameSound(currentFrameID);
			runFrameAction(currentFrameID);
		}
	}

	/** Stops playback and disposes the image. The textures and sounds of its frames are left as they are. */
	public override function dispose():Void
	{
		isPlaying = false;
		super.dispose();
	}

	/** Pauses playback without changing the current frame. */
	public function pause():Void
	{
		isPlaying = false;
	}

	/** Resumes playback. */
	public function play():Void
	{
		isPlaying = true;
	}

	/** Stops playback and jumps back to the first frame. */
	public function stop():Void
	{
		isPlaying = false;
		currentTime = 0.0;
		currentFrame = 0;
	}

	private function playFrameSound(frameID:Int):Void
	{
		var sound = frameSounds[frameID];
		if (sound != null && !muted)
		{
			sound.play(0.0, 0, soundTransformValue);
		}
	}

	private function runFrameAction(frameID:Int):Void
	{
		var action = actions[frameID];
		if (action != null) action();
	}

	private function get_currentFrame():Int
	{
		return currentFrameID;
	}

	private function set_currentFrame(value:Int):Int
	{
		if (value < 0) value = 0;
		if (value >= textures.length) value = textures.length - 1;
		if (currentFrameID == value) return value;
		currentFrameID = value;
		currentTime = 0.0;
		applyCurrentFrame();
		return value;
	}

	private function get_fps():Float
	{
		return defaultFrameDuration > 0.0 ? 1.0 / defaultFrameDuration : 0.0;
	}

	private function set_fps(value:Float):Float
	{
		if (value <= 0.0) value = 1.0;
		defaultFrameDuration = 1.0 / value;
		for (frameID in 0...durations.length)
		{
			durations[frameID] = defaultFrameDuration;
		}
		totalTimeValue = defaultFrameDuration * durations.length;
		return value;
	}

	private function get_numFrames():Int
	{
		return textures.length;
	}

	private function get_totalTime():Float
	{
		return totalTimeValue;
	}

	private function get_isComplete():Bool
	{
		return !loop && !isPlaying && currentFrameID == textures.length - 1;
	}

	private function get_soundTransform():SoundTransform
	{
		return soundTransformValue;
	}

	private function set_soundTransform(value:SoundTransform):SoundTransform
	{
		soundTransformValue = value != null ? value.clone() : new SoundTransform();
		return soundTransformValue;
	}

	private inline function applyCurrentFrame():Void
	{
		__applyFrameTexture(textures[currentFrameID], frameLayouts[currentFrameID]);
	}

	private inline function ensureMutableFrames():Void
	{
		if (!framesShared) return;

		textures = textures.copy();
		frameLayouts = frameLayouts.copy();
		framesShared = false;
	}

	@:allow(gx.display.AnimationFrames)
	private static function createFrameLayout(texture:Texture):Float32Array
	{
		var layout = new Float32Array(16);
		var left = -texture.frameX;
		var top = -texture.frameY;
		var right = left + texture.trimmedWidth;
		var bottom = top + texture.trimmedHeight;
		var u1 = texture.u1;
		var v1 = texture.v1;
		var u2 = texture.u2;
		var v2 = texture.v2;

		if (texture.rotated)
		{
			layout[0] = left;
			layout[1] = top;
			layout[2] = u2;
			layout[3] = v1;

			layout[4] = right;
			layout[5] = top;
			layout[6] = u2;
			layout[7] = v2;

			layout[8] = right;
			layout[9] = bottom;
			layout[10] = u1;
			layout[11] = v2;

			layout[12] = left;
			layout[13] = bottom;
			layout[14] = u1;
			layout[15] = v1;
		}
		else
		{
			layout[0] = left;
			layout[1] = top;
			layout[2] = u1;
			layout[3] = v1;

			layout[4] = right;
			layout[5] = top;
			layout[6] = u2;
			layout[7] = v1;

			layout[8] = right;
			layout[9] = bottom;
			layout[10] = u2;
			layout[11] = v2;

			layout[12] = left;
			layout[13] = bottom;
			layout[14] = u1;
			layout[15] = v2;
		}

		return layout;
	}

	private static function resolveSound(value:Dynamic):ISound
	{
		return Std.isOfType(value, ISound) ? cast value : null;
	}

	private function resolveDuration(soundOrDuration:Dynamic, duration:Float):Float
	{
		if (!Std.isOfType(soundOrDuration, ISound) && Std.isOfType(soundOrDuration, Float))
		{
			return cast soundOrDuration;
		}

		return duration;
	}
}
