package gx.events;

import haxe.ds.IntMap;
import lime.utils.ObjectPool;
import gx.display.DisplayObject;
import gx.display.Stage;
import gx.events._internal.PointerData;
import gx.events._internal.TouchMarker;

/**
 * Internal low-level pointer router used by {@link gx.runtime.GraphaxeRuntime}.
 */
@:dox(hide)
class PointerProcessor
{
	private static inline var TOP:Int = 0;
	private static inline var BOTTOM:Int = 1;
	private static inline var LEFT:Int = 2;
	private static inline var RIGHT:Int = 3;

	private var currentPointers:Array<Pointer>;
	private var discardGestures:Bool;
	private var elapsedTime:Float = 0.0;
	private var hoveringPointerData:Array<HoverPointerData>;
	private var hoverPointerDataPool:ObjectPool<HoverPointerData>;
	private var isProcessing:Bool = false;
	private var lastTaps:Array<TapSample>;
	private var mouseDownTargets:IntMap<DisplayObject>;
	private var mouseHoverTarget:DisplayObject = null;
	private var occlusionCallback:Float->Float->Bool;
	private var pointerChainHelper:Array<EventDispatcher>;
	private var pointerChainHelperAlt:Array<EventDispatcher>;
	private var pointerEvent:PointerEvent;
	private var queue:Array<PointerData>;
	private var queueHead:Int = 0;
	private var rootObject:DisplayObject;
	private var stageObject:Stage;
	private var systemGestureMargins:Array<Float>;
	private var systemGestureTouchID:Int = -1;
	private var touchEvent:TouchEvent;
	private var touchEventPointers:Array<Pointer>;
	private var touchMarker:TouchMarker;
	private var updatedPointers:Array<Pointer>;

	private var cancelAllRequested:Bool = false;
	private var cancelRequestedDeviceType:Null<PointerDeviceType> = null;
	private var commandDown:Bool = false;
	private var ctrlDown:Bool = false;
	private var multitapDistanceValue:Float = 25.0;
	private var multitapTimeValue:Float = 0.3;
	private var shiftDown:Bool = false;
	private var simulateMultitouchValue:Bool = false;
	private var altDown:Bool = false;
	private var tapSamplePool:ObjectPool<TapSample>;

	/**
	 * Creates a pointer processor bound to a stage.
	 *
	 * @param stage Stage used for hit testing and event dispatch.
	 */
	public function new(stage:Stage)
	{
		stageObject = stage;
		rootObject = stage;
		currentPointers = [];
		lastTaps = [];
		mouseDownTargets = new IntMap();
		queue = [];
		pointerEvent = new PointerEvent();
		touchEvent = new TouchEvent();
		touchEventPointers = [];
		updatedPointers = [];
		hoveringPointerData = [];
		hoverPointerDataPool = new ObjectPool(function() return new HoverPointerData(), resetHoverPointerData);
		pointerChainHelper = [];
		pointerChainHelperAlt = [];
		tapSamplePool = new ObjectPool(function() return new TapSample());
		systemGestureMargins = [15.0, 15.0, 15.0, 0.0];
		#if (android || ios || tvos)
		discardGestures = true;
		#else
		discardGestures = false;
		#end
	}

	/** Releases processor-owned caches and helper objects. */
	public function dispose():Void
	{
		setSimulateMultitouch(false);
		queue.resize(0);
		queueHead = 0;
		currentPointers.resize(0);
		lastTaps.resize(0);
		mouseDownTargets = new IntMap();
		updatedPointers.resize(0);
		hoveringPointerData.resize(0);
		touchEventPointers.resize(0);
		pointerChainHelper.resize(0);
		pointerChainHelperAlt.resize(0);
		hoverPointerDataPool.clear();
		tapSamplePool.clear();
		mouseHoverTarget = null;
	}

	/**
	 * Advances queued pointer input and dispatches resulting events.
	 *
	 * @param passedTime Elapsed time in seconds.
	 */
	public function advanceTime(passedTime:Float):Void
	{
		if (isProcessing) return;
		isProcessing = true;
		elapsedTime += passedTime;
		updatedPointers.resize(0);

		var tapIndex = lastTaps.length - 1;
		while (tapIndex >= 0)
		{
			if (elapsedTime - lastTaps[tapIndex].timestamp > multitapTimeValue)
			{
				releaseTapSample(lastTaps[tapIndex]);
				removeTapAt(tapIndex);
			}
			tapIndex--;
		}

		try
		{
			processQueue();
		}
		catch (error:Dynamic)
		{
			endAdvance();
			throw error;
		}
		endAdvance();

		if (cancelAllRequested)
		{
			cancelAllRequested = false;
			cancelRequestedDeviceType = null;
			cancelPointers();
		}
		else if (cancelRequestedDeviceType != null)
		{
			var deviceType = cancelRequestedDeviceType;
			cancelRequestedDeviceType = null;
			cancelPointersByDevice(deviceType);
			clearQueuedPointersByDevice(deviceType);
		}
	}

