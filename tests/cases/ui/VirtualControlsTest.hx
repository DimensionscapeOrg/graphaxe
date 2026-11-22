package cases.ui;

import gx.display.DisplayObject;
import gx.display.Quad;
import gx.display.Stage;
import gx.events.Event;
import gx.events.PointerDeviceType;
import gx.events.PointerPhase;
import gx.events.PointerProcessor;
import gx.ui.ControlState;
import gx.ui.Theme;
import gx.ui.VirtualButton;
import gx.ui.VirtualDPad;
import gx.ui.VirtualDPadDirection;
import gx.ui.VirtualStick;
import utest.Assert;
import utest.Test;

/**
 * On-screen controls driven by pointers as `PointerProcessor` delivers them: touches by id, several at once, the
 * mouse's left button, and pointers that slide off a control while held.
 */
class VirtualControlsTest extends Test
{
	private var stage:Stage;
	private var processor:PointerProcessor;
	private var dpad:VirtualDPad;
	private var button:VirtualButton;

	public function setup():Void
	{
		stage = new Stage(400, 300);
		processor = new PointerProcessor(stage);
		// D-pad 144 across at (0, 100): centre (72, 172). Button 64 across at (300, 200): centre (332, 232).
		dpad = new VirtualDPad();
		dpad.y = 100;
		stage.addChild(dpad);
		button = new VirtualButton();
		button.x = 300;
		button.y = 200;
		stage.addChild(button);
	}

	public function teardown():Void
	{
		processor.dispose();
		stage.dispose();
	}

	private function touch(id:Int, phase:PointerPhase, x:Float, y:Float):Void
	{
		processor.enqueue(id, phase, x, y, PointerDeviceType.TOUCH);
	}

	private function mouse(phase:PointerPhase, x:Float, y:Float, button:Int = 0):Void
	{
		processor.enqueue(0, phase, x, y, PointerDeviceType.MOUSE, 1.0, 1.0, 1.0, button);
	}

	private function advance():Void
	{
		processor.advanceTime(0.016);
	}

	private static function counter(target:DisplayObject):{count:Int}
	{
		var result = {count: 0};
		target.addEventListener(Event.CHANGE, function(_) result.count++);
		return result;
	}

	public function testDPadGivesTheDirectionOfTheThumbFromItsCentre():Void
	{
		Assert.equals(144.0, dpad.width);
		var changes = counter(dpad);
		touch(1, PointerPhase.BEGAN, 72, 120);
		advance();
		Assert.equals(VirtualDPadDirection.UP, dpad.direction);
		touch(1, PointerPhase.MOVED, 130, 180);
		advance();
		Assert.equals(VirtualDPadDirection.RIGHT, dpad.direction);
		touch(1, PointerPhase.MOVED, 60, 230);
		advance();
		Assert.equals(VirtualDPadDirection.DOWN, dpad.direction);
		touch(1, PointerPhase.MOVED, 10, 160);
		advance();
		Assert.equals(VirtualDPadDirection.LEFT, dpad.direction);
		Assert.equals(4, changes.count);
	}

	public function testDPadKeepsItsDirectionWhileHeldAndOffThePad():Void
	{
		touch(1, PointerPhase.BEGAN, 130, 172);
		advance();
		advance();
		advance();
		Assert.equals(VirtualDPadDirection.RIGHT, dpad.direction, "held without moving");
		touch(1, PointerPhase.MOVED, 260, 180);
		advance();
		Assert.equals(VirtualDPadDirection.RIGHT, dpad.direction, "slid past the pad's edge");
		touch(1, PointerPhase.MOVED, 72, 20);
		advance();
		Assert.equals(VirtualDPadDirection.UP, dpad.direction, "still steering from outside");
		touch(1, PointerPhase.ENDED, 72, 20);
		advance();
		Assert.equals(VirtualDPadDirection.NONE, dpad.direction, "lifted");
		Assert.isFalse(dpad.isHeld);
	}

