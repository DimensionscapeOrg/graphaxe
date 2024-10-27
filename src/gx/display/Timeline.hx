package gx.display;

import gx.errors.ArgumentError;
import gx.errors.LookupError;

/**
 * Timeline controller that drives a {@link MovieClip} or initializes a {@link Sprite}.
 *
 * Subclasses typically override {@link attachMovieClip}, {@link initializeSprite}, and
 * {@link enterFrame} to populate the target display tree.
 */
class Timeline
{
	/** Optional playback rate override. `null` advances one frame per tick. */
	public var frameRate(get, set):Null<Float>;
	/** Movie clip currently attached to the timeline, if any. */
	public var movieClip(default, null):MovieClip;
	/** Scene metadata exposed by the timeline. */
	public var scenes(get, set):Array<Scene>;
	/** Frame scripts evaluated while the timeline advances. */
	public var scripts(get, set):Array<FrameScript>;
	/** Current display object container populated by the timeline. */
	public var target(default, null):DisplayObjectContainer;

	private var currentFrameGlobal:Int = 1;
	private var currentFrameLabelValue:String = null;
	private var currentLabelValue:String = null;
	private var currentLabelsValue:Array<FrameLabel> = [];
	private var currentSceneValue:Scene;
	private var extraFrameScripts:Map<Int, Array<MovieClip->Void>>;
	private var frameRateValue:Null<Float>;
	private var frameTime:Float = 0.0;
	private var framesLoadedValue:Int = 1;
	private var implicitScene:Scene = new Scene("", [], 1);
	private var isPlayingValue:Bool = false;
	private var lastFrameScriptEval:Int = -1;
	private var lastFrameUpdate:Int = -1;
	private var sceneStartFrames:Array<Int>;
	private var scenesValue:Array<Scene>;
	private var scriptMap:Map<Int, Array<MovieClip->Void>>;
	private var scriptsValue:Array<FrameScript>;
	private var timeElapsed:Float = 0.0;
	private var totalFramesValue:Int = 1;

	/**
	 * Creates a timeline.
	 *
	 * @param frameRate Optional playback rate override.
	 * @param scenes Optional scene list.
	 * @param scripts Optional frame-script list.
	 */
	public function new(frameRate:Null<Float> = null, ?scenes:Array<Scene>, ?scripts:Array<FrameScript>)
	{
		extraFrameScripts = new Map();
		sceneStartFrames = [];
		scenesValue = [];
		scriptMap = new Map();
		scriptsValue = [];
		currentSceneValue = implicitScene;
		this.frameRate = frameRate;
		this.scenes = scenes != null ? scenes : [];
		this.scripts = scripts != null ? scripts : [];
	}

	/**
	 * Called when the timeline is attached to a movie clip.
	 *
	 * Override in generated or custom timelines to configure the target.
	 *
	 * @param movieClip Attached movie clip.
	 */
	public function attachMovieClip(movieClip:MovieClip):Void {}

	/**
	 * Called whenever the timeline enters a one-based global frame.
	 *
	 * Override in generated or custom timelines to rebuild symbols for the frame.
	 *
	 * @param frame One-based global frame index.
	 */
	public function enterFrame(frame:Int):Void {}

	/**
	 * Initializes a plain sprite from the current frame.
	 *
	 * Override in generated or custom timelines that support non-movie-clip sprites.
	 *
	 * @param sprite Sprite to initialize.
	 */
	public function initializeSprite(sprite:Sprite):Void
	{
		enterFrame(currentFrameGlobal);
	}

	@:allow(gx.display.MovieClip)
	private function __addFrameScript(index:Int, method:Void->Void):Void
	{
		if (index < 0) return;

		var frame = index + 1;
		if (method == null)
		{
			extraFrameScripts.remove(frame);
		}
		else
		{
			var frameScripts = extraFrameScripts.get(frame);
			if (frameScripts == null)
			{
				frameScripts = [];
				extraFrameScripts.set(frame, frameScripts);
			}

			frameScripts.push(function(_:MovieClip):Void
			{
				method();
			});
		}

		rebuildScriptMap();
	}