	private function processQueue():Void
	{
		var numIterations = 0;
		while (queueHead < queue.length || numIterations == 0)
		{
			numIterations++;

			for (pointer in currentPointers)
			{
				if (pointer.phase == PointerPhase.BEGAN || pointer.phase == PointerPhase.MOVED)
				{
					pointer.phase = PointerPhase.STATIONARY;
				}
			}

			while (queueHead < queue.length && !containsPointer(updatedPointers, queue[queueHead].id, queue[queueHead].deviceType))
			{
				var pointerData = queue[queueHead++];
				var pointer = createOrUpdatePointer(pointerData);
				updatedPointers.push(pointer);
				PointerData.toPool(pointerData);
			}

			var currentIndex = currentPointers.length - 1;
			while (currentIndex >= 0)
			{
				var currentPointer = currentPointers[currentIndex];
				if (currentPointer.phase == PointerPhase.HOVER && !containsPointer(updatedPointers, currentPointer.id, currentPointer.deviceType))
				{
					var target = resolveInteractiveTarget(currentPointer.globalX, currentPointer.globalY);
					if (currentPointer.target != target)
					{
						updatedPointers.push(currentPointer);
					}
				}
				currentIndex--;
			}

			processPointers(updatedPointers, shiftDown, ctrlDown, altDown, commandDown);
			removeGonePointers();
			updatedPointers.resize(0);
		}
	}

	/** Leaves the processor ready for the next advance, after a listener that threw as well. */
	private function endAdvance():Void
	{
		removeGonePointers();
		updatedPointers.resize(0);

		if (queueHead > 0)
		{
			if (queueHead < queue.length)
			{
				var remaining = queue.length - queueHead;
				for (index in 0...remaining)
				{
					queue[index] = queue[queueHead + index];
				}
				queue.resize(remaining);
			}
			else
			{
				queue.resize(0);
			}
			queueHead = 0;
		}

		isProcessing = false;
	}

	/** Forgets the pointers that ended, and those that hover outside the stage. */
	private function removeGonePointers():Void
	{
		var removeIndex = currentPointers.length - 1;
		while (removeIndex >= 0)
		{
			var activePointer = currentPointers[removeIndex];
			if (activePointer.phase == PointerPhase.ENDED
				|| (activePointer.phase == PointerPhase.HOVER && activePointer.target == null && !isWithinStageBounds(activePointer.globalX, activePointer.globalY)))
			{
				removeCurrentPointerAt(removeIndex);
			}
			removeIndex--;
		}
	}

	/**
	 * Queues a pointer sample for processing on the next advance.
	 *
	 * @param id Stable pointer identifier.
	 * @param phase Current pointer phase.
	 * @param globalX Pointer x-position in stage coordinates.
	 * @param globalY Pointer y-position in stage coordinates.
	 * @param deviceType Host device type that produced the pointer.
	 * @param pressure Reported pressure, normalized when available.
	 * @param width Reported contact width.
	 * @param height Reported contact height.
	 * @param button Mouse button index, or `-1` when not applicable.
	 * @param shiftKey Optional Shift override for this sample.
	 * @param ctrlKey Optional Control override for this sample.
	 * @param altKey Optional Alt override for this sample.
	 * @param commandKey Optional Command or Meta override for this sample.
	 * @param cancelled Whether the pointer ended through cancellation.
	 * @param tiltX Pen tilt along x in degrees, or null when unavailable.
	 * @param tiltY Pen tilt along y in degrees, or null when unavailable.
	 */
	public function enqueue(id:Int, phase:PointerPhase, globalX:Float, globalY:Float, deviceType:PointerDeviceType = PointerDeviceType.UNKNOWN, pressure:Float = 1.0,
			width:Float = 1.0, height:Float = 1.0, button:Int = -1, ?shiftKey:Null<Bool>, ?ctrlKey:Null<Bool>, ?altKey:Null<Bool>, ?commandKey:Null<Bool>,
			cancelled:Bool = false, ?tiltX:Float, ?tiltY:Float):Void
	{
		applyModifierOverrides(shiftKey, ctrlKey, altKey, commandKey);

		if (checkForSystemGesture(id, phase, globalX, globalY, deviceType))
		{
			return;
		}

		queuePush(id, phase, globalX, globalY, deviceType, pressure, width, height, button, cancelled, tiltX, tiltY);

		if (ctrlDown && touchMarker != null && deviceType == PointerDeviceType.MOUSE && id == 0)
		{
			touchMarker.moveMarker(globalX, globalY, shiftDown);
			queuePush(1, phase, touchMarker.mockX, touchMarker.mockY, PointerDeviceType.TOUCH, pressure, width, height, -1, cancelled);
		}
	}

