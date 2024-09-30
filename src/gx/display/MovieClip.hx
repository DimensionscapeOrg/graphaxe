package gx.display;

import gx.display._internal.ButtonBehavior;
import gx.utils.CursorStyle;

/**
 * Timeline-driven sprite with Flash-style frame, scene, and button APIs.
 */
class MovieClip extends Sprite
{
	/** Enables button-state timeline label playback and pointer cursor behavior. */
	public var buttonMode(get, set):Bool;
	/** Current one-based frame inside the active scene. */
	public var currentFrame(get, never):Int;
	/** Label that begins exactly at the current frame, if any. */
	public var currentFrameLabel(get, never):String;
	/** Most recent label at or before the current frame, if any. */
	public var currentLabel(get, never):String;
	/** Labels available in the active scene. */
	public var currentLabels(get, never):Array<FrameLabel>;
	/** Active scene. */
	public var currentScene(get, never):Scene;
	/** Whether button behavior is enabled and interactive. */
	public var enabled(get, set):Bool;
	/** Number of frames currently available on the attached timeline. */
	public var framesLoaded(get, never):Int;
	/** `true` when the attached timeline is playing. */
	public var isPlaying(get, never):Bool;
	/** Scenes exposed by the attached timeline. */
	public var scenes(get, never):Array<Scene>;
	/** Total one-based frame count across all scenes. */
	public var totalFrames(get, never):Int;

	private var buttonBehavior:ButtonBehavior;
	private var buttonModeValue:Bool = false;
	private var defaultScene:Scene = new Scene("", [], 1);
	private var enabledValue:Bool = true;
	private var timelineValue:Timeline;

	/** Creates an empty movie clip. */
	public function new()
	{
		super();
		_movieClipSubtreeCount = 1;
	}

	/**
	 * Creates a movie clip and attaches a timeline immediately.
	 *
	 * @param timeline Timeline to attach.
	 * @return Initialized movie clip.
	 */
	public static function fromTimeline(timeline:Timeline):MovieClip
	{
		var movieClip = new MovieClip();
		movieClip.attachTimeline(timeline);
		return movieClip;
	}

	/**
	 * Adds an extra frame script at a zero-based frame index.
	 *
	 * @param index Zero-based frame index.
	 * @param method Callback to invoke.
	 */
	public function addFrameScript(index:Int, method:Void->Void):Void
	{
		if (timelineValue != null)
		{
			timelineValue.__addFrameScript(index, method);
		}
	}

	/**
	 * Attaches a timeline to the movie clip.
	 *
	 * @param timeline Timeline to attach.
	 */
	public function attachTimeline(timeline:Timeline):Void
	{
		timelineValue = timeline;
		if (timelineValue != null)
		{
			timelineValue.__attachMovieClip(this);
			play();

			if (buttonModeValue)
			{
				ensureButtonBehavior();
				if (enabledValue) applyButtonState(buttonBehavior.state);
			}
		}
	}

	/**
	 * Jumps to a frame and starts playback.
	 *
	 * @param frame One-based frame number or frame-label name.
	 * @param scene Optional scene name.
	 */
	public function gotoAndPlay(frame:Dynamic, scene:String = null):Void
	{
		if (timelineValue != null)
		{
			timelineValue.__gotoAndPlay(frame, scene);
		}
	}

	/**
	 * Jumps to a frame and stops playback.
	 *
	 * @param frame One-based frame number or frame-label name.
	 * @param scene Optional scene name.
	 */
	public function gotoAndStop(frame:Dynamic, scene:String = null):Void
	{
		if (timelineValue != null)
		{
			timelineValue.__gotoAndStop(frame, scene);
		}
	}

	/** Advances to the next frame and stops playback. */
	public function nextFrame():Void
	{
		if (timelineValue != null)
		{
			timelineValue.__nextFrame();
		}
	}

	/** Advances to the next scene and stops playback. */
	public function nextScene():Void
	{
		if (timelineValue != null)
		{
			timelineValue.__nextScene();
		}
	}

	/** Starts playback. */
	public function play():Void
	{
		if (timelineValue != null)
		{
			timelineValue.__play();
		}
	}

