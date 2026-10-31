package gx.video;

import gx.audio.SoundTransform;
import gx.errors.ArgumentError;
import gx.errors.NotSupportedError;
import gx.math.Matrix;
import gx.video._internal.NativeVideoFrameMode;
import gx.video._internal.NativeVideoSourceResolver;
import gx.video._internal.NativeVideoSurfaceKind;
import lime.media.VideoFrame;
import lime.media.VideoFrameFormat;
import lime.media.VideoSource;
import lime.utils.UInt8Array;

/** Native playback adapter. Lime owns decoding, audio, clocks and decoder textures. */
@:allow(gx.video.Video)
@:allow(gx._internal.lime.rendering.GLRenderContext)
@:allow(gx._internal.lime.rendering.VulkanRenderContext)
class NativeVideo
{
	public static var isSupported(get, never):Bool;
	/** Playback position in seconds (Lime uses milliseconds). */
	public var currentTime(get, set):Float;
	public var duration(get, never):Float;
	public var isPlaying(get, never):Bool;
	public var lastAutoPauseReason(default, null):String;
	/** Last decode error; an error is not a successful completion. */
	public var lastError(default, null):String;
	public var soundTransform(get, set):SoundTransform;
	public var source(default, null):String;
	/** Natural display dimensions, including pixel aspect ratio and rotation. */
	public var videoWidth(get, never):Int;
	public var videoHeight(get, never):Int;

	private var playback:VideoSource;
	private var frame = new VideoFrame();
	private var frameMode = NativeVideoFrameMode.NATIVE_RGBA_TEXTURE;
	private var format:VideoFrameFormat = VideoFrameFormat.TEXTURE;
	private var hasFrame = false;
	private var readPending = true;
	private var ended = false;
	private var frameSerial = 0;
	private var sourceContextGeneration = -1;
	private var sourceTextureWidth = 0;
	private var sourceTextureHeight = 0;
	private var transformValue = new SoundTransform();
	private var yView:UInt8Array;
	private var uvView:UInt8Array;
	private var orientation = new Matrix();

	public function new() {}
	public function dispose():Void unload(true);

	public function load(path:String):Void
	{
		if (path == null || path == "") throw new ArgumentError("NativeVideo path must not be empty.");
		if (!isSupported) throw new NotSupportedError("Lime video playback is unavailable on this target.");
		unload();
		var next = new VideoSource();
		try
		{
			if (!next.open(NativeVideoSourceResolver.resolve(path), format) || !next.hasVideo)
				throw new NotSupportedError("Cannot decode video: " + path);
		}
		catch (error:Dynamic) { next.dispose(); throw error; }
		playback = next;
		source = path;
		sourceTextureWidth = next.width;
		sourceTextureHeight = next.height;
		next.onComplete.add(function() { if (playback == next) ended = true; });
		next.onError.add(function(message:String) {
			if (playback == next) {lastError = message; lastAutoPauseReason = "decode-error"; ended = false;}
		});
		applySoundTransform();
	}

	public function play():Void
	{
		if (playback == null) return;
		ended = false; lastError = null; lastAutoPauseReason = null;
		applySoundTransform(); playback.play(); readPending = true;
	}
	public function pause():Void { if (playback != null) playback.pause(); }
	public function stop():Void { if (playback != null) playback.stop(); invalidateFrame(); ended = false; }

	/** Reopen the Lime-owned audio session after GX resets the shared audio device. */
	public function recoverAudioDevice():Bool
	{
		if (playback == null) return false;
		reopen(format);
		return true;
	}

	public function unload(_dispose:Bool = false):Void
	{
		var old = playback;
		playback = null; source = null;
		invalidateFrame(); sourceContextGeneration = -1;
		sourceTextureWidth = sourceTextureHeight = 0;
		ended = false; lastError = lastAutoPauseReason = null;
		if (old != null) old.dispose();
	}

	private function reopen(nextFormat:VideoFrameFormat):Void
	{
		var path = source;
		if (path == null) {format = nextFormat; return;}
		var time = currentTime, resume = isPlaying, complete = ended;
		format = nextFormat;
		load(path);
		if (time > 0) currentTime = time;
		if (resume) play(); else ended = complete;
	}

