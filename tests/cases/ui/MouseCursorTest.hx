package cases.ui;

import gx.display.BitmapData;
import gx.ui.Mouse;
import gx.ui.MouseCursor;
import lime.graphics.Image;
import lime.ui.MouseCursor as LimeMouseCursor;
import utest.Assert;
import utest.Test;

/** A cursor that is a picture is given to the window, once. */
@:access(gx.ui.Mouse)
class MouseCursorTest extends Test {
	var window:CursorWindow;

	public function setup():Void {
		Mouse.reset();
		window = CursorWindow.make();
	}

	public function teardown():Void Mouse.reset();

	public function testAPictureIsGivenToTheWindowOnce():Void {
		var arrow = new BitmapData(16, 16), hand = new BitmapData(16, 16);
		for (_ in 0...3) Mouse.show(MouseCursor.CUSTOM(arrow, 3, 1), window);
		Assert.same(["picture 3 1", "CUSTOM", "CUSTOM"], window.take());
		Assert.equals(arrow.image, window.picture);
		// Another picture, or another point in the same one
		Mouse.show(MouseCursor.CUSTOM(hand, 3, 1), window);
		Assert.equals(hand.image, window.picture);
		Mouse.show(MouseCursor.CUSTOM(hand, 0, 0), window);
		Assert.same(["picture 3 1", "picture 0 0"], window.take());
		// Back to it from one of the system's
		Mouse.show(MouseCursor.TEXT, window);
		Mouse.show(MouseCursor.CUSTOM(hand, 0, 0), window);
		Assert.same(["TEXT", "CUSTOM"], window.take());
		// Over another window
		var other = CursorWindow.make();
		Mouse.show(MouseCursor.CUSTOM(hand, 0, 0), other);
		Assert.same(["picture 0 0"], other.take());
		Mouse.show(MouseCursor.CUSTOM(hand, 0, 0), window);
		// Set again, with something else drawn on it
		Mouse.cursor = MouseCursor.CUSTOM(hand, 0, 0);
		Mouse.show(Mouse.cursor, window);
		Assert.same(["picture 0 0", "picture 0 0"], window.take());
	}

	public function testWhereItCannotBeHadTheDefaultShows():Void {
		window.makes = false;
		var arrow = new BitmapData(16, 16);
		for (_ in 0...2) Mouse.show(MouseCursor.CUSTOM(arrow, 3, 1), window);
		Assert.same(["picture 3 1", "DEFAULT", "DEFAULT"], window.take());
		Mouse.show(MouseCursor.CUSTOM(null, 0, 0), window);
		arrow.dispose();
		Mouse.show(MouseCursor.CUSTOM(arrow, 0, 0), window);
		Assert.same(["DEFAULT", "DEFAULT"], window.take());
	}
}

private class CursorWindow extends lime.ui.Window {
	public var picture:Image;
	public var makes:Bool;

	var told:Array<String>;

	/** With no window of the system's behind it. */
	public static function make():CursorWindow {
		var window = Type.createEmptyInstance(CursorWindow);
		window.makes = true;
		window.told = [];
		return window;
	}

	public function take():Array<String> return told.splice(0, told.length);

	override public function setCustomCursor(image:Image, hotSpotX:Int = 0, hotSpotY:Int = 0):Bool {
		picture = image;
		told.push('picture $hotSpotX $hotSpotY');
		return makes;
	}

	override function set_cursor(value:LimeMouseCursor):LimeMouseCursor {
		told.push(switch (value) {
			case CUSTOM: "CUSTOM";
			case TEXT: "TEXT";
			case _: "DEFAULT";
		});
		return value;
	}
}