	/** Moves to the previous frame and stops playback. */
	public function prevFrame():Void
	{
		if (timelineValue != null)
		{
			timelineValue.__prevFrame();
		}
	}

	/** Moves to the previous scene and stops playback. */
	public function prevScene():Void
	{
		if (timelineValue != null)
		{
			timelineValue.__prevScene();
		}
	}

	/** Stops playback. */
	public function stop():Void
	{
		if (timelineValue != null)
		{
			timelineValue.__stop();
		}
	}

	public override function dispose():Void
	{
		if (buttonBehavior != null)
		{
			buttonBehavior.dispose();
			buttonBehavior = null;
		}

		super.dispose();
	}

	@:allow(gx.display.Timeline)
	private function __onTimelineFrameChanged():Void {}

	@:allow(gx.runtime.GraphaxeRuntime)
	private override function __advanceMovieClips(deltaSeconds:Float):Int
	{
		var count = 0;
		if (timelineValue != null)
		{
			timelineValue.__advanceTime(deltaSeconds);
			count = 1;
		}

		return count + super.__advanceMovieClips(deltaSeconds);
	}

	private function applyButtonState(state:ButtonState):Void
	{
		if (!buttonModeValue) return;

		var labelName = switch (state)
		{
			case ButtonState.DOWN: "_down";
			case ButtonState.OVER: "_over";
			case ButtonState.DISABLED: "_disabled";
			default: "_up";
		};

		if (hasCurrentLabel(labelName))
		{
			gotoAndStop(labelName);
		}
	}

	private function ensureButtonBehavior():Void
	{
		if (buttonBehavior != null) return;

		buttonBehavior = new ButtonBehavior(this, function(state:ButtonState):Void
		{
			applyButtonState(state);
		});
		buttonBehavior.enabled = enabledValue;
	}

	private function hasCurrentLabel(name:String):Bool
	{
		for (label in currentLabels)
		{
			if (label != null && label.name == name) return true;
		}

		return false;
	}

	private function get_buttonMode():Bool
	{
		return buttonModeValue;
	}

	private function set_buttonMode(value:Bool):Bool
	{
		if (buttonModeValue == value) return value;

		buttonModeValue = value;
		cursor = value ? CursorStyle.POINTER : CursorStyle.INHERIT;

		if (buttonModeValue)
		{
			ensureButtonBehavior();
			buttonBehavior.enabled = enabledValue;
			if (enabledValue) applyButtonState(buttonBehavior.state);
		}
		else if (buttonBehavior != null)
		{
			buttonBehavior.dispose();
			buttonBehavior = null;
		}

		return value;
	}

	private function get_currentFrame():Int
	{
		return timelineValue != null ? timelineValue.__getCurrentFrame() : 1;
	}

	private function get_currentFrameLabel():String
	{
		return timelineValue != null ? timelineValue.__getCurrentFrameLabel() : null;
	}

	private function get_currentLabel():String
	{
		return timelineValue != null ? timelineValue.__getCurrentLabel() : null;
	}

	private function get_currentLabels():Array<FrameLabel>
	{
		return timelineValue != null ? timelineValue.__getCurrentLabels() : [];
	}

	private function get_currentScene():Scene
	{
		return timelineValue != null ? timelineValue.__getCurrentScene() : defaultScene;
	}

	private function get_enabled():Bool
	{
		return enabledValue;
	}

	private function set_enabled(value:Bool):Bool
	{
		if (enabledValue == value) return value;

		enabledValue = value;
		if (buttonBehavior != null)
		{
			buttonBehavior.enabled = value;
		}

		return value;
	}

	private function get_framesLoaded():Int
	{
		return timelineValue != null ? timelineValue.__getFramesLoaded() : 1;
	}

	private function get_isPlaying():Bool
	{
		return timelineValue != null ? timelineValue.__getIsPlaying() : false;
	}

	private function get_scenes():Array<Scene>
	{
		return timelineValue != null ? timelineValue.__getScenes() : [defaultScene];
	}

	private function get_totalFrames():Int
	{
		return timelineValue != null ? timelineValue.__getTotalFrames() : 1;
	}
}