	@:allow(gx.display.MovieClip)
	private function __advanceTime(deltaSeconds:Float):Void
	{
		if (!isPlayingValue || totalFramesValue < 2) return;

		var nextFrame = getNextFrame(deltaSeconds);
		if (lastFrameScriptEval == nextFrame) return;

		if (hasFrameScripts())
		{
			if (nextFrame < currentFrameGlobal)
			{
				if (!evaluateFrameScripts(totalFramesValue))
				{
					return;
				}

				setCurrentGlobalFrame(1);
			}

			if (!evaluateFrameScripts(nextFrame))
			{
				return;
			}
		}
		else
		{
			setCurrentGlobalFrame(nextFrame);
		}

		updateSymbol();
	}

	@:allow(gx.display.MovieClip)
	private function __attachMovieClip(movieClip:MovieClip):Void
	{
		this.movieClip = movieClip;
		target = movieClip;
		lastFrameScriptEval = -1;
		lastFrameUpdate = -1;
		timeElapsed = 0.0;
		setCurrentGlobalFrame(1);
		attachMovieClip(movieClip);
		updateSymbol();
	}

	@:allow(gx.display.MovieClip)
	private function __getCurrentFrame():Int
	{
		return getRelativeFrame(currentFrameGlobal);
	}

	@:allow(gx.display.MovieClip)
	private function __getCurrentFrameLabel():String
	{
		return currentFrameLabelValue;
	}

	@:allow(gx.display.MovieClip)
	private function __getCurrentLabel():String
	{
		return currentLabelValue;
	}

	@:allow(gx.display.MovieClip)
	private function __getCurrentLabels():Array<FrameLabel>
	{
		return currentLabelsValue.copy();
	}

	@:allow(gx.display.MovieClip)
	private function __getCurrentScene():Scene
	{
		return currentSceneValue;
	}

	@:allow(gx.display.MovieClip)
	private function __getFramesLoaded():Int
	{
		return framesLoadedValue;
	}

	@:allow(gx.display.MovieClip)
	private function __getIsPlaying():Bool
	{
		return isPlayingValue;
	}

	@:allow(gx.display.MovieClip)
	private function __getScenes():Array<Scene>
	{
		return scenesValue.length > 0 ? scenesValue.copy() : [implicitScene];
	}

	@:allow(gx.display.MovieClip)
	private function __getTotalFrames():Int
	{
		return totalFramesValue;
	}

	@:allow(gx.display.MovieClip)
	private function __gotoAndPlay(frame:Dynamic, scene:String = null):Void
	{
		playInternal();
		gotoFrame(resolveFrameReference(frame, scene));
	}

	@:allow(gx.display.MovieClip)
	private function __gotoAndStop(frame:Dynamic, scene:String = null):Void
	{
		stopInternal();
		gotoFrame(resolveFrameReference(frame, scene));
	}

	@:allow(gx.display.MovieClip)
	@:allow(gx.display.Sprite)
	private function __initializeSprite(sprite:Sprite):Void
	{
		movieClip = null;
		target = sprite;
		lastFrameScriptEval = -1;
		lastFrameUpdate = -1;
		setCurrentGlobalFrame(1);
		initializeSprite(sprite);
	}

	@:allow(gx.display.MovieClip)
	private function __nextFrame():Void
	{
		stopInternal();
		gotoFrame(currentFrameGlobal + 1);
	}

	@:allow(gx.display.MovieClip)
	private function __nextScene():Void
	{
		stopInternal();
		var currentIndex = getCurrentSceneIndex();
		if (currentIndex < 0 || currentIndex >= scenesValue.length - 1) return;
		gotoFrame(sceneStartFrames[currentIndex + 1]);
	}

	@:allow(gx.display.MovieClip)
	private function __play():Void
	{
		playInternal();
	}

	@:allow(gx.display.MovieClip)
	private function __prevFrame():Void
	{
		stopInternal();
		gotoFrame(currentFrameGlobal - 1);
	}

	@:allow(gx.display.MovieClip)
	private function __prevScene():Void
	{
		stopInternal();
		var currentIndex = getCurrentSceneIndex();
		if (currentIndex <= 0) return;
		gotoFrame(sceneStartFrames[currentIndex - 1]);
	}

	@:allow(gx.display.MovieClip)
	private function __stop():Void
	{
		stopInternal();
	}