	public function testDPadDeadZoneAndDiagonals():Void
	{
		touch(1, PointerPhase.BEGAN, 76, 168);
		advance();
		Assert.equals(VirtualDPadDirection.NONE, dpad.direction, "in the dead zone");
		Assert.isTrue(dpad.isHeld);
		touch(1, PointerPhase.MOVED, 22, 122);
		advance();
		Assert.equals(VirtualDPadDirection.LEFT, dpad.direction, "a diagonal picks one of four by default");
		dpad.diagonals = true;
		Assert.equals(VirtualDPadDirection.UP | VirtualDPadDirection.LEFT, dpad.direction, "diagonals: both");
		Assert.isTrue(dpad.direction.has(VirtualDPadDirection.UP) && dpad.direction.has(VirtualDPadDirection.LEFT));
		Assert.equals(-1, dpad.direction.getX());
		Assert.equals(-1, dpad.direction.getY());
		touch(1, PointerPhase.MOVED, 72, 120);
		advance();
		Assert.equals(VirtualDPadDirection.UP, dpad.direction, "straight up is one direction");
	}

	public function testMoveAndAttackAtOnce():Void
	{
		touch(1, PointerPhase.BEGAN, 72, 120);
		touch(2, PointerPhase.BEGAN, 332, 232);
		advance();
		Assert.equals(VirtualDPadDirection.UP, dpad.direction);
		Assert.isTrue(button.isDown);

		touch(1, PointerPhase.MOVED, 130, 172);
		advance();
		Assert.equals(VirtualDPadDirection.RIGHT, dpad.direction);
		Assert.isTrue(button.isDown, "moving the D-pad thumb leaves the button down");

		touch(2, PointerPhase.ENDED, 332, 232);
		advance();
		Assert.isFalse(button.isDown);
		Assert.equals(VirtualDPadDirection.RIGHT, dpad.direction, "lifting the attack thumb leaves the pad held");

		touch(3, PointerPhase.BEGAN, 330, 230);
		advance();
		Assert.isTrue(button.isDown, "a new touch on the button");
		touch(1, PointerPhase.ENDED, 130, 172);
		advance();
		Assert.equals(VirtualDPadDirection.NONE, dpad.direction);
		Assert.isTrue(button.isDown);
	}

	public function testASecondTouchOnThePadIsIgnored():Void
	{
		touch(1, PointerPhase.BEGAN, 72, 120);
		advance();
		touch(2, PointerPhase.BEGAN, 72, 230);
		advance();
		Assert.equals(VirtualDPadDirection.UP, dpad.direction);
		touch(2, PointerPhase.ENDED, 72, 230);
		advance();
		Assert.equals(VirtualDPadDirection.UP, dpad.direction, "the ignored touch lifting changes nothing");
	}

	public function testButtonStaysDownUntilItsLastTouchLifts():Void
	{
		var changes = counter(button);
		touch(4, PointerPhase.BEGAN, 310, 210);
		advance();
		touch(5, PointerPhase.BEGAN, 350, 250);
		advance();
		Assert.isTrue(button.isDown);
		Assert.equals(1, changes.count, "down once");
		touch(4, PointerPhase.MOVED, 100, 20);
		advance();
		Assert.isTrue(button.isDown, "sliding off does not cancel");
		touch(4, PointerPhase.ENDED, 100, 20);
		advance();
		Assert.isTrue(button.isDown, "one touch still holds it");
		touch(5, PointerPhase.ENDED, 350, 250);
		advance();
		Assert.isFalse(button.isDown);
		Assert.equals(2, changes.count, "up once");
	}

	public function testATouchThatBeganElsewhereDoesNotPressIt():Void
	{
		touch(1, PointerPhase.BEGAN, 200, 50);
		advance();
		touch(1, PointerPhase.MOVED, 332, 232);
		advance();
		Assert.isFalse(button.isDown);
	}