	/** Synthesizes a hover sample just outside the stage when the mouse leaves the host view. */
	public function enqueueMouseLeftStage():Void
	{
		var mouse = getCurrentPointer(0, PointerDeviceType.MOUSE);
		if (mouse == null || mouse.phase != PointerPhase.HOVER) return;

		var exitX = mouse.globalX;
		var exitY = mouse.globalY;
		var distLeft = mouse.globalX;
		var distRight = stageObject.stageWidth - distLeft;
		var distTop = mouse.globalY;
		var distBottom = stageObject.stageHeight - distTop;
		var minDist = Math.min(Math.min(distLeft, distRight), Math.min(distTop, distBottom));

		if (minDist == distLeft) exitX = -1.0;
		else if (minDist == distRight) exitX = stageObject.stageWidth + 1.0;
		else if (minDist == distTop) exitY = -1.0;
		else exitY = stageObject.stageHeight + 1.0;

		enqueue(0, PointerPhase.HOVER, exitX, exitY, PointerDeviceType.MOUSE, mouse.pressure, mouse.width, mouse.height, mouse.button);
	}

	/** Cancels all active pointers and clears queued pointer samples. */
	public function cancelPointers():Void
	{
		if (isProcessing)
		{
			cancelAllRequested = true;
			cancelRequestedDeviceType = null;
			return;
		}

		cancelAllRequested = false;
		cancelRequestedDeviceType = null;
		cancelPointersByDevice(null);
		mouseHoverTarget = null;
		clearQueuedPointersByDevice(null);
	}

	@:allow(gx.events.TouchProcessor)
	private function __cancelTouches():Void
	{
		if (isProcessing)
		{
			if (!cancelAllRequested) cancelRequestedDeviceType = PointerDeviceType.TOUCH;
			return;
		}

		cancelPointersByDevice(PointerDeviceType.TOUCH);
		clearQueuedPointersByDevice(PointerDeviceType.TOUCH);
	}

	@:allow(gx.events.TouchProcessor)
	private inline function __enqueueTouch(id:Int, phase:TouchPhase, globalX:Float, globalY:Float, pressure:Float = 1.0, width:Float = 1.0, height:Float = 1.0,
			shiftKey:Bool = false, ctrlKey:Bool = false, altKey:Bool = false, commandKey:Bool = false, cancelled:Bool = false):Void
	{
		enqueue(id, TouchPhase.toPointerPhase(phase), globalX, globalY, PointerDeviceType.TOUCH, pressure, width, height, -1, shiftKey, ctrlKey, altKey, commandKey, cancelled);
	}

	@:allow(gx.events.TouchProcessor)
	private inline function __collectTouches(out:Array<Pointer>):Array<Pointer>
	{
		return collectPointersByDevice(PointerDeviceType.TOUCH, out);
	}

	@:allow(gx.events.TouchProcessor)
	private inline function __getDiscardSystemGestures():Bool
	{
		return discardGestures;
	}

	@:allow(gx.events.TouchProcessor)
	private inline function __getMultitapDistance():Float
	{
		return multitapDistanceValue;
	}

	@:allow(gx.events.TouchProcessor)
	private inline function __getMultitapTime():Float
	{
		return multitapTimeValue;
	}

	@:allow(gx.runtime.GraphaxeRuntime)
	private function __predictTapCount(globalX:Float, globalY:Float, deviceType:PointerDeviceType, button:Int = -1):Int
	{
		var predictedTapCount = 1;
		var minDistanceSquared = multitapDistanceValue * multitapDistanceValue;

		for (index in 0...lastTaps.length)
		{
			var tap = lastTaps[index];
			if (elapsedTime - tap.timestamp > multitapTimeValue) continue;
			if (tap.deviceType != deviceType) continue;
			if (deviceType == PointerDeviceType.MOUSE && tap.button != button) continue;

			var dx = tap.globalX - globalX;
			var dy = tap.globalY - globalY;
			var distanceSquared = dx * dx + dy * dy;
			if (distanceSquared <= minDistanceSquared)
			{
				predictedTapCount = tap.tapCount + 1;
				break;
			}
		}

		var matchingQueuedBegins = 0;
		for (index in queueHead...queue.length)
		{
			var pointerData = queue[index];
			if (pointerData.phase != PointerPhase.BEGAN) continue;
			if (pointerData.deviceType != deviceType) continue;
			if (deviceType == PointerDeviceType.MOUSE && pointerData.button != button) continue;

			var dx = pointerData.globalX - globalX;
			var dy = pointerData.globalY - globalY;
			var distanceSquared = dx * dx + dy * dy;
			if (distanceSquared <= minDistanceSquared)
			{
				matchingQueuedBegins++;
			}
		}

		if (matchingQueuedBegins > 1)
		{
			predictedTapCount += matchingQueuedBegins - 1;
		}

		return predictedTapCount;
	}

	@:allow(gx.events.TouchProcessor)
	private inline function __getSimulateMultitouch():Bool
	{
		return simulateMultitouchValue;
	}

	@:allow(gx.events.TouchProcessor)
	private inline function __setDiscardSystemGestures(value:Bool):Bool
	{
		if (discardGestures != value)
		{
			discardGestures = value;
			systemGestureTouchID = -1;
		}
		return value;
	}

	@:allow(gx.events.TouchProcessor)
	private inline function __setMultitapDistance(value:Float):Float
	{
		multitapDistanceValue = value;
		return value;
	}

	@:allow(gx.events.TouchProcessor)
	private inline function __setMultitapTime(value:Float):Float
	{
		multitapTimeValue = value;
		return value;
	}

