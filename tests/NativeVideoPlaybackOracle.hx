package;

#if ((cpp || hl) && lime_cffi && !macro)
import gx._internal.lime.rendering.GLRenderContext;
import gx.display.BlendMode;
import gx.display.Quad;
import gx.display.Sprite;
import gx.events.Event;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.runtime.GraphaxeRuntime;
import gx.runtime.Viewport;
import gx.textures.RenderTexture;
import gx.video.Video;
import gx.video._internal.NativeVideoRenderPreference;
import gx.video._internal.NativeVideoRenderSelector;
import haxe.Timer;
import lime.graphics.opengl.GL;

/** Real-file native playback across render frames, with muted audio output. */
@:access(gx.video.NativeVideo)
@:access(gx.video.Video)
@:access(gx.runtime.GraphaxeRuntime)
class NativeVideoPlaybackOracle extends Sprite
{
	var host:GraphaxeRuntime;
	var context = new GLRenderContext();
	var target = new RenderTexture(null,80,48,true,true,1);
	var marker = new Quad(3,3,0x00FF00);
	var video:Video;
	var savedPreference = NativeVideoRenderSelector.preference;
	var profiles = [
		{file:"video.mp4",mode:NativeVideoRenderPreference.AUTO},
		{file:"video.mp4",mode:NativeVideoRenderPreference.FORCE_CPU_UPLOAD},
		{file:"video.mp4",mode:NativeVideoRenderPreference.FORCE_DIRECT_YUV},
		{file:"video.mp4",mode:NativeVideoRenderPreference.FORCE_GPU_COMPOSITE},
		{file:"video-rotated.mp4",mode:NativeVideoRenderPreference.AUTO},
		{file:"video-anamorphic.mp4",mode:NativeVideoRenderPreference.AUTO},
		{file:"video-odd.mp4",mode:NativeVideoRenderPreference.FORCE_GPU_COMPOSITE},
		{file:"video-noaudio.mp4",mode:NativeVideoRenderPreference.AUTO}
	];
	var fixturesRoot:String;
	var index = -1;
	var phase = 0;
	var started = 0.0;
	var pausedTime = 0.0;
	var completeCount = 0;
	var errorCount = 0;
	var checks = 0;
	var errors:Array<String> = [];
	var finished = false;
	var results:Array<Dynamic> = [];
	var borrowed:Dynamic;
	var previousPlayback:Dynamic;
	var projection = new gx.rendering.Projection3D();
	var renderedFrames = 0;

