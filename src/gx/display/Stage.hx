package gx.display;

import gx.events.Event;
import gx.events.FocusEvent;
import gx.events.EnterFrameEvent;
import gx.events.ResizeEvent;
import gx.math.Point;
import gx.math.Rectangle;
import gx.math.Vector3D;
import gx.runtime.GraphaxeRuntime;
import gx.runtime.UpdatePhaseMetrics;
import gx.utils.TimeTools;

/**
 * Root of a Graphaxe display tree.
 *
 * @event ResizeEvent.RESIZE Dispatched when the logical stage or active viewport size changes.
 */
@:access(gx.runtime.GraphaxeRuntime)
class Stage extends Sprite
{
	private var _cameraPosition:Vector3D = new Vector3D();
	private var _color:Int = 0x0;
	private var _enterFrameEvent:EnterFrameEvent = new EnterFrameEvent(0.0);
	private var _enterFrameListeners:Array<DisplayObject> = [];
	private var _enterFrameSnapshotDepth:Int = 0;
	private var _enterFrameSnapshotPool:Array<Array<DisplayObject>> = [];
	private var _fieldOfView:Float = 1.0;
	private var _focus:DisplayObject = null;
	private var _projectionOffset:Point = new Point();
	private var _renderEvent:Event = new Event(Event.RENDER);
	private var _renderListeners:Array<DisplayObject> = [];
	private var _renderSnapshotDepth:Int = 0;
	private var _renderSnapshotPool:Array<Array<DisplayObject>> = [];
	private var _renderDirty:Bool = true;
	private var _renderRevision:Int = 1;
	private var _screenBoundsHelper:Rectangle = new Rectangle();
	private var _stageHeight:Int;
	private var _stageWidth:Int;
	/** How often its children were drawn: a frame that is shown again draws nothing. */
	@:allow(gx.rendering.Painter)
	private var __drawings:Int = 0;
	/** The canvases on this stage that were drawn on, or are new here, since they were last painted. */
	private var _unpainted:Array<Canvas> = [];

	/** Cached camera position helper for 3D scene queries. */
	public var cameraPosition(get, never):Vector3D;
	/** Background clear color used by the runtime. */
	public var color(get, set):Int;
	/** Currently focused display object, if any. A `TextField` one can type in hands the focus on to a part of it: ask its `isFocused`. */
	public var focus(get, set):DisplayObject;
	/** Perspective field of view in radians. */
	public var fieldOfView(get, set):Float;
	/** Current mouse x-position in stage coordinates. */
	public var mouseX(get, never):Float;
	/** Current mouse y-position in stage coordinates. */
	public var mouseY(get, never):Float;
	/** Projection offset used for 3D rendering. */
	public var projectionOffset(get, set):Point;
	/** Owning runtime when the stage is active. */
	public var graphaxeRuntime:GraphaxeRuntime;
	/** Logical stage height in Graphaxe points. */
	public var stageHeight(get, set):Int;
	/** Logical stage width in Graphaxe points. */
	public var stageWidth(get, set):Int;
	/** Current native viewport in physical pixels. */
	public var viewport(get, never):Rectangle;
	@:deprecated("Use viewport instead.")
	public var viewPort(get, never):Rectangle;
	/** Owning window when the stage belongs to a managed Graphaxe window. For hosted runtimes this is available by the time `Event.ADDED_TO_STAGE` reaches application code. */
	public var window(get, never):gx.runtime.Window;

	/**
	 * Creates a stage.
	 *
	 * @param stageWidth Logical stage width in Graphaxe points.
	 * @param stageHeight Logical stage height in Graphaxe points.
	 * @param color Background clear color in `0xRRGGBB` form.
	 */
	public function new(stageWidth:Int, stageHeight:Int, color:Int = 0x0)
	{
		super();
		__setStage(this);
		_stageWidth = stageWidth;
		_stageHeight = stageHeight;
		_color = color;
	}

