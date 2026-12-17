package cases.events;

import gx.display.DisplayObject;
import gx.display.Quad;
import gx.display.Sprite;
import gx.display.Stage;
import gx.events.Event;
import gx.events.MouseEvent;
import gx.events.Pointer;
import gx.events.PointerDeviceType;
import gx.events.PointerEvent;
import gx.events.PointerPhase;
import gx.events.PointerProcessor;
import gx.events.TouchEvent;
import utest.Assert;
import utest.Test;

/**
 * Pointer, touch and mouse input as `PointerProcessor` delivers it: up the chain of objects under the pointer,
 * worked out once per pass, each object hearing a pass once, stoppable, and taking listeners added on the way.
 */
class InputEventDispatchTest extends Test
{
	private var stage:Stage;
	private var container:Sprite;
	private var quad:Quad;
	private var processor:PointerProcessor;
	private var log:Array<String>;

	public function setup():Void
	{
		stage = new Stage(200, 200);
		stage.name = "stage";
		container = new Sprite();
		container.name = "container";
		quad = new Quad(50, 50);
		quad.name = "quad";
		quad.x = 10;
		quad.y = 10;
		container.addChild(quad);
		stage.addChild(container);
		processor = new PointerProcessor(stage);
		log = [];
	}

	public function teardown():Void
	{
		processor.dispose();
	}

	private function record(label:String):Event->Void
	{
		return function(event:Event):Void
		{
			var target:DisplayObject = event.target;
			var current:DisplayObject = event.currentTarget;
			log.push(label + ":" + (target == null ? "null" : target.name) + ">" + (current == null ? "null" : current.name));
		};
	}

	private function mouse(phase:PointerPhase, x:Float, y:Float, button:Int = 0):Void
	{
		processor.enqueue(0, phase, x, y, PointerDeviceType.MOUSE, 1.0, 1.0, 1.0, button);
		processor.advanceTime(0.016);
	}

	public function testPointerEventGoesUpFromTheObjectUnderThePointer():Void
	{
		var pointers = -1;
		var found:Pointer = null;
		quad.addEventListener(PointerEvent.POINTER, function(event:PointerEvent):Void
		{
			var carried:Array<Pointer> = cast event.data;
			pointers = carried.length;
			found = event.getPointer(quad, PointerPhase.BEGAN);
		});
		quad.addEventListener(PointerEvent.POINTER, record("quad"));
		container.addEventListener(PointerEvent.POINTER, record("container"));
		stage.addEventListener(PointerEvent.POINTER, record("stage"));

		mouse(PointerPhase.BEGAN, 20, 20);
		Assert.same(["quad:quad>quad", "container:quad>container", "stage:quad>stage"], log);
		Assert.equals(1, pointers);
		Assert.notNull(found);
		Assert.equals(PointerDeviceType.MOUSE, found.deviceType);
	}

	public function testPenTiltSurvivesDispatchAndSnapshot():Void
	{
		var snapshots:Array<Pointer> = [];
		quad.addEventListener(PointerEvent.POINTER, function(event:PointerEvent):Void
		{
			var pen = event.getPointer(quad, null, 17, PointerDeviceType.PEN);
			if (pen != null) snapshots.push(pen.clone());
		});
		processor.enqueue(17, PointerPhase.BEGAN, 20, 20, PointerDeviceType.PEN, 0.5, 1, 1, -1,
			null, null, null, null, false, 0, -35);
		processor.advanceTime(0.016);
		processor.enqueue(17, PointerPhase.MOVED, 30, 30, PointerDeviceType.PEN, 0.5, 1, 1, -1,
			null, null, null, null, false, 63);
		processor.advanceTime(0.016);
		processor.enqueue(17, PointerPhase.ENDED, 30, 30, PointerDeviceType.PEN);
		processor.advanceTime(0.016);
		Assert.equals(3, snapshots.length);
		Assert.equals(0.0, snapshots[0].tiltX);
		Assert.equals(-35.0, snapshots[0].tiltY);
		Assert.equals(63.0, snapshots[1].tiltX);
		Assert.isNull(snapshots[1].tiltY);
		Assert.isNull(snapshots[2].tiltX);
		Assert.isNull(snapshots[2].tiltY);
	}