	@:allow(gx.events.TouchProcessor)
	private inline function __setSimulateMultitouch(value:Bool):Bool
	{
		return setSimulateMultitouch(value);
	}

	@:allow(gx.events.TouchProcessor)
	private function __setSystemGestureMargins(topMargin:Float = 10.0, bottomMargin:Float = 10.0, leftMargin:Float = 0.0, rightMargin:Float = 0.0):Void
	{
		systemGestureMargins[TOP] = topMargin;
		systemGestureMargins[BOTTOM] = bottomMargin;
		systemGestureMargins[LEFT] = leftMargin;
		systemGestureMargins[RIGHT] = rightMargin;
	}

	private function cancelPointersByDevice(deviceType:Null<PointerDeviceType>):Void
	{
		cancelAllRequested = false;
		if (deviceType == cancelRequestedDeviceType) cancelRequestedDeviceType = null;

		var cancelledPointers:Array<Pointer> = [];
		if (currentPointers.length > 0)
		{
			for (pointer in currentPointers)
			{
				if (deviceType != null && pointer.deviceType != deviceType) continue;
				if (pointer.phase == PointerPhase.ENDED) continue;
				pointer.phase = PointerPhase.ENDED;
				pointer.cancelled = true;
				cancelledPointers.push(pointer);
			}

			if (cancelledPointers.length > 0)
			{
				processPointers(cancelledPointers, shiftDown, ctrlDown, altDown, commandDown);
			}
		}

		var removeIndex = currentPointers.length - 1;
		while (removeIndex >= 0)
		{
			var pointer = currentPointers[removeIndex];
			if (pointer.phase == PointerPhase.ENDED && (deviceType == null || pointer.deviceType == deviceType))
			{
				removeCurrentPointerAt(removeIndex);
			}
			removeIndex--;
		}

		mouseHoverTarget = null;
	}

	/**
	 * Updates the processor's current keyboard modifier state.
	 *
	 * @param shift Whether Shift is pressed.
	 * @param ctrl Whether Control is pressed.
	 * @param alt Whether Alt is pressed.
	 * @param command Whether Command or Meta is pressed.
	 */
	public function setModifierState(shift:Bool, ctrl:Bool, alt:Bool, command:Bool):Void
	{
		var controlLike = ctrl || command;
		var ctrlChanged = ctrlDown != controlLike;
		shiftDown = shift;
		ctrlDown = controlLike;
		altDown = alt;
		commandDown = command;

		if (ctrlChanged)
		{
			updateMultitouchSimulation();
		}
	}

	/** Root object used for hit testing. */
	public var root(get, set):DisplayObject;
	/** Stage bound to the processor. */
	public var stage(get, never):Stage;
	/** Number of pointers currently tracked by the processor. */
	public var numCurrentPointers(get, never):Int;
	/** Optional callback that can suppress pointer hits at specific stage coordinates. */
	public var occlusionTest(get, set):Float->Float->Bool;

	private function processPointers(pointers:Array<Pointer>, shift:Bool, ctrl:Bool, alt:Bool, command:Bool):Void
	{
		hoveringPointerData.resize(0);
		pointerEvent.resetTo(PointerEvent.POINTER, currentPointers, shift, ctrl, alt, command);

		var hasTouchChanges = false;
		for (pointer in pointers)
		{
			if (pointer.phase == PointerPhase.HOVER && pointer.target != null)
			{
				var hoverData = obtainHoverPointerData();
				hoverData.pointer = pointer;
				hoverData.target = pointer.target;
				pointer.copyBubbleChainTo(hoverData.bubbleChain);
				hoveringPointerData.push(hoverData);
			}

			if (pointer.phase == PointerPhase.HOVER || pointer.phase == PointerPhase.BEGAN)
			{
				pointer.target = resolveInteractiveTarget(pointer.globalX, pointer.globalY);
			}

			if (pointer.deviceType == PointerDeviceType.TOUCH)
			{
				hasTouchChanges = true;
			}
		}

		for (hoverData in hoveringPointerData)
		{
			if (hoverData.pointer.target != hoverData.target && chainHasListener(hoverData.bubbleChain, PointerEvent.POINTER))
			{
				pointerEvent.dispatch(hoverData.bubbleChain);
			}
		}

		for (pointer in pointers)
		{
			if (pointer.target == null) continue;
			pointer.copyBubbleChainTo(pointerChainHelper);
			if (chainHasListener(pointerChainHelper, PointerEvent.POINTER))
			{
				pointer.dispatchEvent(pointerEvent);
			}
		}

		if (hasTouchChanges)
		{
			collectPointersByDevice(PointerDeviceType.TOUCH, touchEventPointers);
			if (touchEventPointers.length > 0)
			{
				touchEvent.resetToPointers(TouchEvent.TOUCH, touchEventPointers, shift, ctrl, alt, command);
				for (pointer in pointers)
				{
					if (pointer.deviceType != PointerDeviceType.TOUCH || pointer.target == null) continue;
					pointer.copyBubbleChainTo(pointerChainHelper);
					if (chainHasListener(pointerChainHelper, TouchEvent.TOUCH))
					{
						touchEvent.dispatch(pointerChainHelper);
					}
				}
				touchEvent.resetToPointers(TouchEvent.TOUCH);
			}
			touchEventPointers.resize(0);
		}

		for (pointer in pointers)
		{
			if (pointer.deviceType == PointerDeviceType.MOUSE)
			{
				dispatchMouseEvents(pointer, shift, ctrl, alt, command);
			}
		}

		pointerEvent.resetTo(PointerEvent.POINTER);
		releaseHoverPointerData();
	}