	/**
	 * Resizes the logical stage.
	 *
	 * @param width New stage width in Graphaxe points.
	 * @param height New stage height in Graphaxe points.
	 */
	public function resize(width:Int, height:Int):Void
	{
		var changed = _stageWidth != width || _stageHeight != height;
		_stageWidth = width;
		_stageHeight = height;
		__invalidateRender();
		if (changed) dispatchEvent(new ResizeEvent(width, height));
	}

	/**
	 * Dispatches `ENTER_FRAME` to registered listeners.
	 *
	 * @param deltaSeconds Elapsed time in seconds.
	 * @param metrics Optional metrics sink updated with timing and listener counts.
	 */
	@:noCompletion
	@:dox(hide)
	public function advanceEnterFrame(deltaSeconds:Float, ?metrics:UpdatePhaseMetrics):Void
	{
		var listenerCount = _enterFrameListeners.length;
		if (metrics != null) metrics.enterFrameListenerCount = listenerCount;
		if (listenerCount == 0)
		{
			if (metrics != null) metrics.enterFrameUs = 0.0;
			return;
		}

		var startUs = metrics != null ? nowUs() : 0.0;
		var event = _enterFrameEvent.resetTo(deltaSeconds);
		if (listenerCount == 1)
		{
			_enterFrameListeners[0].dispatchEvent(event);
			if (metrics != null) metrics.enterFrameUs = nowUs() - startUs;
			return;
		}

		var depth = _enterFrameSnapshotDepth++;
		var snapshot = depth < _enterFrameSnapshotPool.length ? _enterFrameSnapshotPool[depth] : null;
		if (snapshot == null)
		{
			snapshot = [];
			_enterFrameSnapshotPool.push(snapshot);
		}

		snapshot.resize(listenerCount);
		for (index in 0...listenerCount)
		{
			snapshot[index] = _enterFrameListeners[index];
		}

		try
		{
			for (index in 0...listenerCount)
			{
				snapshot[index].dispatchEvent(event);
			}
		}
		catch (error:Dynamic)
		{
			snapshot.resize(0);
			_enterFrameSnapshotDepth--;
			throw error;
		}

		snapshot.resize(0);
		_enterFrameSnapshotDepth--;

		if (metrics != null) metrics.enterFrameUs = nowUs() - startUs;
	}

	/** Dispatches the stage-level `RENDER` event to registered listeners, then paints the canvases that were drawn on, by them too. */
	@:noCompletion
	@:dox(hide)
	public function advanceRender():Void
	{
		tellRenderListeners();

		// Backwards, as each leaves the list when it is painted
		var index = _unpainted.length;
		while (--index >= 0) _unpainted[index].sync();
	}

	private function tellRenderListeners():Void
	{
		var listenerCount = _renderListeners.length;
		if (listenerCount == 0) return;

		var event = _renderEvent.reset(Event.RENDER);
		if (listenerCount == 1)
		{
			_renderListeners[0].dispatchEvent(event);
			return;
		}

		var depth = _renderSnapshotDepth++;
		var snapshot = depth < _renderSnapshotPool.length ? _renderSnapshotPool[depth] : null;
		if (snapshot == null)
		{
			snapshot = [];
			_renderSnapshotPool.push(snapshot);
		}

		snapshot.resize(listenerCount);
		for (index in 0...listenerCount)
		{
			snapshot[index] = _renderListeners[index];
		}

		try
		{
			for (index in 0...listenerCount)
			{
				snapshot[index].dispatchEvent(event);
			}
		}
		catch (error:Dynamic)
		{
			snapshot.resize(0);
			_renderSnapshotDepth--;
			throw error;
		}

		snapshot.resize(0);
		_renderSnapshotDepth--;
	}

	/**
	 * Returns the current render revision number.
	 *
	 * @return Monotonic revision that increments when render state changes.
	 */
	public inline function getRenderRevision():Int
	{
		return _renderRevision;
	}

	/**
	 * Performs a stage-space hit test.
	 *
	 * @param stageX Stage x-coordinate.
	 * @param stageY Stage y-coordinate.
	 * @return Topmost hit target, or the stage itself when the point lies inside stage bounds.
	 */
	public override function hitTest(stageX:Float, stageY:Float):DisplayObject
	{
		return __hitTestLocal(stageX, stageY);
	}

