package gx.video;

import gx.display.DisplayObject;
import gx.errors.ArgumentError;
import gx.errors.NotSupportedError;
import gx.events.Event;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.rendering.Projection3D;
import gx.rendering.RenderContext;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.video._internal.NativeVideoRenderPath;

#if (js && html5)
import js.Browser;
import js.html.VideoElement;
#end

/**
 * Display object that renders a video source inside the Graphaxe scene tree.
 *
 * Use this class when you want video playback to participate in transforms, alpha,
 * masking, filters, and the normal display-list lifecycle. On native targets it can
 * either manage its own {@link NativeVideo} backend or attach an externally created one.
 *
 * @event Event.COMPLETE Dispatched when non-looping playback reaches the end of the current source.
 */
class Video extends DisplayObject
{
	/** The source can't be read or decoded. Event data is the message of the decoder or the browser; COMPLETE is not dispatched. */
	public static inline final ERROR:gx.events.EventType<Event> = "videoError";
	/** Current playback position in seconds. */
	public var currentTime(get, set):Float;
	/** Total duration in seconds when known, or `0` when metadata is unavailable. */
	public var duration(get, never):Float;
	/** Returns `true` while playback is actively running. */
	public var isPlaying(get, never):Bool;
	/** When `true`, playback restarts automatically after reaching the end. */
	public var loop(default, set):Bool = false;
	/** Enables texture smoothing when the current frame is sampled. */
	public var smoothing:Bool = true;
	/** Path or asset id of the currently loaded source, or `null` when empty. */
	public var source(default, null):String;
	/** Natural source height in pixels when known. */
	public var videoHeight(get, never):Int;
	/** Natural source width in pixels when known. */
	public var videoWidth(get, never):Int;
	/** Playback volume in the range `0..1`. */
	public var volume(get, set):Float;
	/** Mutes or unmutes playback without changing `volume`. */
	public var muted(get, set):Bool;
	/**
	 * The mixer group the video's sound plays under, as a voice's would: the group's volume and mute, and its parents',
	 * apply. `null` (the default): the audio engine's master. Native targets.
	 */
	public var audioGroup(default, set):gx.audio.AudioGroup;

	#if (cpp || hl)
	/** The currently attached native backend on supported native targets. */
	public var nativeVideo(default, null):NativeVideo;
	private var ownsNativeVideo:Bool = false;
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	private var __nativePlaneTextureY:Dynamic;
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	private var __nativePlaneTextureUV:Dynamic;
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	private var __nativePlaneGeneration:Int = -1;
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	private var __nativePlaneSerial:Int = -1;
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	private var __nativePlaneWidth:Int = 0;
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	private var __nativePlaneHeight:Int = 0;
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	private var __nativeOutputTexture:Dynamic;
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	private var __nativeOutputFramebuffer:Dynamic;
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	private var __nativeOutputGeneration:Int = -1;
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	private var __nativeOutputWidth:Int = 0;
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	private var __nativeOutputHeight:Int = 0;
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	private var __nativeOutputSerial:Int = -1;
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	private var __nativeOutputPath:NativeVideoRenderPath;
	@:allow(gx._internal.lime.rendering.VulkanRenderContext)
	private var __nativeVulkanOutputTexture:Texture;
	@:allow(gx._internal.lime.rendering.VulkanRenderContext)
	private var __nativeVulkanOutputGeneration:Int = -1;
	@:allow(gx._internal.lime.rendering.VulkanRenderContext)
	private var __nativeVulkanOutputWidth:Int = 0;
	@:allow(gx._internal.lime.rendering.VulkanRenderContext)
	private var __nativeVulkanOutputHeight:Int = 0;
	@:allow(gx._internal.lime.rendering.VulkanRenderContext)
	private var __nativeVulkanOutputSerial:Int = -1;
	@:allow(gx._internal.lime.rendering.VulkanRenderContext)
	private var __nativeVulkanOutputPath:NativeVideoRenderPath;
	@:allow(gx._internal.lime.rendering.VulkanRenderContext)
	private var __nativeVulkanPlaneTextureY:Dynamic;
	@:allow(gx._internal.lime.rendering.VulkanRenderContext)
	private var __nativeVulkanPlaneTextureUV:Dynamic;
	@:allow(gx._internal.lime.rendering.VulkanRenderContext)
	private var __nativeVulkanPlaneGeneration:Int = -1;
	@:allow(gx._internal.lime.rendering.VulkanRenderContext)
	private var __nativeVulkanPlaneWidth:Int = 0;
	@:allow(gx._internal.lime.rendering.VulkanRenderContext)
	private var __nativeVulkanPlaneHeight:Int = 0;
	@:allow(gx._internal.lime.rendering.VulkanRenderContext)
	private var __nativeVulkanPlaneSerial:Int = -1;
	#end

