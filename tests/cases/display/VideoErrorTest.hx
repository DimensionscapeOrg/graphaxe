package cases.display;

import gx.events.Event;
import gx.video.Video;
import utest.Assert;
import utest.Async;
import utest.Test;

/** A video that can't be played says so in the browser as well, once for each time it is asked to. */
@:access(gx.video.Video)
class VideoErrorTest extends Test
{
	#if (js && html5)
	static inline final NOT_A_VIDEO = "data:video/mp4;base64,AAAAAAAA";

	var errors:Array<Dynamic>;
	var unhandled:Int;
	var video:Video;

	function setup():Void
	{
		errors = [];
		unhandled = 0;
		video = new Video();
		// Else the browser refuses to play it before it has looked at it
		video.muted = true;
		video.addEventListener(Video.ERROR, (event:Event) -> errors.push(event.data));
		js.Browser.window.addEventListener("unhandledrejection", onUnhandled);
	}

	function teardown():Void
	{
		js.Browser.window.removeEventListener("unhandledrejection", onUnhandled);
		video.dispose();
	}

	function onUnhandled(event:js.html.Event):Void
	{
		unhandled++;
		event.preventDefault();
	}

	@:timeout(2000)
	public function testASourceThatIsNoVideo(async:Async):Void
	{
		video.load(NOT_A_VIDEO);
		later(async, function()
		{
			Assert.equals(1, errors.length);
			Assert.isTrue(errors[0] != null && errors[0] != "");
		});
	}

	@:timeout(2000)
	public function testPlayed(async:Async):Void
	{
		var completed = 0;
		video.addEventListener(Event.COMPLETE, _ -> completed++);
		video.load(NOT_A_VIDEO);
		video.play();
		haxe.Timer.delay(function()
		{
			Assert.equals(1, errors.length, "told by the element and by what it answered to play()");
			Assert.equals(0, unhandled);
			// It is still no video
			video.play();
			later(async, function()
			{
				Assert.equals(2, errors.length);
				Assert.equals(0, unhandled);
				Assert.equals(0, completed);
			});
		}, 300);
	}

	/** One that was let go of, or got another source, has nothing to say of the old one. */
	@:timeout(2000)
	public function testClosed(async:Async):Void
	{
		video.load(NOT_A_VIDEO);
		video.play();
		video.close();
		later(async, function()
		{
			Assert.equals(0, errors.length);
			Assert.equals(0, unhandled);
		});
	}

	/** Autoplay that the browser refuses is no fault of the video: it stays paused. */
	@:timeout(2000)
	public function testRefused(async:Async):Void
	{
		var element:Dynamic = js.Browser.document.createVideoElement();
		element.play = () -> js.lib.Promise.reject(new js.html.DOMException("not now", "NotAllowedError"));
		video.__webVideo = element;
		video.play();
		later(async, function()
		{
			Assert.equals(0, errors.length);
			Assert.equals(0, unhandled);
			Assert.isFalse(video.isPlaying);
		});
	}

	static function later(async:Async, check:Void->Void):Void
	{
		haxe.Timer.delay(function()
		{
			check();
			async.done();
		}, 200);
	}
	#else
	public function testNeedsABrowser():Void Assert.pass();
	#end
}