	private function dispatchMouseEvents(pointer:Pointer, shift:Bool, ctrl:Bool, alt:Bool, command:Bool):Void
	{
		var currentHoverTarget = resolveInteractiveTarget(pointer.globalX, pointer.globalY);
		var previousHoverTarget = mouseHoverTarget;

		if (previousHoverTarget != currentHoverTarget)
		{
			if (previousHoverTarget != null)
			{
				buildBubbleChain(previousHoverTarget, pointerChainHelper);
				if (chainHasListener(pointerChainHelper, MouseEvent.MOUSE_OUT))
				{
					previousHoverTarget.dispatchBubbleEvent(new MouseEvent(MouseEvent.MOUSE_OUT, pointer, currentHoverTarget, shift, ctrl, alt, command));
				}
			}

			dispatchMouseRollEvents(previousHoverTarget, currentHoverTarget, pointer, shift, ctrl, alt, command);
			mouseHoverTarget = currentHoverTarget;

			if (currentHoverTarget != null)
			{
				buildBubbleChain(currentHoverTarget, pointerChainHelper);
				if (chainHasListener(pointerChainHelper, MouseEvent.MOUSE_OVER))
				{
					currentHoverTarget.dispatchBubbleEvent(new MouseEvent(MouseEvent.MOUSE_OVER, pointer, previousHoverTarget, shift, ctrl, alt, command));
				}
			}
		}

		var dispatchTarget = currentHoverTarget != null ? currentHoverTarget : stageObject;
		if (dispatchTarget == null) return;

		switch (pointer.phase)
		{
			case PointerPhase.HOVER, PointerPhase.MOVED:
				dispatchMouseEventIfNeeded(dispatchTarget, MouseEvent.MOUSE_MOVE, pointer, null, shift, ctrl, alt, command);

			case PointerPhase.BEGAN:
				mouseDownTargets.set(pointer.button, currentHoverTarget);
				switch (pointer.button)
				{
					case 0:
						dispatchMouseEventIfNeeded(dispatchTarget, MouseEvent.MOUSE_DOWN, pointer, null, shift, ctrl, alt, command);
					case 1:
						dispatchMouseEventIfNeeded(dispatchTarget, MouseEvent.MIDDLE_MOUSE_DOWN, pointer, null, shift, ctrl, alt, command);
					case 2:
						dispatchMouseEventIfNeeded(dispatchTarget, MouseEvent.RIGHT_MOUSE_DOWN, pointer, null, shift, ctrl, alt, command);
					default:
				}

			case PointerPhase.ENDED:
				var downTarget = mouseDownTargets.get(pointer.button);
				mouseDownTargets.remove(pointer.button);
				switch (pointer.button)
				{
					case 0:
						dispatchMouseEventIfNeeded(dispatchTarget, MouseEvent.MOUSE_UP, pointer, null, shift, ctrl, alt, command);
					case 1:
						dispatchMouseEventIfNeeded(dispatchTarget, MouseEvent.MIDDLE_MOUSE_UP, pointer, null, shift, ctrl, alt, command);
					case 2:
						dispatchMouseEventIfNeeded(dispatchTarget, MouseEvent.RIGHT_MOUSE_UP, pointer, null, shift, ctrl, alt, command);
					default:
				}
				// Nobody let go of the button where the press was cancelled, as by the window losing focus
				if (!pointer.cancelled) dispatchMouseClickEvents(pointer, downTarget, currentHoverTarget, shift, ctrl, alt, command);

			default:
		}
	}

	private function dispatchMouseRollEvents(previousHoverTarget:DisplayObject, currentHoverTarget:DisplayObject, pointer:Pointer, shift:Bool, ctrl:Bool, alt:Bool,
			command:Bool):Void
	{
		buildBubbleChain(previousHoverTarget, pointerChainHelper);
		buildBubbleChain(currentHoverTarget, pointerChainHelperAlt);

		var previousLength = pointerChainHelper.length;
		var currentLength = pointerChainHelperAlt.length;
		var sharedTailLength = 0;

		while (sharedTailLength < previousLength && sharedTailLength < currentLength)
		{
			var previousDispatcher = pointerChainHelper[previousLength - 1 - sharedTailLength];
			var currentDispatcher = pointerChainHelperAlt[currentLength - 1 - sharedTailLength];
			if (previousDispatcher != currentDispatcher) break;
			sharedTailLength++;
		}

		var previousUniqueLength = previousLength - sharedTailLength;
		var currentUniqueLength = currentLength - sharedTailLength;

		dispatchMouseEventOnChainIfNeeded(pointerChainHelper, previousUniqueLength, MouseEvent.ROLL_OUT, pointer, currentHoverTarget, shift, ctrl, alt, command);
		dispatchMouseEventOnChainIfNeeded(pointerChainHelperAlt, currentUniqueLength, MouseEvent.ROLL_OVER, pointer, previousHoverTarget, shift, ctrl, alt, command);
	}