	#if (js && html5)
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	private var __webTexture:Dynamic;
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	private var __webTextureDirty:Bool = true;
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	private var __webTextureGeneration:Int = -1;
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	private var __webTextureHeight:Int = 0;
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	private var __webTextureTime:Float = -1.0;
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	private var __webTextureWidth:Int = 0;
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	private var __webVideo:VideoElement;
	#end

	private var autoHeight:Bool;
	private var autoWidth:Bool;
	private var heightValue:Float;
	private var widthValue:Float;
	private var endedDispatched:Bool = false;
	private var reportedError:String;
	private var lastKnownRuntime:GraphaxeRuntime;
	private var mutedValue:Bool = false;
	private var volumeValue:Float = 1.0;

	/**
	 * Creates a new video display object.
	 *
	 * Passing `0` for a dimension keeps that axis in auto-size mode until the source
	 * metadata becomes available.
	 *
	 * @param width Initial display width, or `0` to use the source width automatically.
	 * @param height Initial display height, or `0` to use the source height automatically.
	 */
	public function new(width:Float = 0.0, height:Float = 0.0)
	{
		super();
		_renderKind = DisplayObject.KIND_VIDEO;
		widthValue = width > 0.0 ? width : 0.0;
		heightValue = height > 0.0 ? height : 0.0;
		autoWidth = width <= 0.0;
		autoHeight = height <= 0.0;
		addEventListener(Event.ENTER_FRAME, onEnterFrame);
	}

	/** Releases the current source, backend state, and any runtime registration. */
	public override function dispose():Void
	{
		removeEventListener(Event.ENTER_FRAME, onEnterFrame);
		close();
		super.dispose();
	}

	/**
	 * Attaches an externally managed native backend.
	 *
	 * Graphaxe does not take ownership of the supplied backend. Passing `null` detaches
	 * the current backend and clears the source reference.
	 *
	 * @param value The native backend to attach, or `null` to detach.
	 * @throws NotSupportedError When called on a non-native target.
	 */
	public function attachNativeVideo(value:NativeVideo):Void
	{
		#if (cpp || hl)
		if (nativeVideo == value) return;
		var activeRuntime = runtime != null ? runtime : lastKnownRuntime;
		if (activeRuntime != null) activeRuntime.releaseVideo(this);
		if (ownsNativeVideo && nativeVideo != null)
		{
			nativeVideo.dispose();
		}
		nativeVideo = value;
		ownsNativeVideo = false;
		if (nativeVideo == null) source = null;
		else if (nativeVideo.source != null) source = nativeVideo.source;
		endedDispatched = false;
		applyNativeVideoSettings();
		applyNaturalSize(videoWidth, videoHeight);
		invalidateNativeRenderStateCache();
		#else
		throw new NotSupportedError("Video.attachNativeVideo is only available on native targets.");
		#end
	}

	/**
	 * Stops playback and unloads the current source.
	 *
	 * This also releases any runtime bookkeeping and backend-specific render resources.
	 */
	public function close():Void
	{
		var activeRuntime = runtime != null ? runtime : lastKnownRuntime;
		if (activeRuntime != null)
		{
			activeRuntime.releaseVideo(this);
		}

		#if (cpp || hl)
		releaseNativeVideo();
		invalidateNativeRenderStateCache();
		#end

		#if (js && html5)
		if (__webVideo != null) __webVideo.pause();
		disposeWebVideo();
		#end

		source = null;
		endedDispatched = false;
		reportedError = null;
		lastKnownRuntime = null;
	}

	/**
	 * Loads a source path or asset id into the video object.
	 *
	 * @param path The path or asset id to load.
	 * @throws ArgumentError When `path` is empty.
	 * @throws NotSupportedError When the current target does not support video playback.
	 */
	public function load(path:String):Void
	{
		if (path == null || path == "")
		{
			throw new ArgumentError("Video path must not be empty.");
		}

		source = null;
		endedDispatched = false;
		reportedError = null;

		#if (cpp || hl)
		var player = ensureOwnedNativeVideo();
		player.load(path);
		source = path;
		applyNativeVideoSettings();
		applyNaturalSize(player.videoWidth, player.videoHeight);
		invalidateNativeRenderStateCache();
		#elseif (js && html5)
		source = path;
		var element = ensureWebVideo();
		element.pause();
		element.src = path;
		element.load();
		__webTextureDirty = true;
		__webTextureTime = -1.0;
		#else
		throw new NotSupportedError("Video playback is currently supported on native targets with a video backend and html5.");
		#end
	}