	@:dox(hide)
	@:noCompletion
	public override function __hitTestLocal(localX:Float, localY:Float):DisplayObject
	{
		if (!visible || !interactive) return null;
		if (localX < 0.0 || localY < 0.0 || localX > _stageWidth || localY > _stageHeight) return null;

		var target = super.__hitTestLocal(localX, localY);
		return target != null ? target : this;
	}

	/**
	 * Returns the logical stage bounds in another coordinate space.
	 *
	 * @param targetSpace Target coordinate space, or `null` for stage space.
	 * @param out Optional rectangle to reuse.
	 * @return Stage bounds in the requested coordinate space.
	 */
	public function getStageBounds(?targetSpace:DisplayObject, ?out:Rectangle):Rectangle
	{
		if (out == null) out = new Rectangle();
		out.setTo(0.0, 0.0, _stageWidth, _stageHeight);
		if (targetSpace == this || targetSpace == null) return out;
		return getTransformationMatrix(targetSpace).transformBounds(out, out);
	}

	/**
	 * Returns the current screen-space viewport mapped into another coordinate space.
	 *
	 * @param targetSpace Target coordinate space, or `null` for stage space.
	 * @param out Optional rectangle to reuse.
	 * @return Screen bounds in the requested coordinate space.
	 */
	public function getScreenBounds(?targetSpace:DisplayObject, ?out:Rectangle):Rectangle
	{
		if (out == null) out = new Rectangle();
		var runtime = graphaxeRuntime;
		var view = runtime != null ? runtime.__getViewportUnsafe() : null;
		if (view == null)
		{
			return getStageBounds(targetSpace, out);
		}

		var scaleX = view.width != 0 ? _stageWidth / view.width : 1.0;
		var scaleY = view.height != 0 ? _stageHeight / view.height : 1.0;
		out.setTo(-view.x * scaleX, -view.y * scaleY, view.width * scaleX, view.height * scaleY);
		if (targetSpace == this || targetSpace == null) return out;
		return getTransformationMatrix(targetSpace).transformBounds(out, out);
	}

	/**
	 * Returns the stage camera position used by 3D display objects.
	 *
	 * @param space Optional coordinate space to convert into.
	 * @param out Optional vector to reuse.
	 * @return Camera position in the requested coordinate space.
	 */
	public function getCameraPosition(?space:DisplayObject, ?out:Vector3D):Vector3D
	{
		if (out == null) out = new Vector3D();
		var globalX = _stageWidth * 0.5 + _projectionOffset.x;
		var globalY = _stageHeight * 0.5 + _projectionOffset.y;
		var globalZ = -focalLength;

		if (space == null)
		{
			return out.setTo(globalX, globalY, globalZ);
		}

		var local = space.globalToLocal(globalX, globalY);
		return out.setTo(local.x, local.y, globalZ);
	}

	@:dox(hide)
	@:allow(gx.display.DisplayObject)
	@:allow(gx.display.DisplayObjectContainer)
	private function __invalidateRender():Void
	{
		if (_renderDirty) return;

		_renderDirty = true;
		_renderRevision++;
	}

	@:dox(hide)
	@:allow(gx.rendering.Painter)
	private function __consumeRenderRevision():Int
	{
		_renderDirty = false;
		return _renderRevision;
	}

	@:dox(hide)
	@:allow(gx.display.DisplayObject)
	private function __addEnterFrameListener(target:DisplayObject):Void
	{
		if (_enterFrameListeners.indexOf(target) == -1)
		{
			_enterFrameListeners.push(target);
		}
	}

	@:dox(hide)
	@:allow(gx.display.DisplayObject)
	private function __removeEnterFrameListener(target:DisplayObject):Void
	{
		_enterFrameListeners.remove(target);
	}

	@:dox(hide)
	@:allow(gx.display.DisplayObject)
	private function __addRenderListener(target:DisplayObject):Void
	{
		if (_renderListeners.indexOf(target) == -1)
		{
			_renderListeners.push(target);
		}
	}

