import gx.video.NativeVideo;
import gx.video.Video;

/** Full display lifecycle plus optional renderer-independent byte-frame playback. */
@:access(gx.video.NativeVideo)
class VideoDisplaySmoke {
	static function main():Void {
		var player = new NativeVideo();
		var display = new Video();
		display.attachNativeVideo(player);
		display.close();
		display.dispose();
		try {
			var args = Sys.args();
			if (args.length > 0) {
				// Byte-frame playback needs no renderer. GPU presentation is a
				// separate initialized-window test, not covered by this smoke.
				player.format = lime.media.VideoFrameFormat.RGBA;
				player.__setFrameMode(CPU_UPLOAD);
				player.soundTransform = new gx.audio.SoundTransform(0);
				player.load(args[0]);
				if (player.videoWidth <= 0 || player.videoHeight <= 0 || player.duration <= 0) throw "Missing video metadata";
				player.play();
				awaitFrame(player);
				player.pause();
				if (player.isPlaying) throw "Pause did not pause playback";
				player.currentTime = player.duration * 0.5;
				player.play();
				awaitFrame(player);
				player.stop();
				if (player.isPlaying) throw "Stop did not stop playback";
				Sys.println("Native byte-frame video playback passed: decode, pause, seek, resume, stop");
			}
		} catch (error:Dynamic) {
			player.dispose();
			Sys.println(Std.string(error));
			Sys.exit(1);
		}
		player.dispose();
		Sys.println("Native video display lifecycle passed");
	}

	static function awaitFrame(player:NativeVideo):Void {
		var deadline = haxe.Timer.stamp() + 5;
		while (haxe.Timer.stamp() < deadline) {
			player.__updatePlaybackFrame();
			player.__ensureFrameReadyForRender(0);
			var pixels = player.__getRGBAFrameView();
			if (pixels != null && pixels.length == player.__getFrameWidth() * player.__getFrameHeight() * 4) return;
			if (player.lastError != null) throw player.lastError;
			Sys.sleep(0.005);
		}
		throw "Timed out waiting for a decoded video frame";
	}
}