	public function testEachObjectHearsAPassOnce():Void
	{
		var quadPointer = 0;
		var containerPointer = 0;
		var quadTouch = 0;
		var touches = -1;
		quad.addEventListener(PointerEvent.POINTER, function(_:PointerEvent):Void quadPointer++);
		container.addEventListener(PointerEvent.POINTER, function(_:PointerEvent):Void containerPointer++);
		quad.addEventListener(TouchEvent.TOUCH, function(event:TouchEvent):Void
		{
			quadTouch++;
			touches = event.touches.length;
		});

		// Two fingers on the same object in one pass.
		processor.enqueue(1, PointerPhase.BEGAN, 20, 20, PointerDeviceType.TOUCH);
		processor.enqueue(2, PointerPhase.BEGAN, 30, 30, PointerDeviceType.TOUCH);
		processor.advanceTime(0.016);

		Assert.equals(1, quadPointer);
		Assert.equals(1, containerPointer);
		Assert.equals(1, quadTouch);
		Assert.equals(2, touches);

		// And again on the next pass.
		processor.enqueue(1, PointerPhase.MOVED, 22, 22, PointerDeviceType.TOUCH);
		processor.enqueue(2, PointerPhase.MOVED, 32, 32, PointerDeviceType.TOUCH);
		processor.advanceTime(0.016);
		Assert.equals(2, quadPointer);
		Assert.equals(2, containerPointer);
		Assert.equals(2, quadTouch);
	}

	public function testStopPropagationEndsThePointerChain():Void
	{
		quad.addEventListener(PointerEvent.POINTER, function(event:PointerEvent):Void
		{
			log.push("quad");
			event.stopPropagation();
		});
		quad.addEventListener(PointerEvent.POINTER, function(_:PointerEvent):Void log.push("quad again"));
		container.addEventListener(PointerEvent.POINTER, function(_:PointerEvent):Void log.push("container"));
		stage.addEventListener(PointerEvent.POINTER, function(_:PointerEvent):Void log.push("stage"));

		mouse(PointerPhase.BEGAN, 20, 20);
		Assert.same(["quad", "quad again"], log);

		// The next pass starts afresh.
		log = [];
		mouse(PointerPhase.ENDED, 20, 20);
		Assert.same(["quad", "quad again"], log);
	}

	public function testListenersChangedFurtherUpTheChainCountForTheSamePass():Void
	{
		// DropDown adds a stage listener from a pointer listener below it, and expects it to hear this very event.
		var stageListener = function(_:PointerEvent):Void log.push("stage");
		var containerListener = function(_:PointerEvent):Void log.push("container");
		container.addEventListener(PointerEvent.POINTER, containerListener);
		quad.addEventListener(PointerEvent.POINTER, function(_:PointerEvent):Void
		{
			log.push("quad");
			stage.addEventListener(PointerEvent.POINTER, stageListener);
			container.removeEventListener(PointerEvent.POINTER, containerListener);
		});

		mouse(PointerPhase.BEGAN, 20, 20);
		Assert.same(["quad", "stage"], log);

		log = [];
		mouse(PointerPhase.ENDED, 20, 20);
		Assert.same(["quad", "stage"], log);
	}

	public function testMouseButtonEventsBubbleFromTheObjectUnderThePointer():Void
	{
		container.addEventListener(MouseEvent.MOUSE_DOWN, record("down"));
		quad.addEventListener(MouseEvent.MOUSE_UP, record("up"));
		container.addEventListener(MouseEvent.CLICK, record("click"));
		var bubbles:Array<Bool> = [];
		stage.addEventListener(MouseEvent.CLICK, function(event:MouseEvent):Void bubbles.push(event.bubbles));

		mouse(PointerPhase.BEGAN, 20, 20);
		mouse(PointerPhase.ENDED, 20, 20);
		Assert.same(["down:quad>container", "up:quad>quad", "click:quad>container"], log);
		Assert.same([true], bubbles);
	}