	private function invalidateFrame():Void
	{
		hasFrame = false; readPending = true; frameSerial++;
		frame = new VideoFrame(); yView = uvView = null;
	}
	private function __didReachEnd():Bool return ended;
	private function __updatePlaybackFrame():Void {readPending = true;}
	private function __ensureContextGeneration(generation:Int):Void
	{
		if (sourceContextGeneration >= 0 && sourceContextGeneration != generation) reopen(format);
		sourceContextGeneration = generation;
	}
	private function __setFrameMode(value:NativeVideoFrameMode):Void {frameMode = value;}
	private function __ensureFrameReadyForRender(generation:Int):Void
	{
		__ensureContextGeneration(generation);
		var requested = switch (frameMode) {
			case CPU_UPLOAD: VideoFrameFormat.RGBA;
			case CPU_YUV_UPLOAD, GPU_SURFACE: VideoFrameFormat.NV12;
			default: VideoFrameFormat.TEXTURE;
		};
		if (requested != format) {reopen(requested); sourceContextGeneration = generation;}
		if (playback == null || !readPending) return;
		readPending = false;
		if (!playback.readFrame(frame)) return;
		hasFrame = true; frameSerial++;
		sourceTextureWidth = frame.width; sourceTextureHeight = frame.height;
		if (frame.format == VideoFrameFormat.NV12) {
			yView = new UInt8Array(frame.data.buffer, frame.data.byteOffset, frame.chromaOffset);
			uvView = new UInt8Array(frame.data.buffer, frame.data.byteOffset + frame.chromaOffset, frame.chromaWidth * 2 * frame.chromaHeight);
		}
	}
	private function __getFrameSerial():Int return frameSerial;
	private function __getFrameWidth():Int return sourceTextureWidth;
	private function __getFrameHeight():Int return sourceTextureHeight;
	private function __getColorMatrix():lime.media.VideoColorMatrix return frame.colorMatrix;
	private function __isFullRange():Bool return frame.fullRange;
	private function __getRGBAFrameView():UInt8Array return hasFrame && frame.format == VideoFrameFormat.RGBA ? frame.data : null;
	private function __getYFrameView():UInt8Array return hasFrame && frame.format == VideoFrameFormat.NV12 ? yView : null;
	private function __getUVFrameView():UInt8Array return hasFrame && frame.format == VideoFrameFormat.NV12 ? uvView : null;
	private function __getRGBATexture():Dynamic
	{
		#if (lime_opengl || lime_opengles)
		return hasFrame && frame.format == VideoFrameFormat.TEXTURE ? frame.texture : null;
		#else
		return null;
		#end
	}
	private function __getSurfaceKind():Int return NativeVideoSurfaceKind.GL_RGBA_TEXTURE;
	private function __getRotation():Int return playback != null ? playback.rotation : 0;
	private function __frameTransform(world:Matrix, width:Float, height:Float):Matrix
	{
		switch (__getRotation()) {
			case 90: orientation.setTo(0, 1, -1, 0, width, 0);
			case 180: orientation.setTo(-1, 0, 0, -1, width, height);
			case 270: orientation.setTo(0, -1, 1, 0, 0, height);
			default: return world;
		}
		Matrix.multiply(world, orientation, orientation);
		return orientation;
	}
	private function applySoundTransform():Void
	{
		if (playback == null) return;
		if (playback.gain != transformValue.volume) playback.gain = transformValue.volume;
		if (playback.pan != transformValue.pan) playback.pan = transformValue.pan;
	}
	private static function get_isSupported():Bool
	{
		#if (cpp || hl)
		return VideoSource.isSupported;
		#else
		return false;
		#end
	}
	private function get_currentTime():Float return playback != null ? playback.currentTime / 1000.0 : 0;
	private function set_currentTime(value:Float):Float
	{
		if (!Math.isFinite(value) || value < 0) value = 0;
		if (playback != null) playback.currentTime = Std.int(value * 1000);
		invalidateFrame(); ended = false; return value;
	}
	private function get_duration():Float return playback != null ? playback.length / 1000.0 : 0;
	private function get_isPlaying():Bool return playback != null && playback.playing;
	private function get_videoWidth():Int return playback != null ? playback.displayWidth : sourceTextureWidth;
	private function get_videoHeight():Int return playback != null ? playback.displayHeight : sourceTextureHeight;
	private function get_soundTransform():SoundTransform return transformValue.clone();
	private function set_soundTransform(value:SoundTransform):SoundTransform
	{
		transformValue = value != null ? value.clone() : new SoundTransform(); applySoundTransform(); return value;
	}
}
