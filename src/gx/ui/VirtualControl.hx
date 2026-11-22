package gx.ui;

import gx.display.DisplayObject;
import gx.events.Event;
import gx.events.Pointer;
import gx.events.PointerDeviceType;
import gx.events.PointerEvent;
import gx.events.PointerPhase;
import gx.math.Point;

/**
 * Base for on-screen game controls: `VirtualButton`, `VirtualDPad` and `VirtualStick`.
 *
 * A virtual control follows the pointers that begin on it, by id, until they lift, wherever they move meanwhile:
 * a thumb that slides off a D-pad keeps steering it. Each control follows its own pointers, so several controls
 * work at once (move with one thumb and attack with the other). Touch, pen and the mouse's left button all work,
 * so the controls can be tried on a desktop.
 *
 * A control dispatches `Event.CHANGE` whenever what it reports changes; read its properties then. It knows nothing
 * of game actions: Graphaxe Engine's `InputManager.connectButton`, `connectDPad` and `connectStick` turn controls
 * into named inputs, and a game without the engine can listen to the events itself.
 *
 * @event Event.CHANGE Dispatched when the control's reported state changes.
 */
class VirtualControl extends Control
{
	/** Whether a pointer is holding the control. */
	public var isHeld(get, never):Bool;
	/** How many pointers the control follows at once. A D-pad or stick follows one; a button any number. */
	public var maxPointers(default, null):Int;

	private var heldIds:Array<Int> = [];
	private var heldDevices:Array<PointerDeviceType> = [];
	private var localHelper:Point = new Point();

	/**
	 * @param maxPointers How many pointers the control follows at once.
	 */
	private function new(maxPointers:Int)
	{
		super();
		this.maxPointers = maxPointers < 1 ? 1 : maxPointers;
		interactiveChildren = false;
		addEventListener(PointerEvent.POINTER, onVirtualPointer);
		addEventListener(Event.REMOVED_FROM_STAGE, onVirtualRemovedFromStage);
	}

	/** @inheritDoc */
	public override function dispose():Void
	{
		removeEventListener(PointerEvent.POINTER, onVirtualPointer);
		removeEventListener(Event.REMOVED_FROM_STAGE, onVirtualRemovedFromStage);
		heldIds.resize(0);
		heldDevices.resize(0);
		super.dispose();
	}

	/**
	 * Lets go of every pointer the control follows, as if they had lifted, and dispatches `Event.CHANGE` if that
	 * changes what it reports. It happens by itself when the control is disabled or leaves the stage.
	 */
	public function releasePointers():Void
	{
		if (heldIds.length == 0) return;
		heldIds.resize(0);
		heldDevices.resize(0);
		pointersReleased();
	}

	/** Called when a pointer the control now follows begins on it, with the pointer's position in local space. */
	private function pointerBegan(pointer:Pointer, localX:Float, localY:Float):Void {}

	/** Called when a followed pointer moves, with its position in local space; it may lie outside the control. */
	private function pointerMoved(pointer:Pointer, localX:Float, localY:Float):Void {}

	/** Called when a followed pointer lifts or is cancelled; `isHeld` already counts it out. */
	private function pointerEnded(pointer:Pointer):Void {}

	/** Called by `releasePointers` once nothing is held. */
	private function pointersReleased():Void {}

	private function onVirtualPointer(event:Event):Void
	{
		var pointerEvent:PointerEvent = cast event;
		for (pointer in pointerEvent.getPointers(this))
		{
			var index = indexOfPointer(pointer);
			switch (pointer.phase)
			{
				case PointerPhase.BEGAN:
					if (index >= 0 || !enabled || heldIds.length >= maxPointers) continue;
					if (pointer.deviceType == PointerDeviceType.MOUSE && pointer.button != 0) continue;
					heldIds.push(pointer.id);
					heldDevices.push(pointer.deviceType);
					globalToLocal(pointer.globalX, pointer.globalY, localHelper);
					pointerBegan(pointer, localHelper.x, localHelper.y);
				case PointerPhase.MOVED:
					if (index < 0) continue;
					globalToLocal(pointer.globalX, pointer.globalY, localHelper);
					pointerMoved(pointer, localHelper.x, localHelper.y);
				case PointerPhase.ENDED, PointerPhase.CANCELLED, PointerPhase.HOVER:
					if (index < 0) continue;
					heldIds.splice(index, 1);
					heldDevices.splice(index, 1);
					pointerEnded(pointer);
				default:
			}
		}
	}

	private function indexOfPointer(pointer:Pointer):Int
	{
		for (index in 0...heldIds.length)
		{
			if (heldIds[index] == pointer.id && heldDevices[index] == pointer.deviceType) return index;
		}
		return -1;
	}

	private function onVirtualRemovedFromStage(_):Void
	{
		releasePointers();
	}

	private override function set_enabled(value:Bool):Bool
	{
		var result = super.set_enabled(value);
		if (!value) releasePointers();
		return result;
	}

	private function get_isHeld():Bool
	{
		return heldIds.length > 0;
	}

	/** Sizes a skin, through `IControlSkin` when it has it. */
	private static function sizeSkin(skin:DisplayObject, width:Float, height:Float):Void
	{
		if (skin == null) return;
		var resizable:IControlSkin = Std.isOfType(skin, IControlSkin) ? cast skin : null;
		if (resizable != null) resizable.setSize(width, height);
		else
		{
			skin.width = width;
			skin.height = height;
		}
	}

	/** Disposes each distinct skin in `skins` once, after taking it off the display list. */
	private static function disposeSkins(skins:Array<DisplayObject>):Void
	{
		var seen:Array<DisplayObject> = [];
		for (skin in skins)
		{
			if (skin == null || seen.indexOf(skin) >= 0) continue;
			seen.push(skin);
			if (skin.parent != null) skin.removeFromParent();
			skin.dispose();
		}
	}
}