	/**
	 * Replaces the current source with a new one.
	 *
	 * @param path The new path or asset id to load.
	 * @param preservePlaybackState Set to `true` to restore `currentTime` and resume playback when possible.
	 * @throws ArgumentError When `path` is empty.
	 */
	public function reload(path:String, preservePlaybackState:Bool = false):Void
	{
		if (path == null || path == "")
		{
			throw new ArgumentError("Video path must not be empty.");
		}
		var resumeTime = preservePlaybackState ? currentTime : 0.0;
		var resumePlaying = preservePlaybackState ? isPlaying : false;
		close();
		load(path);
		if (preservePlaybackState)
		{
			if (resumeTime > 0.0)
			{
				currentTime = resumeTime;
			}
			if (resumePlaying)
			{
				play();
			}
		}
	}

	/** Pauses playback without changing the current position. */
	public function pause():Void
	{
		#if (cpp || hl)
		if (nativeVideo != null && nativeVideo.isPlaying) nativeVideo.pause();
		#end

		#if (js && html5)
		if (__webVideo != null) __webVideo.pause();
		#end
	}

	/**
	 * Starts or resumes playback from the current position.
	 *
	 * On HTML5, playback can still be rejected by the browser's autoplay policy. The video stays paused then, and
	 * `ERROR` isn't dispatched.
	 */
	public function play():Void
	{
		endedDispatched = false;
		reportedError = null;

		#if (cpp || hl)
		if (nativeVideo != null)
		{
			applyNativeVideoSettings();
			nativeVideo.play();
		}
		#end

		#if (js && html5)
		if (__webVideo != null)
		{
			__webVideo.loop = loop;
			__webVideo.muted = muted;
			__webVideo.volume = clampUnit(volume);
			var element = __webVideo;
			var started:js.lib.Promise<Void> = element.play();
			// A pause, another source and the autoplay policy refuse it too, and are no fault of the source
			if (started != null) started.catchError(function(error:Dynamic)
			{
				if (element == __webVideo && error != null && error.name == "NotSupportedError") reportWebError();
			});
		}
		#end
	}

	/** Stops playback and seeks back to the beginning. */
	public function stop():Void
	{
		#if (cpp || hl)
		if (nativeVideo != null) nativeVideo.stop();
		#else
		pause();
		#end
		currentTime = 0.0;
		endedDispatched = false;
	}

	public override function getLocalBounds(?out:Rectangle):Rectangle
	{
		if (out == null) out = new Rectangle();
		return out.setTo(0.0, 0.0, widthValue, heightValue);
	}

	public override function getLocalBoundsWidth():Float
	{
		return widthValue;
	}

	public override function getLocalBoundsHeight():Float
	{
		return heightValue;
	}

	@:allow(gx.rendering.Painter)
	private function __render(context:RenderContext, world:Matrix, worldAlpha:Float, ?projection:Projection3D):Void
	{
		if (widthValue <= 0.0 || heightValue <= 0.0) return;
		if (runtime != null) lastKnownRuntime = runtime;
		#if (cpp || hl)
		if (nativeVideo != null && runtime != null) nativeVideo.__adoptRuntime(runtime);
		#end
		if (projection != null) context.drawProjectedVideo(this, world, projection, worldAlpha, __getRenderBlendMode());
		else context.drawVideo(this, world, worldAlpha, __getRenderBlendMode());
	}

	private function get_currentTime():Float
	{
		#if (cpp || hl)
		if (nativeVideo != null) return nativeVideo.currentTime;
		#end
		#if (js && html5)
		if (__webVideo != null) return __webVideo.currentTime;
		#end
		return 0.0;
	}

	private function set_currentTime(value:Float):Float
	{
		var nextValue = value < 0.0 ? 0.0 : value;
		endedDispatched = false;

		#if (cpp || hl)
		if (nativeVideo != null)
		{
			nativeVideo.currentTime = nextValue;
			invalidateNativeRenderStateCache();
		}
		#end
		#if (js && html5)
		if (__webVideo != null)
		{
			__webVideo.currentTime = nextValue;
			__webTextureDirty = true;
			__webTextureTime = -1.0;
		}
		#end
		return nextValue;
	}