	private function evaluateFrameScripts(advanceToFrame:Int):Bool
	{
		if (!hasFrameScripts()) return true;

		for (frame in currentFrameGlobal...advanceToFrame + 1)
		{
			if (frame == lastFrameScriptEval) continue;

			lastFrameScriptEval = frame;
			setCurrentGlobalFrame(frame);
			var frameScripts = scriptMap.get(frame);

			if (frameScripts != null && frameScripts.length > 0)
			{
				updateSymbol();

				for (script in frameScripts)
				{
					if (script != null && movieClip != null)
					{
						script(movieClip);
					}

					if (currentFrameGlobal != frame || !isPlayingValue)
					{
						return false;
					}
				}
			}

			if (!isPlayingValue)
			{
				return false;
			}
		}

		return true;
	}

	private function getCurrentSceneIndex():Int
	{
		if (scenesValue.length == 0) return -1;

		for (index in 0...scenesValue.length)
		{
			if (scenesValue[index] == currentSceneValue) return index;
		}

		return -1;
	}

	private function getNextFrame(deltaSeconds:Float):Int
	{
		if (frameRateValue != null)
		{
			timeElapsed += deltaSeconds;
			var frameAdvance = Std.int(Math.floor(timeElapsed / frameTime));
			if (frameAdvance <= 0)
			{
				return currentFrameGlobal;
			}

			var nextFrame = currentFrameGlobal + frameAdvance;
			if (nextFrame > totalFramesValue)
			{
				nextFrame = Std.int(((nextFrame - 1) % totalFramesValue) + 1);
			}

			timeElapsed %= frameTime;
			return nextFrame;
		}

		var tickFrame = currentFrameGlobal + 1;
		return tickFrame > totalFramesValue ? 1 : tickFrame;
	}

	private function getRelativeFrame(globalFrame:Int):Int
	{
		var sceneStart = getSceneStartFrame(currentSceneValue);
		return globalFrame - sceneStart + 1;
	}

	private function getSceneStartFrame(scene:Scene):Int
	{
		if (scene == null || scenesValue.length == 0) return 1;

		for (index in 0...scenesValue.length)
		{
			if (scenesValue[index] == scene)
			{
				return sceneStartFrames[index];
			}
		}

		return 1;
	}

	private function gotoFrame(frame:Int):Void
	{
		lastFrameScriptEval = -1;
		setCurrentGlobalFrame(frame);
		updateSymbol();
		evaluateFrameScripts(currentFrameGlobal);
	}

	private function hasFrameScripts():Bool
	{
		for (_frame in scriptMap.keys())
		{
			return true;
		}

		return false;
	}

	private function playInternal():Void
	{
		if (isPlayingValue || totalFramesValue < 2) return;

		isPlayingValue = true;
		timeElapsed = 0.0;
		frameTime = frameRateValue != null ? 1.0 / frameRateValue : 0.0;
	}

	private function rebuildScriptMap():Void
	{
		scriptMap = new Map();

		for (script in scriptsValue)
		{
			appendScript(scriptMap, script != null ? script.frame : 0, script != null ? script.script : null);
		}

		for (frame in extraFrameScripts.keys())
		{
			var frameScripts = extraFrameScripts.get(frame);
			if (frameScripts == null) continue;
			for (script in frameScripts)
			{
				appendScript(scriptMap, frame, script);
			}
		}
	}

	private function rebuildSceneState():Void
	{
		sceneStartFrames.resize(0);
		totalFramesValue = 0;

		if (scenesValue.length == 0)
		{
			totalFramesValue = 1;
			framesLoadedValue = 1;
			currentSceneValue = implicitScene;
		}
		else
		{
			for (scene in scenesValue)
			{
				sceneStartFrames.push(totalFramesValue + 1);
				totalFramesValue += scene != null ? scene.numFrames : 1;
			}

			if (totalFramesValue <= 0) totalFramesValue = 1;
			framesLoadedValue = totalFramesValue;
		}

		if (currentFrameGlobal < 1) currentFrameGlobal = 1;
		if (currentFrameGlobal > totalFramesValue) currentFrameGlobal = totalFramesValue;
		updateCurrentScene();
		updateFrameLabel();

		if (totalFramesValue < 2)
		{
			isPlayingValue = false;
			timeElapsed = 0.0;
		}
	}

