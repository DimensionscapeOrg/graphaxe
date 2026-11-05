package support;

#if (cpp && windows && graphaxe_video_playback_tests && lime_cffi && !macro)
import gx._internal.lime.rendering.GLRenderContext;
import gx.GraphaxeConfig;
import gx.display.Sprite;
import gx.events.Event;
import gx.rendering.GLResourceOwner;
import gx.runtime.GraphaxeRuntime;
import gx.video.NativeVideo;
import gx.video.Video;
import gx.video._internal.NativeVideoRenderPath;
import gx.video._internal.NativeVideoRenderPreference;
import gx.video._internal.NativeVideoRenderSelector;
import haxe.Timer;
import lime.graphics.opengl.GL;
import lime.graphics.opengl.GL.GLObjectType;
import support.NativeRendererOwnershipOracle.NativeOwnedName;

/** Real producer-owned frames alongside recreated GX storage, never adopted. */
@:access(gx.video.NativeVideo)
@:access(gx.video.Video)
@:access(gx.rendering.GLResourceOwner)
@:access(gx._internal.lime.rendering.GLRenderContext)
@:access(lime.graphics.opengl.GLObject)
@:access(gx.runtime.GraphaxeRuntime)
class NativeVideoContextOwnershipOracle {
	public static function run(host:GLRenderContext):Dynamic {
		var previous = NativeVideoRenderSelector.preference;
		var reports:Array<Dynamic> = [], errors:Array<String> = [], checks = 0;
		var modes = [NativeVideoRenderPreference.FORCE_NATIVE_RGBA_TEXTURE,
			NativeVideoRenderPreference.FORCE_CPU_UPLOAD, NativeVideoRenderPreference.FORCE_DIRECT_YUV,
			NativeVideoRenderPreference.FORCE_GPU_COMPOSITE];
		for (mode in modes) {
			NativeVideoRenderSelector.preference = mode;
			var result = NativeRendererOwnershipOracle.runExtended(host, function(runtime, root, check)
				return createExtension(runtime, root, check, mode));
			reports.push({mode:mode, result:result}); checks += result.assertions;
			for (message in (cast result.errors:Array<String>)) errors.push(mode + ": " + message);
		}
		NativeVideoRenderSelector.preference = previous;
		var transport = checkTransportState();
		checks += transport.assertions;
		for (message in (cast transport.errors:Array<String>)) errors.push("transport: " + message);
		var physicallyRecreated = true, cycles = 0, reused = 0;
		for (report in reports) {
			if (!report.result.physicalContextLoss) physicallyRecreated = false;
			cycles += report.result.cycles; reused += report.result.reusedNames;
		}
		return {success:errors.length == 0, assertions:checks, errors:errors, profiles:reports,
			transport:transport, physicalContextLoss:physicallyRecreated, cycles:cycles, reusedNames:reused,
			scope:"Native video producer and GX recreation; no sleep/wake or audio-device loss"};
	}

	/** Shared with the combined GXE/Canvas fixture, not a second playback path. */
	public static function createExtension(runtime:GraphaxeRuntime, root:Sprite, check:(Bool, String)->Void,
		mode:NativeVideoRenderPreference, ?bounds:gx.math.Rectangle, verifyPlayback:Bool = false):support.NativeRendererOwnershipOracle.NativeOwnershipExtension {
		var player = new NativeVideo();
		player.load(Sys.getEnv("GRAPHAXE_VIDEO_TEST_FIXTURES") + "/video-noaudio.mp4");
		var sound = player.soundTransform; sound.volume = 0.35; sound.pan = 0.25; player.soundTransform = sound;
		player.currentTime = 0.5;
		if (bounds == null) bounds = new gx.math.Rectangle(72, 0, 24, 16);
		var video = new Video(bounds.width, bounds.height); video.x = bounds.x; video.y = bounds.y; video.attachNativeVideo(player);
		video.volume = 0.35; root.addChild(video);
		var before:Dynamic = null, borrowed:Dynamic = null;
		var path = switch (mode) {
			case FORCE_NATIVE_RGBA_TEXTURE: NativeVideoRenderPath.NATIVE_RGBA_TEXTURE;
			case FORCE_CPU_UPLOAD: NativeVideoRenderPath.CPU_UPLOAD;
			case FORCE_DIRECT_YUV: NativeVideoRenderPath.DIRECT_YUV;
			default: NativeVideoRenderPath.GPU_COMPOSITE;
		};
		return {
			scope:"GX and real native video across physical context replacements",
			prepareDraw:function():Void {
				var deadline = Timer.stamp() + 5;
				player.__setFrameMode(path.getFrameMode());
				do {
					player.__updatePlaybackFrame();
					player.__ensureFrameReadyForRender(runtime.getTextureGenerationContext().getTextureGeneration());
					if (player.hasFrame) return;
					Sys.sleep(0.005);
				} while (Timer.stamp() < deadline);
				throw "Timed out reading a real video frame for " + mode;
			},
			snapshot:function():Array<NativeOwnedName> {
				before = player.playback; borrowed = player.__getRGBATexture();
				if (borrowed != null) {
					check(borrowed.ptr == null, "Lime frame wrapper has no native finalizer");
					var context:GLRenderContext = cast runtime.getTextureGenerationContext();
					check(!context.resources.native.contains(borrowed), "GX does not adopt the producer's texture");
				}
				return [];
			},
			producerNames:function():Array<{id:Int, type:GLObjectType}> {
				return borrowed != null ? [{id:borrowed.id, type:TEXTURE}] : [];
			},
			checkRendered:function(pixels):Void {
				var red = pixels.getPixel32(Std.int(bounds.x + bounds.width * 0.875), Std.int(bounds.y + bounds.height * 0.125));
				var blue = pixels.getPixel32(Std.int(bounds.x + bounds.width * 0.1), Std.int(bounds.y + bounds.height * 0.875));
				check(((red >> 16) & 255) > 200 && (red & 255) < 55, "Real video red marker is visible");
				check((blue & 255) > 200 && ((blue >> 16) & 255) < 55, "Real video blue marker is visible");
			},
			checkLost:function():Void {
				check(player.__getRGBATexture() == null && !player.hasFrame, "Loss immediately invalidates the borrowed video frame");
				check(player.playback == null, "Decoder GPU resources retire at loss, before replacement allocations");
			},
			checkRestored:function():Void {
				check(player.playback != null && player.playback != before, "Recovery opens a fresh producer session");
				check(!player.isPlaying && Math.abs(player.currentTime - 0.5) < 0.02, "Paused playback position survives recovery");
				check(player.playback.gain == 0.35 && player.playback.pan == 0.25, "Gain and pan survive recovery");
				check(player.lastError == null && !player.__didReachEnd(), "Recovery is neither decode failure nor completion");
				if (verifyPlayback) {
					var start = player.currentTime, serial = player.frameSerial, deadline = Timer.stamp() + 3;
					player.play();
					do {
						player.__updatePlaybackFrame();
						player.__ensureFrameReadyForRender(runtime.getTextureGenerationContext().getTextureGeneration());
						if (player.currentTime > start + 0.05 && player.frameSerial > serial) break;
						Sys.sleep(0.005);
					} while (Timer.stamp() < deadline);
					check(player.currentTime > start + 0.05 && player.frameSerial > serial && player.isPlaying,
						"Restored video advances its clock and decodes another real frame");
					player.pause(); player.currentTime = 0.5;
				}
			},
			checkInvalidated:function():Void {
				check(player.playback == null && !player.hasFrame, "Live invalidation retires the producer against its owning context");
			},
			checkDisposed:function():Void {
				check(player.source != null && player.playback == null, "Runtime disposal releases GPU playback but preserves external source ownership");
			},
			abandon:function():Void { player.dispose(); }
		};
	}