	private function get_duration():Float
	{
		#if (cpp || hl)
		if (nativeVideo != null) return nativeVideo.duration;
		#end
		#if (js && html5)
		if (__webVideo != null && !Math.isNaN(__webVideo.duration)) return __webVideo.duration;
		#end
		return 0.0;
	}

	private function get_isPlaying():Bool
	{
		#if (cpp || hl)
		if (nativeVideo != null) return nativeVideo.isPlaying;
		#end
		#if (js && html5)
		if (__webVideo != null) return !__webVideo.paused;
		#end
		return false;
	}

	private function get_videoWidth():Int
	{
		#if (cpp || hl)
		if (nativeVideo != null) return nativeVideo.videoWidth;
		#end
		#if (js && html5)
		if (__webVideo != null) return __webVideo.videoWidth;
		#end
		return 0;
	}

	private function get_videoHeight():Int
	{
		#if (cpp || hl)
		if (nativeVideo != null) return nativeVideo.videoHeight;
		#end
		#if (js && html5)
		if (__webVideo != null) return __webVideo.videoHeight;
		#end
		return 0;
	}

	private override function get_width():Float
	{
		return widthValue * _scaleX;
	}

	override function set_width(value:Float):Float
	{
		autoWidth = false;
		if (_scaleX != 1.0)
		{
			scaleX = 1.0;
		}
		if (widthValue != value)
		{
			widthValue = value;
			invalidateRenderState();
		}
		return value;
	}

	private override function get_height():Float
	{
		return heightValue * _scaleY;
	}

	override function set_height(value:Float):Float
	{
		autoHeight = false;
		if (_scaleY != 1.0)
		{
			scaleY = 1.0;
		}
		if (heightValue != value)
		{
			heightValue = value;
			invalidateRenderState();
		}
		return value;
	}

	private function set_loop(value:Bool):Bool
	{
		loop = value;
		#if (js && html5)
		if (__webVideo != null) __webVideo.loop = value;
		#end
		return value;
	}

	private function get_volume():Float
	{
		return volumeValue;
	}

	private function set_volume(value:Float):Float
	{
		volumeValue = clampUnit(value);
		#if (cpp || hl)
		applyNativeVideoSettings();
		#end
		#if (js && html5)
		if (__webVideo != null) __webVideo.volume = volumeValue;
		#end
		return volumeValue;
	}

	private function get_muted():Bool
	{
		return mutedValue;
	}

	private function set_audioGroup(value:gx.audio.AudioGroup):gx.audio.AudioGroup
	{
		audioGroup = value;
		#if (cpp || hl)
		applyNativeVideoSettings();
		#end
		return value;
	}

	private function set_muted(value:Bool):Bool
	{
		mutedValue = value;
		#if (cpp || hl)
		applyNativeVideoSettings();
		#end
		#if (js && html5)
		if (__webVideo != null) __webVideo.muted = value;
		#end
		return mutedValue;
	}

	private function onEnterFrame(_):Void
	{
		#if (cpp || hl)
		if (nativeVideo != null)
		{
			nativeVideo.__updatePlaybackFrame();
			// Its frames are read as it is drawn: a playing video changes the picture, so a runtime that skips
			// unchanged frames still draws it
			if (nativeVideo.__needsDraw()) invalidateRenderState();
			applyNaturalSize(nativeVideo.videoWidth, nativeVideo.videoHeight);
			if (nativeVideo.lastError != null && nativeVideo.lastError != reportedError) {
				reportedError = nativeVideo.lastError;
				dispatchEventWith(ERROR, false, reportedError);
				if (nativeVideo == null) return;
			}
			if (nativeVideo.lastError == null) reportedError = null;

			if (loop && !nativeVideo.isPlaying && nativeVideo.__didReachEnd())
			{
				nativeVideo.currentTime = 0.0;
				nativeVideo.play();
				endedDispatched = false;
				invalidateNativeRenderStateCache();
			}
			else if (!loop && !nativeVideo.isPlaying && nativeVideo.__didReachEnd() && !endedDispatched)
			{
				endedDispatched = true;
				dispatchEventWith(Event.COMPLETE);
			}
		}
		#end

		#if (js && html5)
		if (__webVideo != null && !loop && __webVideo.ended && !endedDispatched)
		{
			endedDispatched = true;
			dispatchEventWith(Event.COMPLETE);
		}
		#end
	}