	public function testTheMouseLeftButtonWorksTheControls():Void
	{
		mouse(PointerPhase.HOVER, 330, 230, -1);
		advance();
		mouse(PointerPhase.BEGAN, 330, 230, 2);
		advance();
		Assert.isFalse(button.isDown, "right button");
		mouse(PointerPhase.ENDED, 330, 230, 2);
		advance();
		mouse(PointerPhase.BEGAN, 330, 230, 0);
		advance();
		Assert.isTrue(button.isDown, "left button");
		mouse(PointerPhase.ENDED, 330, 230, 0);
		advance();
		Assert.isFalse(button.isDown);

		mouse(PointerPhase.BEGAN, 72, 230, 0);
		advance();
		Assert.equals(VirtualDPadDirection.DOWN, dpad.direction);
		mouse(PointerPhase.MOVED, 0, 172, 0);
		advance();
		Assert.equals(VirtualDPadDirection.LEFT, dpad.direction);
		mouse(PointerPhase.ENDED, 0, 172, 0);
		advance();
		Assert.equals(VirtualDPadDirection.NONE, dpad.direction);
	}

	/**
	 * Lime's HTML5 backend also sends mouse events for the first touch, so that touch reaches the stage as a touch
	 * pointer and a mouse pointer at once. A control must act on it once.
	 */
	public function testTheMouseCopyOfTheFirstTouchActsOnce():Void
	{
		var buttonChanges = counter(button);
		var padChanges = counter(dpad);
		touch(1, PointerPhase.BEGAN, 332, 232);
		mouse(PointerPhase.BEGAN, 332, 232);
		advance();
		Assert.isTrue(button.isDown);
		Assert.equals(1, buttonChanges.count, "down once");
		touch(1, PointerPhase.ENDED, 332, 232);
		mouse(PointerPhase.ENDED, 332, 232);
		advance();
		Assert.isFalse(button.isDown);
		Assert.equals(2, buttonChanges.count, "up once");

		touch(2, PointerPhase.BEGAN, 72, 120);
		mouse(PointerPhase.BEGAN, 72, 120);
		advance();
		touch(2, PointerPhase.MOVED, 130, 172);
		mouse(PointerPhase.MOVED, 130, 172);
		advance();
		Assert.equals(VirtualDPadDirection.RIGHT, dpad.direction);
		touch(2, PointerPhase.ENDED, 130, 172);
		mouse(PointerPhase.ENDED, 130, 172);
		advance();
		Assert.equals(VirtualDPadDirection.NONE, dpad.direction);
		Assert.equals(3, padChanges.count, "up, right, none");
	}

	public function testDisablingOrRemovingLetsGo():Void
	{
		touch(1, PointerPhase.BEGAN, 72, 120);
		touch(2, PointerPhase.BEGAN, 332, 232);
		advance();
		var changes = counter(button);
		button.enabled = false;
		Assert.isFalse(button.isDown);
		Assert.equals(1, changes.count);
		touch(2, PointerPhase.ENDED, 332, 232);
		advance();
		touch(3, PointerPhase.BEGAN, 332, 232);
		advance();
		Assert.isFalse(button.isDown, "disabled");

		dpad.removeFromParent();
		Assert.equals(VirtualDPadDirection.NONE, dpad.direction);
		Assert.isFalse(dpad.isHeld);
		dpad.dispose();
	}

	public function testStickGivesAnAxisFromTheThumbsOffset():Void
	{
		var stick = new VirtualStick();
		stick.x = 200;
		stick.y = 100;
		stick.deadZone = 0.0;
		stage.addChild(stick);
		// 144 across, knob 64: radius 40, centre (272, 172).
		Assert.floatEquals(40.0, stick.radius);
		var changes = counter(stick);
		touch(7, PointerPhase.BEGAN, 292, 172);
		advance();
		Assert.floatEquals(0.5, stick.axisX);
		Assert.floatEquals(0.0, stick.axisY);
		touch(7, PointerPhase.MOVED, 272, 72);
		advance();
		Assert.floatEquals(0.0, stick.axisX);
		Assert.floatEquals(-1.0, stick.axisY, "limited to 1 past the radius");
		touch(7, PointerPhase.ENDED, 272, 72);
		advance();
		Assert.floatEquals(0.0, stick.axisY, "recentred");
		Assert.equals(3, changes.count);

		stick.deadZone = 0.5;
		touch(8, PointerPhase.BEGAN, 282, 172);
		advance();
		Assert.floatEquals(0.0, stick.axisX, "inside the dead zone");
		touch(8, PointerPhase.MOVED, 302, 172);
		advance();
		Assert.floatEquals(0.5, stick.axisX, "rescaled past it");
		touch(8, PointerPhase.MOVED, 312, 172);
		advance();
		Assert.floatEquals(1.0, stick.axisX, "still reaches 1");
		touch(8, PointerPhase.ENDED, 312, 172);
		advance();
	}