	public function new(runtime:GraphaxeRuntime, fixtures:String)
	{
		super();host = runtime;fixturesRoot = fixtures;
		addEventListener(Event.ENTER_FRAME, advance);
	}
	public function snapshot():Dynamic return {complete:finished,success:finished && errors.length==0,assertions:checks,errors:errors,cases:results,profile:index,phase:phase};
	function check(value:Bool,message:String):Void {checks++;if(!value)throw message;}
	function releaseVideo():Void {
		if(video==null)return;
		var texture=video.nativeVideo!=null ? video.nativeVideo.__getRGBATexture() : null;
		context.releaseVideo(video);
		if(texture!=null)check(GL.isTexture(cast texture),"releasing the display surfaces does not delete a Lime-owned texture");
		video.dispose();video=null;
	}
	function next():Void
	{
		releaseVideo();index++;phase=0;completeCount=errorCount=0;started=Timer.stamp();
		if(index>=profiles.length){checkExternalOwnership();finish();return;}
		NativeVideoRenderSelector.preference=profiles[index].mode;
		video=new Video();video.muted=true;video.smoothing=false;
		video.addEventListener(Event.COMPLETE,function(_)completeCount++);
		video.addEventListener(Video.ERROR,function(_)errorCount++);
		video.load(fixturesRoot+"/"+profiles[index].file);
		check(video.source!=null && video.duration>0 && !video.isPlaying,"load is paused with duration in seconds");
		check(video.muted && video.nativeVideo.playback.gain==0,"Lime audio respects mute");
		video.volume=.5;video.muted=false;
		var sound=video.nativeVideo.soundTransform;sound.pan=.25;video.nativeVideo.soundTransform=sound;
		check(video.nativeVideo.playback.gain==.5 && video.nativeVideo.playback.pan==.25,"gain and pan map to Lime");video.muted=true;
		if(profiles[index].file=="video-rotated.mp4")check(video.videoWidth==180 && video.videoHeight==320,"rotation changes natural display bounds");
		if(profiles[index].file=="video-anamorphic.mp4")check(Math.abs(video.videoWidth-427)<=2 && video.videoHeight==180,"pixel aspect changes natural display width");
	}
	function render():Bool
	{
		video.onEnterFrame(null);
		context.beginFrame(new Viewport(0,0,80,48),new Matrix(),0x112233,1,true,target.renderTarget);
		context.pushClipRect(new Rectangle(5,5,64,36));
		var matrix=new Matrix(64/video.videoWidth,0,0,36/video.videoHeight,5,5);
		if((renderedFrames++ & 1)==0)context.drawVideo(video,matrix,1,BlendMode.NORMAL);
		else context.drawProjectedVideo(video,matrix,projection,1,BlendMode.NORMAL);
		context.popClipRect();context.drawFastQuadMesh(marker,new Matrix(1,0,0,1,74,42),1);context.endFrame();
		if(!video.nativeVideo.hasFrame)return false;
		var pixels=context.captureRenderTarget(target.renderTarget);
		check(pixels.getPixel32(0,0)==0xFF112233 && pixels.getPixel32(75,43)==0xFF00FF00,"clip and immediate UI continuation");
		if(phase==0 && profiles[index].file=="video.mp4") {
			var red=pixels.getPixel32(62,11),blue=pixels.getPixel32(11,35);
			check(((red>>16)&255)>200 && ((red>>8)&255)<55 && (red&255)<55,"red block and top-row orientation");
			check((blue&255)>200 && ((blue>>16)&255)<55 && ((blue>>8)&255)<55,"blue block and channel order");
		}
		if(phase==0 && profiles[index].file=="video-rotated.mp4") {
			var red=pixels.getPixel32(62,35),blue=pixels.getPixel32(11,11);
			check(((red>>16)&255)>200 && ((red>>8)&255)<55 && (red&255)<55,"rotated red block is bottom right");
			check((blue&255)>200 && ((blue>>16)&255)<55 && ((blue>>8)&255)<55,"rotated blue block is top left");
		}
		pixels.dispose();return true;
	}
	function advance(_:Event):Void
	{
		if(finished)return;
		try {
			if(index<0)next();
			if(finished)return;
			check(Timer.stamp()-started<15,"playback phase timed out");
			if(!render())return;
			switch(phase) {
				case 0:
					check(video.currentTime==0 && !video.isPlaying,"first paused frame is readable");
					borrowed=video.nativeVideo.__getRGBATexture();
					if(profiles[index].mode==NativeVideoRenderPreference.AUTO)check(borrowed!=null && video.__nativeOutputTexture==null,"GPU frame is borrowed, not GX-owned");
					video.play();phase=1;started=Timer.stamp();
				case 1:
					if(video.currentTime<.15)return;
					check(video.isPlaying,"Lime playback clock advances");video.pause();pausedTime=video.currentTime;phase=2;started=Timer.stamp();
				case 2:
					if(Timer.stamp()-started<.08)return;
					check(Math.abs(video.currentTime-pausedTime)<.03 && !video.isPlaying,"pause holds timeline");
					video.currentTime=.75;phase=3;started=Timer.stamp();
				case 3:
					check(Math.abs(video.currentTime-.75)<.04,"seek uses seconds and remains paused");
					video.stop();phase=4;started=Timer.stamp();
				case 4:
					check(video.currentTime==0 && !video.isPlaying,"stop seeks to beginning");
					video.reload(fixturesRoot+"/"+profiles[index].file,true);phase=5;started=Timer.stamp();
				case 5:
					check(video.currentTime==0 && !video.isPlaying,"reload preserves paused position");
					video.currentTime=video.duration-.12;video.play();phase=6;started=Timer.stamp();
				case 6:
					if(completeCount==0)return;
					check(completeCount==1 && errorCount==0 && !video.isPlaying,"completion once, separate from errors");
					video.loop=true;video.currentTime=video.duration-.1;video.play();phase=7;started=Timer.stamp();
				case 7:
					if(video.currentTime>.5)return;
					check(video.isPlaying && completeCount==1,"loop restarts without another completion");
					video.loop=false;video.pause();
					previousPlayback=video.nativeVideo.playback;
					video.nativeVideo.__ensureContextGeneration(111);phase=8;started=Timer.stamp();
				case 8:
					check(!video.isPlaying && video.nativeVideo.playback!=previousPlayback,"generation reopen replaces the playback session");
					if(profiles[index].mode==NativeVideoRenderPreference.AUTO)check(video.nativeVideo.__getRGBATexture()!=borrowed,"generation reopen replaces borrowed frame");
					var completions=completeCount;
					video.nativeVideo.playback.onError.dispatch("fixture decode failure");
					video.onEnterFrame(null);video.onEnterFrame(null);
					check(errorCount==1 && completeCount==completions,"error notified once, never reported as completion");
					var failed=false;try video.load(fixturesRoot+"/missing.mp4")catch(_:gx.errors.NotSupportedError)failed=true;
					check(failed && video.source==null && video.nativeVideo.source==null,"failed load leaves no source");
					results.push({file:profiles[index].file,mode:profiles[index].mode,success:true});next();
				default:
			}
			check(GL.getError()==GL.NO_ERROR,"no leaked GL error");
		} catch(error:Dynamic) {errors.push(index+"/"+phase+": "+Std.string(error));finish();}
		host.invalidateRenderStateCache();
	}
	function finish():Void {finished=true;releaseVideo();NativeVideoRenderSelector.preference=savedPreference;host.invalidateRenderStateCache();}
	function checkExternalOwnership():Void {
		var player=new gx.video.NativeVideo();player.load(fixturesRoot+"/video-noaudio.mp4");
		var left=new Video(),right=new Video();left.attachNativeVideo(player);right.attachNativeVideo(player);
		left.close();check(player.source!=null && right.nativeVideo==player,"closing one display does not unload a shared player");
		right.close();check(player.source!=null,"external owner retains its player after all displays detach");
		left.dispose();right.dispose();player.dispose();check(player.source==null,"external owner disposes playback explicitly");
	}
	override public function dispose():Void {finish();context.dispose();target.dispose();marker.dispose();super.dispose();}
}
#end
