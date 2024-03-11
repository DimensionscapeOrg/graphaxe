package cases.events;

import gx.events.DragDropEvent;
import gx.events.DragDropFile;
import gx.events.EnterFrameEvent;
import gx.events.FileDropEvent;
import gx.events.ResizeEvent;
import gx.events.UncaughtErrorEvent;
import gx.events.UncaughtErrorPhase;
import haxe.Exception;
import utest.Assert;
import utest.Test;

class TypedEventTest extends Test
{
	public function testDragDropEventsCopyPayloadsAndExposeConvenienceAccessors():Void
	{
		var files = [
			new DragDropFile("first.txt", "C:/drop/first.txt", "text/plain", 12, 345),
			null,
			new DragDropFile("second.txt", "", "text/plain", 34, 678)
		];
		var uriList = ["https://graphaxe.dev"];
		var nativeData = { source: "shell" };
		var event = new DragDropEvent(DragDropEvent.DROP, files, "hello", "<b>hello</b>", uriList, nativeData);
		var fileDrop = new FileDropEvent("C:/drop/first.txt", files, nativeData);

		files.push(new DragDropFile("third.txt", "C:/drop/third.txt"));
		uriList.push("https://example.com");

		Assert.isTrue(event.hasFiles);
		Assert.isTrue(event.hasText);
		Assert.isTrue(event.hasHtml);
		Assert.isTrue(event.hasUriList);
		Assert.equals(3, event.files.length);
		Assert.same(["https://graphaxe.dev"], event.uriList);
		Assert.same(["C:/drop/first.txt"], event.paths);
		Assert.equals("first.txt", event.primaryFile.name);
		Assert.equals(nativeData, event.nativeData);

		Assert.equals(FileDropEvent.DROP_FILE, fileDrop.type);
		Assert.equals("C:/drop/first.txt", fileDrop.path);
		Assert.isTrue(fileDrop.hasFiles);
		Assert.equals("first.txt", fileDrop.primaryFile.name);
	}

	public function testSimpleTypedEventsExposePayloadState():Void
	{
		var resize = new ResizeEvent(800, 600, 2.0);
		var enterFrame = new EnterFrameEvent(0.25);
		var error = new Exception("boom");
		var uncaught = new UncaughtErrorEvent(error, UncaughtErrorPhase.RENDER);

		Assert.equals(ResizeEvent.RESIZE, resize.type);
		Assert.floatEquals(800, resize.width);
		Assert.floatEquals(600, resize.height);
		Assert.floatEquals(2.0, resize.pixelRatio);

		Assert.equals(EnterFrameEvent.ENTER_FRAME, enterFrame.type);
		Assert.floatEquals(0.25, enterFrame.passedTime);
		Assert.floatEquals(0.25, enterFrame.data);

		Assert.equals(UncaughtErrorEvent.UNCAUGHT_ERROR, uncaught.type);
		Assert.equals(error, uncaught.error);
		Assert.equals(error, uncaught.data);
		Assert.equals(UncaughtErrorPhase.RENDER, uncaught.phase);
		Assert.isFalse(uncaught.handled);

		uncaught.preventDefault();
		Assert.isTrue(uncaught.handled);

		uncaught = new UncaughtErrorEvent(error, UncaughtErrorPhase.STARTUP);
		uncaught.handle();
		Assert.isTrue(uncaught.handled);
	}
}