	public function testFloatingStickCentresWhereTheThumbLands():Void
	{
		var stick = new VirtualStick();
		stick.x = 200;
		stick.y = 100;
		stick.deadZone = 0.0;
		stick.floating = true;
		stage.addChild(stick);
		touch(1, PointerPhase.BEGAN, 230, 130);
		advance();
		Assert.floatEquals(0.0, stick.axisX);
		touch(1, PointerPhase.MOVED, 230, 150);
		advance();
		Assert.floatEquals(0.5, stick.axisY);
	}

	public function testStickAndDPadAndButtonTogether():Void
	{
		var stick = new VirtualStick();
		stick.x = 150;
		stick.y = 100;
		stick.deadZone = 0.0;
		stage.addChild(stick);
		// Centre (222, 172), clear of the D-pad and the button.
		touch(1, PointerPhase.BEGAN, 72, 120);
		touch(2, PointerPhase.BEGAN, 202, 172);
		touch(3, PointerPhase.BEGAN, 332, 232);
		advance();
		Assert.equals(VirtualDPadDirection.UP, dpad.direction);
		Assert.floatEquals(-0.5, stick.axisX);
		Assert.isTrue(button.isDown);
		touch(2, PointerPhase.MOVED, 222, 192);
		touch(1, PointerPhase.MOVED, 72, 230);
		advance();
		Assert.floatEquals(0.5, stick.axisY);
		Assert.equals(VirtualDPadDirection.DOWN, dpad.direction);
		Assert.isTrue(button.isDown);
	}

	public function testThemesAndPlainSkins():Void
	{
		Assert.notNull(button.skinFactory, "the default theme gives a button skin");
		Assert.notNull(dpad.skinFactory, "and a D-pad skin");

		GameTheme.buttons = 0;
		var themed = new VirtualButton(false);
		themed.theme = new GameTheme();
		themed.applyCurrentTheme();
		Assert.isTrue(GameTheme.buttons > 0, "a theme's styleVirtualButton hook styles it");

		var plainUp = new Quad(80, 80, 0x00FF00);
		var plainDown = new Quad(80, 80, 0xFF0000);
		var plain = new VirtualButton(false);
		plain.skinFactory = state -> state == ControlState.DOWN ? plainDown : plainUp;
		plain.x = 150;
		stage.addChild(plain);
		Assert.equals(80.0, plain.width, "measured from its skin");
		Assert.equals(plain, plainUp.parent.parent);
		touch(1, PointerPhase.BEGAN, 160, 10);
		advance();
		Assert.isTrue(plain.isDown);
		Assert.equals(plain, plainDown.parent.parent, "down skin shown");
		Assert.isNull(plainUp.parent);

		var region = new VirtualButton(false);
		region.setSize(100, 40);
		region.x = 150;
		region.y = 250;
		stage.addChild(region);
		Assert.isNull(region.skinFactory, "no skin: an invisible region");
		touch(2, PointerPhase.BEGAN, 200, 270);
		advance();
		Assert.isTrue(region.isDown, "a touch in the region presses it");
	}
}

private class GameTheme extends Theme
{
	public static var buttons:Int = 0;

	override public function styleVirtualButton(button:VirtualButton):Void
	{
		buttons++;
	}

	override public function styleVirtualDPad(dpad:VirtualDPad):Void {}
}