	private function resolveFrameReference(frame:Dynamic, scene:String):Int
	{
		var resolvedScene = resolveScene(scene);
		var sceneStart = getSceneStartFrame(resolvedScene);

		if (Std.isOfType(frame, Int))
		{
			return sceneStart + cast(frame, Int) - 1;
		}

		if (Std.isOfType(frame, String))
		{
			var labelName:String = cast frame;
			for (label in resolvedScene.labels)
			{
				if (label != null && label.name == labelName)
				{
					return sceneStart + label.frame - 1;
				}
			}

			throw new LookupError("Frame label not found: " + labelName);
		}

		throw new ArgumentError("Invalid frame reference.");
	}

	private function resolveScene(name:String):Scene
	{
		if (name == null || name == "")
		{
			return currentSceneValue != null ? currentSceneValue : implicitScene;
		}

		for (scene in scenesValue)
		{
			if (scene != null && scene.name == name) return scene;
		}

		throw new LookupError("Scene not found: " + name);
	}

	private function setCurrentGlobalFrame(value:Int):Void
	{
		if (value < 1) value = 1;
		if (value > totalFramesValue) value = totalFramesValue;
		currentFrameGlobal = value;
		updateCurrentScene();
		updateFrameLabel();
	}

	private function stopInternal():Void
	{
		isPlayingValue = false;
	}

	private function updateCurrentScene():Void
	{
		if (scenesValue.length == 0)
		{
			currentSceneValue = implicitScene;
			currentLabelsValue = implicitScene.labels;
			return;
		}

		for (index in 0...scenesValue.length)
		{
			var scene = scenesValue[index];
			var startFrame = sceneStartFrames[index];
			var endFrame = startFrame + scene.numFrames - 1;
			if (currentFrameGlobal >= startFrame && currentFrameGlobal <= endFrame)
			{
				currentSceneValue = scene;
				currentLabelsValue = scene.labels;
				return;
			}
		}

		currentSceneValue = scenesValue[0];
		currentLabelsValue = currentSceneValue.labels;
	}

	private function updateFrameLabel():Void
	{
		currentLabelValue = null;
		currentFrameLabelValue = null;

		var relativeFrame = getRelativeFrame(currentFrameGlobal);
		for (label in currentLabelsValue)
		{
			if (label == null) continue;

			if (label.frame < relativeFrame)
			{
				currentLabelValue = label.name;
			}
			else if (label.frame == relativeFrame)
			{
				currentLabelValue = label.name;
				currentFrameLabelValue = label.name;
			}
			else
			{
				break;
			}
		}
	}

	private function updateSymbol():Void
	{
		if (currentFrameGlobal == lastFrameUpdate) return;

		enterFrame(currentFrameGlobal);
		lastFrameUpdate = currentFrameGlobal;

		if (movieClip != null)
		{
			movieClip.__onTimelineFrameChanged();
		}
	}

	private function get_frameRate():Null<Float>
	{
		return frameRateValue;
	}

	private function set_frameRate(value:Null<Float>):Null<Float>
	{
		frameRateValue = value != null && value > 0.0 ? value : null;
		frameTime = frameRateValue != null ? 1.0 / frameRateValue : 0.0;
		timeElapsed = 0.0;
		return frameRateValue;
	}

	private function get_scenes():Array<Scene>
	{
		return scenesValue.copy();
	}

	private function set_scenes(value:Array<Scene>):Array<Scene>
	{
		scenesValue = value != null ? value.copy() : [];
		rebuildSceneState();
		return scenesValue.copy();
	}

	private function get_scripts():Array<FrameScript>
	{
		return scriptsValue.copy();
	}

	private function set_scripts(value:Array<FrameScript>):Array<FrameScript>
	{
		scriptsValue = value != null ? value.copy() : [];
		rebuildScriptMap();
		return scriptsValue.copy();
	}

	private static function appendScript(targetMap:Map<Int, Array<MovieClip->Void>>, frame:Int, script:MovieClip->Void):Void
	{
		if (frame < 1 || script == null) return;

		var frameScripts = targetMap.get(frame);
		if (frameScripts == null)
		{
			frameScripts = [];
			targetMap.set(frame, frameScripts);
		}

		frameScripts.push(script);
	}
}