	private function dispatchMouseClickEvents(pointer:Pointer, downTarget:DisplayObject, currentHoverTarget:DisplayObject, shift:Bool, ctrl:Bool, alt:Bool,
			command:Bool):Void
	{
		if (pointer == null || currentHoverTarget == null || downTarget != currentHoverTarget) return;

		var clickType = switch (pointer.button)
		{
			case 0: MouseEvent.CLICK;
			case 1: MouseEvent.MIDDLE_CLICK;
			case 2: MouseEvent.RIGHT_CLICK;
			default: null;
		};

		if (clickType == null) return;

		var clickCount = pointer.button == 0 ? pointer.__getTapCount() : 1;
		dispatchMouseEventIfNeeded(currentHoverTarget, clickType, pointer, null, shift, ctrl, alt, command, clickCount);
		if (pointer.button == 0 && clickCount == 2)
		{
			dispatchMouseEventIfNeeded(currentHoverTarget, MouseEvent.DOUBLE_CLICK, pointer, null, shift, ctrl, alt, command, clickCount);
		}
	}

	private function dispatchMouseEventIfNeeded(target:DisplayObject, type:String, pointer:Pointer, relatedObject:DisplayObject, shift:Bool, ctrl:Bool, alt:Bool,
			command:Bool, clickCount:Int = 0):Void
	{
		if (target == null) return;
		buildBubbleChain(target, pointerChainHelper);
		if (!chainHasListener(pointerChainHelper, type)) return;
		target.dispatchBubbleEvent(new MouseEvent(type, pointer, relatedObject, shift, ctrl, alt, command, true, 0.0, 0.0, MouseWheelDeltaMode.UNKNOWN, clickCount));
	}

	private function dispatchMouseEventOnChainIfNeeded(chain:Array<EventDispatcher>, chainLength:Int, type:String, pointer:Pointer, relatedObject:DisplayObject, shift:Bool,
			ctrl:Bool, alt:Bool, command:Bool, clickCount:Int = 0):Void
	{
		if (chain == null || chainLength <= 0) return;
		if (!chainHasListener(chain, type, chainLength)) return;

		var event = new MouseEvent(type, pointer, relatedObject, shift, ctrl, alt, command, true, 0.0, 0.0, MouseWheelDeltaMode.UNKNOWN, clickCount);
		event.dispatch(chain, chainLength);
	}

	private function resolveInteractiveTarget(globalX:Float, globalY:Float):DisplayObject
	{
		if (!isWithinStageBounds(globalX, globalY)) return null;
		if (occlusionCallback != null && occlusionCallback(globalX, globalY)) return null;
		return rootObject != null ? rootObject.hitTest(globalX, globalY) : null;
	}

	private function checkForSystemGesture(pointerID:Int, phase:PointerPhase, globalX:Float, globalY:Float, deviceType:PointerDeviceType):Bool
	{
		if (deviceType != PointerDeviceType.TOUCH || !discardGestures || phase == PointerPhase.HOVER) return false;

		if (systemGestureTouchID == pointerID)
		{
			if (phase == PointerPhase.ENDED)
			{
				systemGestureTouchID = -1;
			}
			return true;
		}
		else if (systemGestureTouchID >= 0)
		{
			return false;
		}
		else if (phase == PointerPhase.BEGAN)
		{
			var isGesture = globalX < systemGestureMargins[LEFT]
				|| globalX > stageObject.stageWidth - systemGestureMargins[RIGHT]
				|| globalY < systemGestureMargins[TOP]
				|| globalY > stageObject.stageHeight - systemGestureMargins[BOTTOM];

			if (isGesture) systemGestureTouchID = pointerID;
			return isGesture;
		}

		return false;
	}

	private function queuePush(id:Int, phase:PointerPhase, globalX:Float, globalY:Float, deviceType:PointerDeviceType = PointerDeviceType.UNKNOWN, pressure:Float = 1.0,
			width:Float = 1.0, height:Float = 1.0, button:Int = -1, cancelled:Bool = false, ?tiltX:Float, ?tiltY:Float):Void
	{
		queue.push(PointerData.fromPool(id, phase, globalX, globalY, deviceType, pressure, width, height, button, shiftDown, ctrlDown, altDown, commandDown,
			cancelled, tiltX, tiltY));
	}