	/** Transport semantics use a live context; physical loss is covered above. */
	static function checkTransportState():Dynamic {
		var errors:Array<String> = [], checks = 0;
		function check(ok:Bool, message:String):Void {checks++; if (!ok) errors.push(message);}
		var previous = GraphaxeRuntime.current;
		var context = new GLRenderContext();
		var owner = new GraphaxeRuntime(new GraphaxeConfig(32, 32), function() return new Sprite(), context);
		var player = new NativeVideo();
		try {
			player.load(Sys.getEnv("GRAPHAXE_VIDEO_TEST_FIXTURES") + "/video.mp4");
			var sound = player.soundTransform; sound.volume = 0; sound.pan = -0.25; player.soundTransform = sound;
			player.currentTime = 0.2; player.play(); player.__adoptRuntime(owner);
			check(player.playback.hasAudio, "Transport fixture has a real audio stream (muted)");
			var time = player.currentTime, duration = player.duration, width = player.videoWidth, height = player.videoHeight;
			owner.dispatchEvent(new Event(Event.CONTEXT_LOST));
			owner.dispatchEvent(new Event(Event.CONTEXT_LOST));
			check(player.playback == null && player.isPlaying && Math.abs(player.currentTime - time) < 0.05,
				"Repeated notification preserves playing intent and position without a decoder");
			check(player.duration == duration && player.videoWidth == width && player.videoHeight == height, "Metadata survives suspension");
			check(!owner.hasEventListener(Event.CONTEXT_LOST) && !owner.hasEventListener(Event.CONTEXT_INVALIDATING), "Suspension releases runtime listeners");
			player.pause(); player.currentTime = 0.6;
			check(!player.isPlaying && player.currentTime == 0.6 && player.playback == null, "Pause/seek while suspended do not reopen the source");
			player.__adoptRuntime(owner); player.__ensureContextGeneration(context.getTextureGeneration());
			check(!player.isPlaying && Math.abs(player.currentTime - 0.6) < 0.02, "Lazy reopen honors the updated paused seek");
			check(player.playback.gain == 0 && player.playback.pan == -0.25 && player.resourceRuntime == owner,
				"Audio settings and runtime subscription survive reopening");
			owner.invalidateContext();
			player.stop(); player.play();
			check(player.playback == null && player.currentTime == 0 && player.isPlaying, "Stop/play while suspended queue a restart at zero");
			player.__adoptRuntime(owner); player.__ensureContextGeneration(context.getTextureGeneration());
			check(player.playback != null && player.isPlaying && player.currentTime < 0.1, "Playing intent resumes on reopen");
			owner.dispatchEvent(new Event(Event.CONTEXT_LOST));
			player.dispose(); player.dispose();
			check(player.source == null && !player.isPlaying && player.currentTime == 0 && player.duration == 0, "Disposal while suspended clears deferred recovery idempotently");
			check(!owner.hasEventListener(Event.CONTEXT_LOST) && !owner.hasEventListener(Event.CONTEXT_INVALIDATING), "Disposed player retains no runtime listeners");
		} catch (error:Dynamic) errors.push(Std.string(error) + haxe.CallStack.toString(haxe.CallStack.exceptionStack()));
		player.dispose(); owner.dispose(); context.dispose();
		GraphaxeRuntime.__setCurrentRuntime(previous);
		return {success:errors.length == 0, assertions:checks, errors:errors, physicalContextLoss:false};
	}
}
#end