	private function applyNaturalSize(width:Int, height:Int):Void
	{
		if (width <= 0 || height <= 0) return;
		var changed = false;
		if (autoWidth && widthValue != width)
		{
			widthValue = width;
			changed = true;
		}
		if (autoHeight && heightValue != height)
		{
			heightValue = height;
			changed = true;
		}
		if (changed) invalidateRenderState();
	}

	#if (cpp || hl)
	private function ensureOwnedNativeVideo():NativeVideo
	{
		if (nativeVideo == null)
		{
			attachNativeVideo(new NativeVideo());
			ownsNativeVideo = true;
		}
		return nativeVideo;
	}

	private function releaseNativeVideo():Void
	{
		if (nativeVideo == null) return;
		if (ownsNativeVideo) nativeVideo.dispose();
		nativeVideo = null;
		ownsNativeVideo = false;
	}

	private function applyNativeVideoSettings():Void
	{
		if (nativeVideo == null) return;
		var transform = nativeVideo.soundTransform;
		if (transform == null)
		{
			transform = new gx.audio.SoundTransform();
		}
		transform.volume = muted ? 0.0 : clampUnit(volume);
		nativeVideo.audioGroup = audioGroup;
		nativeVideo.soundTransform = transform;
	}

	private inline function invalidateNativeRenderStateCache():Void
	{
		var activeRuntime = runtime != null ? runtime : lastKnownRuntime;
		if (activeRuntime != null)
		{
			activeRuntime.invalidateRenderStateCache();
		}
	}

	#end

	#if (js && html5)
	private function ensureWebVideo():VideoElement
	{
		if (__webVideo != null) return __webVideo;

		__webVideo = cast Browser.document.createElement("video");
		__webVideo.setAttribute("playsinline", "");
		__webVideo.setAttribute("webkit-playsinline", "");
		__webVideo.setAttribute("crossorigin", "anonymous");
		__webVideo.preload = "auto";
		__webVideo.loop = loop;
		__webVideo.muted = muted;
		__webVideo.volume = clampUnit(volume);
		__webVideo.addEventListener("loadedmetadata", onWebLoadedMetaData);
		__webVideo.addEventListener("timeupdate", onWebTimeUpdate);
		__webVideo.addEventListener("ended", onWebEnded);
		__webVideo.addEventListener("error", onWebError);
		__webVideo.addEventListener("seeked", onWebDirtyEvent);
		__webVideo.addEventListener("playing", onWebDirtyEvent);
		__webVideo.addEventListener("pause", onWebDirtyEvent);
		return __webVideo;
	}

	private function disposeWebVideo():Void
	{
		if (__webVideo == null) return;
		__webVideo.pause();
		__webVideo.removeEventListener("loadedmetadata", onWebLoadedMetaData);
		__webVideo.removeEventListener("timeupdate", onWebTimeUpdate);
		__webVideo.removeEventListener("ended", onWebEnded);
		__webVideo.removeEventListener("error", onWebError);
		__webVideo.removeEventListener("seeked", onWebDirtyEvent);
		__webVideo.removeEventListener("playing", onWebDirtyEvent);
		__webVideo.removeEventListener("pause", onWebDirtyEvent);
		__webVideo.removeAttribute("src");
		__webVideo.load();
		__webVideo = null;
		__webTexture = null;
		__webTextureDirty = true;
		__webTextureGeneration = -1;
		__webTextureTime = -1.0;
		__webTextureWidth = 0;
		__webTextureHeight = 0;
	}

	private function onWebDirtyEvent(_):Void
	{
		__webTextureDirty = true;
	}

	private function onWebEnded(_):Void
	{
		if (!loop && !endedDispatched)
		{
			endedDispatched = true;
			dispatchEventWith(Event.COMPLETE);
		}
		__webTextureDirty = true;
	}

	private function onWebError(_):Void
	{
		reportWebError();
	}

	/** Once, whether the element says so first or what it answers to `play()`. */
	private function reportWebError():Void
	{
		if (reportedError != null) return;
		var error = __webVideo.error;
		reportedError = error != null && error.message != null && error.message != "" ? error.message : 'The browser can\'t play "$source".';
		dispatchEventWith(ERROR, false, reportedError);
	}

	private function onWebLoadedMetaData(_):Void
	{
		applyNaturalSize(__webVideo.videoWidth, __webVideo.videoHeight);
		__webTextureDirty = true;
	}

	private function onWebTimeUpdate(_):Void
	{
		__webTextureDirty = true;
	}
	#end

	private static inline function clampUnit(value:Float):Float
	{
		if (value < 0.0) return 0.0;
		if (value > 1.0) return 1.0;
		return value;
	}
}