	private function createOrUpdatePointer(pointerData:PointerData):Pointer
	{
		var pointer = getCurrentPointer(pointerData.id, pointerData.deviceType);
		if (pointer == null)
		{
			pointer = new Pointer(pointerData.id, pointerData.deviceType);
			addCurrentPointer(pointer);
		}

		pointer.update(elapsedTime, pointerData.phase, pointerData.globalX, pointerData.globalY, pointerData.pressure, pointerData.width, pointerData.height,
			pointerData.button, pointerData.deviceType, pointerData.tiltX, pointerData.tiltY);
		pointer.cancelled = pointerData.cancelled;
		if (pointerData.phase == PointerPhase.BEGAN)
		{
			updateTapCount(pointer);
		}

		shiftDown = pointerData.shiftKey;
		ctrlDown = pointerData.ctrlKey;
		altDown = pointerData.altKey;
		commandDown = pointerData.commandKey;

		return pointer;
	}

	private function updateTapCount(pointer:Pointer):Void
	{
		var nearbyTapIndex = -1;
		var minDistanceSquared = multitapDistanceValue * multitapDistanceValue;

		for (index in 0...lastTaps.length)
		{
			var tap = lastTaps[index];
			if (tap.deviceType != pointer.deviceType) continue;
			if (pointer.deviceType == PointerDeviceType.MOUSE && tap.button != pointer.button) continue;
			var dx = tap.globalX - pointer.globalX;
			var dy = tap.globalY - pointer.globalY;
			var distanceSquared = dx * dx + dy * dy;
			if (distanceSquared <= minDistanceSquared)
			{
				nearbyTapIndex = index;
				break;
			}
		}

		if (nearbyTapIndex >= 0)
		{
			var nearbyTap = lastTaps[nearbyTapIndex];
			pointer.__setTapCount(nearbyTap.tapCount + 1);
			releaseTapSample(nearbyTap);
			removeTapAt(nearbyTapIndex);
		}
		else
		{
			pointer.__setTapCount(1);
		}

		lastTaps.push(obtainTapSample().setTo(pointer.globalX, pointer.globalY, pointer.timestamp, pointer.__getTapCount(), pointer.deviceType, pointer.button));
	}

	private inline function obtainTapSample():TapSample
	{
		return tapSamplePool.get();
	}

	private inline function releaseTapSample(sample:TapSample):Void
	{
		tapSamplePool.release(sample);
	}

	private inline function obtainHoverPointerData():HoverPointerData
	{
		return hoverPointerDataPool.get();
	}

	private inline function releaseHoverPointerData():Void
	{
		for (index in 0...hoveringPointerData.length)
		{
			hoverPointerDataPool.release(hoveringPointerData[index]);
		}
		hoveringPointerData.resize(0);
	}

	private static function resetHoverPointerData(data:HoverPointerData):Void
	{
		data.pointer = null;
		data.target = null;
		data.bubbleChain.resize(0);
	}

	private function addCurrentPointer(pointer:Pointer):Void
	{
		var index = currentPointers.length - 1;
		while (index >= 0)
		{
			if (currentPointers[index].id == pointer.id && currentPointers[index].deviceType == pointer.deviceType)
			{
				removeCurrentPointerAt(index);
			}
			index--;
		}

		currentPointers.push(pointer);
	}

	private inline function removeTapAt(index:Int):Void
	{
		var lastIndex = lastTaps.length - 1;
		while (index < lastIndex)
		{
			lastTaps[index] = lastTaps[index + 1];
			index++;
		}
		lastTaps.resize(lastIndex);
	}

	private inline function removeCurrentPointerAt(index:Int):Void
	{
		var lastIndex = currentPointers.length - 1;
		while (index < lastIndex)
		{
			currentPointers[index] = currentPointers[index + 1];
			index++;
		}
		currentPointers.resize(lastIndex);
	}

	/**
	 * Returns the currently tracked pointer with a given identifier and device type.
	 *
	 * @param pointerID Stable pointer identifier.
	 * @param deviceType Host device type that produced the pointer.
	 * @return Matching pointer snapshot, or `null`.
	 */
	public function getCurrentPointer(pointerID:Int, deviceType:PointerDeviceType):Pointer
	{
		for (pointer in currentPointers)
		{
			if (pointer.id == pointerID && pointer.deviceType == deviceType) return pointer;
		}
		return null;
	}

	private function containsPointer(pointers:Array<Pointer>, pointerID:Int, deviceType:PointerDeviceType):Bool
	{
		for (pointer in pointers)
		{
			if (pointer.id == pointerID && pointer.deviceType == deviceType) return true;
		}
		return false;
	}

	private function collectPointersByDevice(deviceType:PointerDeviceType, out:Array<Pointer>):Array<Pointer>
	{
		out.resize(0);
		for (pointer in currentPointers)
		{
			if (pointer.deviceType == deviceType) out.push(pointer);
		}
		return out;
	}

	private function clearQueuedPointersByDevice(deviceType:Null<PointerDeviceType>):Void
	{
		if (queueHead >= queue.length)
		{
			queue.resize(0);
			queueHead = 0;
			return;
		}

		var remainingWrite = 0;
		for (index in queueHead...queue.length)
		{
			var pointerData = queue[index];
			if (deviceType == null || pointerData.deviceType == deviceType)
			{
				PointerData.toPool(pointerData);
			}
			else
			{
				queue[remainingWrite++] = pointerData;
			}
		}

		queue.resize(remainingWrite);
		queueHead = 0;
	}