	public function testEachMouseButtonHasEventsOfItsOwn():Void
	{
		for (type in [
			MouseEvent.MOUSE_DOWN, MouseEvent.MOUSE_UP, MouseEvent.CLICK,
			MouseEvent.MIDDLE_MOUSE_DOWN, MouseEvent.MIDDLE_MOUSE_UP, MouseEvent.MIDDLE_CLICK,
			MouseEvent.RIGHT_MOUSE_DOWN, MouseEvent.RIGHT_MOUSE_UP, MouseEvent.RIGHT_CLICK
		]) quad.addEventListener(type, function(event:MouseEvent):Void log.push(event.type));
		var expected = [
			["mouseDown", "mouseUp", "click"],
			["middleMouseDown", "middleMouseUp", "middleClick"],
			["rightMouseDown", "rightMouseUp", "rightClick"],
			[]
		];
		for (button in 0...4)
		{
			log = [];
			mouse(PointerPhase.BEGAN, 20, 20, button);
			mouse(PointerPhase.ENDED, 20, 20, button);
			Assert.same(expected[button], log);
		}
	}

	public function testRollEventsReachTheObjectsEnteredAndLeft():Void
	{
		var kept:Array<Event> = [];
		var objects:Array<DisplayObject> = [quad, container, stage];
		for (object in objects)
		{
			object.addEventListener(MouseEvent.ROLL_OVER, record("over " + object.name));
			object.addEventListener(MouseEvent.ROLL_OUT, record("out " + object.name));
			object.addEventListener(MouseEvent.ROLL_OVER, function(event:MouseEvent):Void kept.push(event));
		}

		mouse(PointerPhase.HOVER, 20, 20);
		Assert.same(["over quad:quad>quad", "over container:quad>container", "over stage:quad>stage"], log);

		// The chain hands the event back as it found it.
		Assert.equals(3, kept.length);
		Assert.isNull(kept[0].target);
		Assert.isNull(kept[0].currentTarget);

		// Out to the bare stage: the stage was never left.
		log = [];
		mouse(PointerPhase.HOVER, 150, 150);
		Assert.same(["out quad:quad>quad", "out container:quad>container"], log);
	}

	public function testAListenerThatThrowsLeavesTheInputAfterItWorking():Void
	{
		var clicks = 0;
		quad.addEventListener(MouseEvent.CLICK, function(_:MouseEvent):Void
		{
			clicks++;
			if (clicks == 1) throw "click";
		});
		quad.addEventListener(TouchEvent.TOUCH, function(event:TouchEvent):Void log.push(event.touches[0].phase));

		mouse(PointerPhase.BEGAN, 20, 20);
		processor.enqueue(0, PointerPhase.ENDED, 20, 20, PointerDeviceType.MOUSE, 1.0, 1.0, 1.0, 0);
		processor.enqueue(0, PointerPhase.BEGAN, 20, 20, PointerDeviceType.MOUSE, 1.0, 1.0, 1.0, 0);
		Assert.raises(() -> processor.advanceTime(0.016), String);
		Assert.equals(0, processor.numCurrentPointers); // the one that ended is gone all the same

		// What was queued behind it comes next, once
		processor.enqueue(1, PointerPhase.BEGAN, 30, 30, PointerDeviceType.TOUCH);
		mouse(PointerPhase.ENDED, 20, 20);
		Assert.equals(2, clicks);
		Assert.same(["began"], log);
		processor.cancelPointers();
		Assert.equals(0, processor.numCurrentPointers);
	}

	public function testACancelledPressIsNoClick():Void
	{
		for (type in [MouseEvent.MOUSE_DOWN, MouseEvent.MOUSE_UP, MouseEvent.CLICK, MouseEvent.DOUBLE_CLICK])
			quad.addEventListener(type, function(event:MouseEvent):Void log.push(event.type));

		// As when the window loses focus while the button is down
		mouse(PointerPhase.BEGAN, 20, 20);
		processor.cancelPointers();
		Assert.same(["mouseDown", "mouseUp"], log);

		log = [];
		mouse(PointerPhase.BEGAN, 20, 20);
		mouse(PointerPhase.ENDED, 20, 20);
		Assert.equals("click", log[2]);
	}

	public function testThePointerEventIsOneObjectAcrossPasses():Void
	{
		var kept:Array<PointerEvent> = [];
		quad.addEventListener(PointerEvent.POINTER, function(event:PointerEvent):Void kept.push(event));

		mouse(PointerPhase.BEGAN, 20, 20);
		mouse(PointerPhase.ENDED, 20, 20);
		Assert.equals(2, kept.length);
		Assert.equals(kept[0], kept[1]);
	}
}