	@:dox(hide)
	@:allow(gx.display.DisplayObject)
	private function __removeRenderListener(target:DisplayObject):Void
	{
		_renderListeners.remove(target);
	}

	@:dox(hide)
	@:allow(gx.display.Canvas)
	private function __addUnpainted(canvas:Canvas):Void
	{
		_unpainted.push(canvas);
	}

	@:dox(hide)
	@:allow(gx.display.Canvas)
	private function __removeUnpainted(canvas:Canvas):Void
	{
		if (_unpainted[_unpainted.length - 1] == canvas) _unpainted.pop();
		else _unpainted.remove(canvas);
	}

	private function get_color():Int
	{
		return _color;
	}

	private function set_color(value:Int):Int
	{
		if (_color == value) return value;
		_color = value;
		__invalidateRender();
		return value;
	}

	private function get_stageWidth():Int
	{
		return _stageWidth;
	}

	private function set_stageWidth(value:Int):Int
	{
		if (_stageWidth == value) return value;
		_stageWidth = value;
		__invalidateRender();
		return value;
	}

	private function get_stageHeight():Int
	{
		return _stageHeight;
	}

	private function get_focus():DisplayObject
	{
		return _focus;
	}

	private function get_mouseX():Float
	{
		return graphaxeRuntime != null ? @:privateAccess graphaxeRuntime.mouseGlobalX : 0.0;
	}

	private function get_mouseY():Float
	{
		return graphaxeRuntime != null ? @:privateAccess graphaxeRuntime.mouseGlobalY : 0.0;
	}

	private function get_window():gx.runtime.Window
	{
		return graphaxeRuntime != null ? graphaxeRuntime.window : null;
	}

	private function set_focus(value:DisplayObject):DisplayObject
	{
		var resolved = value != null && value.stage == this ? value.__getFocusTarget() : null;
		if (_focus == resolved) return resolved;

		var previous = _focus;
		_focus = resolved;

		if (previous != null)
		{
			previous.dispatchEvent(new FocusEvent(FocusEvent.FOCUS_OUT, resolved));
		}

		if (resolved != null)
		{
			resolved.dispatchEvent(new FocusEvent(FocusEvent.FOCUS_IN, previous));
		}

		return resolved;
	}

	private function set_stageHeight(value:Int):Int
	{
		if (_stageHeight == value) return value;
		_stageHeight = value;
		__invalidateRender();
		return value;
	}

	private override function get_focalLength():Float
	{
		return _stageWidth / (2.0 * Math.tan(_fieldOfView * 0.5));
	}

	private override function set_focalLength(value:Float):Float
	{
		if (value <= 0.0) return value;
		_fieldOfView = 2.0 * Math.atan(_stageWidth / (2.0 * value));
		__invalidateRender();
		return value;
	}

	private function get_fieldOfView():Float
	{
		return _fieldOfView;
	}

	private function set_fieldOfView(value:Float):Float
	{
		if (_fieldOfView == value) return value;
		_fieldOfView = value;
		__invalidateRender();
		return value;
	}

	private function get_projectionOffset():Point
	{
		return _projectionOffset;
	}

	private function set_projectionOffset(value:Point):Point
	{
		if (value == null) value = new Point();
		_projectionOffset.copyFrom(value);
		__invalidateRender();
		return _projectionOffset;
	}

	private function get_cameraPosition():Vector3D
	{
		return getCameraPosition(null, _cameraPosition);
	}

	private function get_viewport():Rectangle
	{
		var view = graphaxeRuntime != null ? graphaxeRuntime.__getViewportUnsafe() : null;
		if (view == null)
		{
			return _screenBoundsHelper.setTo(0.0, 0.0, _stageWidth, _stageHeight);
		}

		return _screenBoundsHelper.setTo(view.x, view.y, view.width, view.height);
	}

	private inline function get_viewPort():Rectangle
	{
		return get_viewport();
	}

	private static inline function nowUs():Float
	{
		return TimeTools.nowMicroseconds();
	}
}