	private inline function isWithinStageBounds(globalX:Float, globalY:Float):Bool
	{
		return stageObject != null
			&& globalX >= 0.0
			&& globalY >= 0.0
			&& globalX <= stageObject.stageWidth
			&& globalY <= stageObject.stageHeight;
	}

	private function buildBubbleChain(target:DisplayObject, out:Array<EventDispatcher>):Array<EventDispatcher>
	{
		out.resize(0);
		var current:DisplayObject = target;
		while (current != null)
		{
			out.push(current);
			current = current.parent;
		}
		return out;
	}

	private function chainHasListener(chain:Array<EventDispatcher>, type:String, chainLength:Int = -1):Bool
	{
		if (chain == null || chain.length == 0) return false;
		var maxLength = chainLength >= 0 && chainLength < chain.length ? chainLength : chain.length;
		for (index in 0...maxLength)
		{
			var dispatcher = chain[index];
			if (dispatcher != null && dispatcher.hasEventListener(type)) return true;
		}
		return false;
	}

	private function applyModifierOverrides(shiftKey:Null<Bool>, ctrlKey:Null<Bool>, altKey:Null<Bool>, commandKey:Null<Bool>):Void
	{
		var nextShift = shiftKey != null ? shiftKey : shiftDown;
		var nextCtrl = ctrlKey != null ? ctrlKey : ctrlDown;
		var nextAlt = altKey != null ? altKey : altDown;
		var nextCommand = commandKey != null ? commandKey : commandDown;
		setModifierState(nextShift, nextCtrl, nextAlt, nextCommand);
	}

	private function updateMultitouchSimulation():Void
	{
		if (touchMarker != null)
		{
			touchMarker.visible = ctrlDown;
			touchMarker.moveCenter(stageObject.stageWidth * 0.5, stageObject.stageHeight * 0.5);

			var mousePointer = getCurrentPointer(0, PointerDeviceType.MOUSE);
			var mockedPointer = getCurrentPointer(1, PointerDeviceType.TOUCH);

			if (mousePointer != null)
			{
				touchMarker.moveMarker(mousePointer.globalX, mousePointer.globalY);
			}

			if (!ctrlDown && mockedPointer != null && mockedPointer.phase != PointerPhase.ENDED)
			{
				queuePush(1, PointerPhase.ENDED, mockedPointer.globalX, mockedPointer.globalY, PointerDeviceType.TOUCH, mockedPointer.pressure, mockedPointer.width,
					mockedPointer.height, -1);
			}
			else if (ctrlDown && mousePointer != null)
			{
				var phase = mousePointer.phase == PointerPhase.HOVER || mousePointer.phase == PointerPhase.ENDED ? PointerPhase.HOVER : PointerPhase.BEGAN;
				queuePush(1, phase, touchMarker.mockX, touchMarker.mockY, PointerDeviceType.TOUCH, mousePointer.pressure, mousePointer.width, mousePointer.height, -1);
			}
		}
	}

	private function setSimulateMultitouch(value:Bool):Bool
	{
		if (simulateMultitouchValue == value) return value;
		simulateMultitouchValue = value;

		if (value)
		{
			if (touchMarker == null)
			{
				touchMarker = new TouchMarker();
				touchMarker.visible = false;
				stageObject.addChild(touchMarker);
			}
			if (ctrlDown) updateMultitouchSimulation();
		}
		else if (touchMarker != null)
		{
			if (touchMarker.parent != null) touchMarker.parent.removeChild(touchMarker);
			touchMarker = null;
		}

		return value;
	}

	private function get_root():DisplayObject
	{
		return rootObject;
	}

	private function set_root(value:DisplayObject):DisplayObject
	{
		rootObject = value != null ? value : stageObject;
		return rootObject;
	}

	private function get_stage():Stage
	{
		return stageObject;
	}

	private function get_numCurrentPointers():Int
	{
		return currentPointers.length;
	}

	private function get_occlusionTest():Float->Float->Bool
	{
		return occlusionCallback;
	}

	private function set_occlusionTest(value:Float->Float->Bool):Float->Float->Bool
	{
		occlusionCallback = value;
		return value;
	}
}

private class HoverPointerData
{
	public var pointer:Pointer = null;
	public var target:DisplayObject = null;
	public var bubbleChain:Array<EventDispatcher>;

	public function new()
	{
		bubbleChain = [];
	}
}

private class TapSample
{
	public var button:Int = -1;
	public var deviceType:PointerDeviceType = PointerDeviceType.UNKNOWN;
	public var globalX:Float = 0.0;
	public var globalY:Float = 0.0;
	public var tapCount:Int = 0;
	public var timestamp:Float = 0.0;

	public function new() {}

	public inline function setTo(globalX:Float, globalY:Float, timestamp:Float, tapCount:Int, deviceType:PointerDeviceType, button:Int):TapSample
	{
		this.button = button;
		this.deviceType = deviceType;
		this.globalX = globalX;
		this.globalY = globalY;
		this.timestamp = timestamp;
		this.tapCount = tapCount;
		return this;
	}
}
