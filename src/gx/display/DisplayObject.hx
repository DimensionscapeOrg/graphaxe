package gx.display;
import gx.events.Event;
import gx.events.EventDispatcher;
import gx.events.EventType;
import gx.errors.ArgumentError;
import gx.errors.NotSupportedError;
import gx.errors.StateError;
import gx.filters.FragmentFilter;
import gx.math.Matrix;
import gx.math.Point;
import gx.math.Rectangle;
import gx.textures.RenderTexture;
import gx.utils.Align;
import gx.utils.CursorStyle;

/**
 * Base class for every object that can appear in the Graphaxe display tree.
 *
 * Instances participate in the standard Graphaxe lifecycle, frame, focus, pointer, mouse,
 * touch, and keyboard event flow.
 *
 * @event Event.ADDED Dispatched when the object is added to a parent container.
 * @event Event.ADDED_TO_STAGE Dispatched when the object enters the stage tree.
 * @event Event.REMOVED Dispatched when the object is removed from its parent container.
 * @event Event.REMOVED_FROM_STAGE Dispatched when the object leaves the stage tree.
 * @event Event.ENTER_FRAME Dispatched once per frame while the object is on stage and listening for it.
 * @event Event.RENDER Dispatched before rendering when the object is on stage and listening for it.
 * @event Event.FOCUS_IN Dispatched when stage focus moves to this object.
 * @event Event.FOCUS_OUT Dispatched when stage focus moves away from this object.
 * @event PointerEvent.POINTER Dispatched for Graphaxe pointer input that targets this object.
 * @event TouchEvent.TOUCH Dispatched as touch compatibility input for touch-device pointers.
 * @event MouseEvent.CLICK Dispatched after a primary-button click on this object.
 * @event MouseEvent.DOUBLE_CLICK Dispatched after a double primary-button click on this object.
 * @event MouseEvent.MIDDLE_CLICK Dispatched after a middle-button click on this object.
 * @event MouseEvent.MIDDLE_MOUSE_DOWN Dispatched when the middle mouse button is pressed on this object.
 * @event MouseEvent.MIDDLE_MOUSE_UP Dispatched when the middle mouse button is released on this object.
 * @event MouseEvent.MOUSE_DOWN Dispatched when the primary mouse button is pressed on this object.
 * @event MouseEvent.MOUSE_MOVE Dispatched when the mouse moves over this object.
 * @event MouseEvent.MOUSE_OUT Dispatched when the pointer leaves this object but remains in the display tree.
 * @event MouseEvent.MOUSE_OVER Dispatched when the pointer enters this object.
 * @event MouseEvent.MOUSE_UP Dispatched when the primary mouse button is released on this object.
 * @event MouseEvent.MOUSE_WHEEL Dispatched when wheel input is routed through this object.
 * @event MouseEvent.ROLL_OUT Dispatched when the pointer leaves this object or one of its descendants.
 * @event MouseEvent.ROLL_OVER Dispatched when the pointer enters this object or one of its descendants.
 * @event MouseEvent.RIGHT_CLICK Dispatched after a right-button click on this object.
 * @event MouseEvent.RIGHT_MOUSE_DOWN Dispatched when the right mouse button is pressed on this object.
 * @event MouseEvent.RIGHT_MOUSE_UP Dispatched when the right mouse button is released on this object.
 * @event KeyboardEvent.KEY_DOWN Dispatched to the focused object, or bubbled through its ancestors, on key down.
 * @event KeyboardEvent.KEY_UP Dispatched to the focused object, or bubbled through its ancestors, on key up.
 */
class DisplayObject extends EventDispatcher implements gx.motion.tween.Tweenable
{
	@:allow(gx.display)
	@:allow(gx.rendering.Painter)
	@:allow(gx.video.Video)
	private static inline final KIND_DISPLAY_OBJECT:Int = 0;
	@:allow(gx.display)
	@:allow(gx.rendering.Painter)
	@:allow(gx.video.Video)
	private static inline final KIND_CONTAINER:Int = 1;
	@:allow(gx.display)
	@:allow(gx.rendering.Painter)
	@:allow(gx.video.Video)
	private static inline final KIND_MESH:Int = 2;
	@:allow(gx.display)
	@:allow(gx.rendering.Painter)
	@:allow(gx.video.Video)
	private static inline final KIND_PROJECTED_SPRITE:Int = 3;
	@:allow(gx.display)
	@:allow(gx.rendering.Painter)
	@:allow(gx.video.Video)
	private static inline final KIND_TILE_MAP:Int = 4;
	@:allow(gx.display)
	@:allow(gx.rendering.Painter)
	@:allow(gx.video.Video)
	private static inline final KIND_TILE_MAP_VIEW:Int = 5;
	@:allow(gx.display)
	@:allow(gx.rendering.Painter)
	@:allow(gx.video.Video)
	private static inline final KIND_CANVAS:Int = 6;
	@:allow(gx.display)
	@:allow(gx.rendering.Painter)
	@:allow(gx.video.Video)
	private static inline final KIND_VIDEO:Int = 7;
	@:allow(gx.display)
	@:allow(gx.rendering.Painter)
	@:allow(gx.video.Video)
	private static inline final KIND_RENDER_VIEW:Int = 8;
	@:allow(gx.display)
	@:allow(gx.rendering.Painter)
	@:allow(gx.video.Video)
	private static inline final KIND_GPU_VIEW:Int = KIND_RENDER_VIEW;

	/** Opacity multiplier in the range `0..1`. */
	@:tween(gx.motion.tween.TweenProperty.ALPHA)
	public var alpha(get, set):Float;
	/** Top-most ancestor in this object's parent chain. */
	public var base(get, never):DisplayObject;
	/** Blend and compositing mode used when rendering the object. */
	public var blendMode(get, set):BlendMode;
	/** Bounds in the parent's coordinate space. */
	public var bounds(get, never):Rectangle;
	/** Optional local clip rectangle applied before rendering and hit testing. */
	public var clipRect(get, set):Rectangle;
	/** Cursor preference when the pointer hovers this object. */
	public var cursor(get, set):CursorStyle;
	/** Optional filter attached to the object for rendering. */
	public var filter(get, set):FragmentFilter;
	/**
	 * Optional filter for what lies behind the object, like CSS `backdrop-filter`: before the object draws, the part
	 * of the target already drawn under its bounds is copied, run through this filter and drawn back under the
	 * object, inside its mask and clip rectangle. A `BackdropBlurFilter` makes frosted glass. Inside a filtered or
	 * source-cached ancestor, the backdrop is what that ancestor has drawn so far. Costs nothing while null.
	 */
	public var backdropFilter(get, set):FragmentFilter;
	/** Height in the parent's coordinate space. */
	@:tween(gx.motion.tween.TweenProperty.HEIGHT)
	public var height(get, set):Float;
	/** Whether rendering currently uses a flattened snapshot texture. */
	public var isFlattened(get, never):Bool;
	/** Optional mask display object applied to rendering and hit testing. */
	public var mask(get, set):DisplayObject;
	/** Optional object name. */
	public var name:String;
	/** Parent container, or `null` when detached. */
	public var parent(default, null):DisplayObjectContainer;
	/** Local pivot x-coordinate. */
	@:tween(gx.motion.tween.TweenProperty.PIVOT_X)
	public var pivotX(get, set):Float;
	/** Local pivot y-coordinate. */
	@:tween(gx.motion.tween.TweenProperty.PIVOT_Y)
	public var pivotY(get, set):Float;
	/** Highest non-stage ancestor, or `null` when detached. */
	public var root(get, never):DisplayObject;
	/** Rotation in radians. */
	@:tween(gx.motion.tween.TweenProperty.ROTATION)
	public var rotation(get, set):Float;
	/** Owning runtime when the object is on stage. */
	public var runtime(get, never):gx.runtime.GraphaxeRuntime;
	/** Uniform scale alias that reads and writes both `scaleX` and `scaleY`. */
	@:tween(gx.motion.tween.TweenProperty.SCALE)
	public var scale(get, set):Float;
	/** Horizontal scale factor. */
	@:tween(gx.motion.tween.TweenProperty.SCALE_X)
	public var scaleX(get, set):Float;
	/** Vertical scale factor. */
	@:tween(gx.motion.tween.TweenProperty.SCALE_Y)
	public var scaleY(get, set):Float;
	/** Horizontal skew in radians. */
	@:tween(gx.motion.tween.TweenProperty.SKEW_X)
	public var skewX(get, set):Float;
	/** Vertical skew in radians. */
	@:tween(gx.motion.tween.TweenProperty.SKEW_Y)
	public var skewY(get, set):Float;
	/** Owning stage, or `null` when detached. */
	public var stage(get, never):Stage;
	/** Whether the object participates in rendering and input hit testing. */
	public var interactive:Bool = true;
	/** Optional context menu. Descendants inherit the nearest attached menu. */
	public var contextMenu(get, set):gx.ui.ContextMenu;
	private var _contextMenu:gx.ui.ContextMenu;
	/** Suppress context menus without changing text selection or pointer interaction. */
	public var contextMenuEnabled:Bool = true;
	/** Local transformation matrix. */
	public var transformationMatrix(get, set):Matrix;
	/** Whether the object is visible. */
	public var visible(get, set):Bool;
	/**
	 * Whether this object and its children draw at the viewport's full resolution when the stage itself renders smaller
	 * or through antialiasing ({@link gx.runtime.GraphaxeRuntime.renderScale}, `antialiasMode`): for text and interface,
	 * whose sharpness matters more than their fill. In those modes the subtree is left out of the scene's render and
	 * drawn over the presented result, so it draws above everything else in the stage; set it on a whole layer (a HUD,
	 * a lobby's names and chat), not on one field in the middle of a scene. The clip rectangles and masks above it cut it
	 * all the same, as finely as it is drawn. Inside a filtered, cached or composited ancestor it draws with that
	 * ancestor instead. At full scale with no antialiasing it changes nothing.
	 */
	public var nativeResolution(get, set):Bool;
	/** Width in the parent's coordinate space. */
	@:tween(gx.motion.tween.TweenProperty.WIDTH)
	public var width(get, set):Float;
	/** Local x-position. */
	@:tween(gx.motion.tween.TweenProperty.X)
	public var x(get, set):Float;
	/** Local y-position. */
	@:tween(gx.motion.tween.TweenProperty.Y)
	public var y(get, set):Float;

	private var _alpha:Float = 1.0;
	private var _blendMode:BlendMode = BlendMode.NORMAL;
	private var _boundsHelper:Rectangle = new Rectangle();
	@:allow(gx.rendering.Painter)
	private var _clipRect:Rectangle = null;
	private var _cursor:CursorStyle = CursorStyle.INHERIT;
	private var _filter:FragmentFilter = null;
	@:allow(gx.rendering.Painter)
	private var _backdropFilter:FragmentFilter = null;
	@:allow(gx.rendering.Painter)
	private var _flattenBounds:Rectangle = new Rectangle();
	private var _flattenBoundsHelper:Rectangle = new Rectangle();
	private var _flattenCaptureMatrix:Matrix = new Matrix();
	@:allow(gx.rendering.Painter)
	private var _flattenTexture:RenderTexture = null;
	private var _localMatrixCache:Matrix = new Matrix();
	private var _localMatrixDirty:Bool = true;
	private var _mask:DisplayObject = null;
	@:allow(gx.display)
	@:allow(gx.rendering.Painter)
	private var _renderKind:Int = KIND_DISPLAY_OBJECT;
	private var _maskOwner:DisplayObject = null;
	/** The masks that are being asked whether they cover a point. */
	private static final masksInHand:Array<DisplayObject> = [];
	@:allow(gx.display.DisplayObjectContainer)
	@:allow(gx.display.MovieClip)
	private var _movieClipSubtreeCount:Int = 0;
	private var _pivotX:Float = 0.0;
	private var _pivotY:Float = 0.0;
	private var _rotation:Float = 0.0;
	private var _scaleX:Float = 1.0;
	private var _scaleY:Float = 1.0;
	private var _skewX:Float = 0.0;
	private var _skewY:Float = 0.0;
	@:allow(gx.display.DisplayObjectContainer)
	private var _hasSourceCacheAncestor:Bool = false;
	/** It is a mask, or in one: what that masks looks different when this does. */
	private var _inMask:Bool = false;
	private var _stage:Stage = null;
	/** Whether it heard of the stage it is on: `ADDED_TO_STAGE` comes once, however its ancestors' listeners move it. */
	@:allow(gx.display.DisplayObjectContainer)
	private var _toldOfStage:Bool = false;
	private var _hitTestMaskPointHelper:Point = new Point();
	private var _hitTestMaskPointAltHelper:Point = new Point();
	private var _transformationHelper:Matrix = new Matrix();
	private var _transformationHelperAlt:Matrix = new Matrix();
	private var _transformationStackHelper:Array<DisplayObject> = [];
	private var _visible:Bool = true;
	@:allow(gx.rendering.Painter) private var _nativeResolution:Bool = false;
	private var _x:Float = 0.0;
	private var _y:Float = 0.0;

	/** Something in the object changed since its extent was last worked out. */
	@:allow(gx.display) @:allow(gx.rendering.Painter)
	private static inline final EXTENT_UNKNOWN:Int = 0;
	/** It draws nothing. */
	@:allow(gx.display) @:allow(gx.rendering.Painter)
	private static inline final EXTENT_NOWHERE:Int = 1;
	/** It draws nothing outside `_extentLeft` to `_extentBottom`. */
	@:allow(gx.display) @:allow(gx.rendering.Painter)
	private static inline final EXTENT_KNOWN:Int = 2;
	/** Where it draws can't be told without drawing it. */
	@:allow(gx.display) @:allow(gx.rendering.Painter)
	private static inline final EXTENT_ANYWHERE:Int = 3;
	/** Text moves its glyphs on to whole pixels as it's drawn, which is after it was measured. */
	private static inline final EXTENT_SETTLES_BY:Float = 2.0;
	/** An object that takes long to measure, and changed in this many frames, is left unmeasured. */
	private static inline final EXTENT_SETTLING_FRAMES:Int = 30;
	/** The frames drawn so far, by any runtime. */
	@:allow(gx.rendering.Painter)
	private static var __extentFrame:Int = 0;

	// Where the object and everything in it draws, in its parent's space, so what is off the screen is left out. It takes in
	// what a clip rectangle hides, which is left to the drawing. Where it is known for an object, it is known (or beside the
	// point) for everything visible in it.
	@:allow(gx.display) @:allow(gx.rendering.Painter)
	private var _extentState:Int = EXTENT_UNKNOWN;
	@:allow(gx.display) @:allow(gx.rendering.Painter)
	private var _extentLeft:Float = 0.0;
	@:allow(gx.display) @:allow(gx.rendering.Painter)
	private var _extentTop:Float = 0.0;
	@:allow(gx.display) @:allow(gx.rendering.Painter)
	private var _extentRight:Float = 0.0;
	@:allow(gx.display) @:allow(gx.rendering.Painter)
	private var _extentBottom:Float = 0.0;
	/** The frame its extent was last lost in. */
	private var _extentLostAt:Int = -EXTENT_SETTLING_FRAMES;
	@:allow(gx.rendering.Painter)
	@:allow(gx.runtime.GraphaxeRuntime)
	private var __renderBlendOverride:Null<BlendMode> = null;

	/** Creates a detached display object. */
	public function new()
	{
		super();
	}

	private function get_contextMenu():gx.ui.ContextMenu return _contextMenu;
	private function set_contextMenu(value:gx.ui.ContextMenu):gx.ui.ContextMenu {
		if (_contextMenu == value) return value;
		gx.ui.ContextMenu.dismissFor(this);
		_contextMenu = value;
		// Generic display objects only need a listener when a menu is attached.
		if (!hasDefaultContextMenu()) {
			if (value != null) addEventListener(gx.events.MouseEvent.RIGHT_CLICK, onContextMenu);
			else removeEventListener(gx.events.MouseEvent.RIGHT_CLICK, onContextMenu);
		}
		return value;
	}
	private function hasDefaultContextMenu():Bool return false;
	/** Text controls override this to supply selection-aware built-in actions. */
	private function onContextMenu(event:gx.events.MouseEvent):Void {
		var target:DisplayObject = Std.isOfType(event.target, DisplayObject) ? cast event.target : this;
		if (gx.ui.ContextMenu.ownerFor(target) != null) {
			gx.ui.ContextMenu.showFor(target, event.globalX, event.globalY, [], () -> stage != null);
			event.stopPropagation();
		}
	}

	/**
	 * Releases event listeners and attached render helpers owned by the display object.
	 *
	 * Filters are detached but not disposed automatically.
	 */
	public function dispose():Void
	{
		gx.ui.ContextMenu.dismissFor(this);
		disposeFlattenedSnapshot();

		if (_filter != null)
		{
			// Filters are attached render helpers, not owned child resources.
			// Disposing a display object detaches the filter, but callers keep
			// ownership of the filter instance and may reuse or dispose it.
			_filter.removeEventListener(Event.CHANGE, onFilterChanged);
			_filter = null;
		}
		if (_backdropFilter != null)
		{
			_backdropFilter.removeEventListener(Event.CHANGE, onFilterChanged);
			_backdropFilter = null;
		}

		if (_mask != null)
		{
			_mask.__setMaskOwner(null);
			_mask = null;
		}

		removeEventListeners();
	}

	/**
	 * Updates the clip rectangle in place without forcing callers to allocate a new
	 * `Rectangle` for every minor change.
	 *
	 * This is useful for lightweight HUD cropping and other frequently adjusted
	 * rectangular clipping scenarios.
	 */
	public function setClipRectTo(x:Float, y:Float, width:Float, height:Float):Void
	{
		if (_clipRect == null)
		{
			_clipRect = new Rectangle(x, y, width, height);
			invalidateAppearance();
			return;
		}

		if (_clipRect.x == x && _clipRect.y == y && _clipRect.width == width && _clipRect.height == height) return;
		_clipRect.setTo(x, y, width, height);
		invalidateAppearance();
	}

	/**
	 * Bakes the object's current local visual output into a render texture.
	 *
	 * The baked snapshot includes the object's own filter, mask, and clip rectangle, while alpha,
	 * visibility, transform, and parent compositing stay live after flattening. Flattening captures
	 * through the active runtime, so call it only after the object has entered the stage tree.
	 *
	 * @throws NotSupportedError When flattening is unavailable for this display-object type.
	 * @throws StateError When the object is not currently attached to a runtime yet.
	 */
	public function flatten():Void
	{
		if (Std.isOfType(this, Stage))
		{
			throw new NotSupportedError("Stage cannot be flattened.");
		}
		if (_renderKind == KIND_PROJECTED_SPRITE)
		{
			throw new NotSupportedError("Flattening sprites with active 3D transforms is not supported.");
		}

		var activeRuntime = runtime;
		if (activeRuntime == null)
		{
			var cls = Type.getClass(this);
			var displayType = cls != null ? Type.getClassName(cls) : "gx.display.DisplayObject";
			var displayLabel = (name != null && name.length > 0)
				? displayType + ' "' + name + '"'
				: displayType;
			throw new StateError(
				"Cannot flatten " + displayLabel
				+ " because it is not on stage yet. flatten() captures through the active runtime, so call it after "
				+ "Event.ADDED_TO_STAGE or after the object has been mounted/activated."
			);
		}

		var runtimeScale = resolveFlattenRuntimeScale(activeRuntime);
		var captureBounds = resolveFlattenBounds(_flattenBoundsHelper, runtimeScale);
		if (captureBounds.width <= 0.0 || captureBounds.height <= 0.0)
		{
			unflatten();
			return;
		}

		var previousTexture = _flattenTexture;
		var previousBounds = _flattenBounds.clone();
		if (previousTexture != null && previousTexture.runtime != activeRuntime)
		{
			previousTexture.dispose();
			previousTexture = null;
		}

		_flattenTexture = null;
		var captureTexture = activeRuntime.createRenderTexture(captureBounds.width, captureBounds.height, true, true, runtimeScale);
		var previousBlendMode = _blendMode;
		var previousAlpha = _alpha;
		var previousVisible = _visible;
		var previousPivotX = _pivotX;
		var previousPivotY = _pivotY;
		var previousRenderBlendOverride = __renderBlendOverride;
		var previousRotation = _rotation;
		var previousScaleX = _scaleX;
		var previousScaleY = _scaleY;
		var previousSkewX = _skewX;
		var previousSkewY = _skewY;
		var previousX = _x;
		var previousY = _y;
		var caughtError:Dynamic = null;

		try
		{
			_blendMode = BlendMode.NORMAL;
			_alpha = 1.0;
			_visible = true;
			_pivotX = 0.0;
			_pivotY = 0.0;
			_rotation = 0.0;
			_scaleX = 1.0;
			_scaleY = 1.0;
			_skewX = 0.0;
			_skewY = 0.0;
			_x = 0.0;
			_y = 0.0;
			__renderBlendOverride = BlendMode.NORMAL;
			updateLocalMatrixCache();

			_flattenCaptureMatrix.setTo(runtimeScale, 0.0, 0.0, runtimeScale, -captureBounds.x * runtimeScale, -captureBounds.y * runtimeScale);
			captureTexture.draw(this, _flattenCaptureMatrix, 1.0, true, 0x000000, 0.0);
		}
		catch (error:Dynamic)
		{
			caughtError = error;
		}

		_blendMode = previousBlendMode;
		_alpha = previousAlpha;
		_visible = previousVisible;
		_pivotX = previousPivotX;
		_pivotY = previousPivotY;
		_rotation = previousRotation;
		_scaleX = previousScaleX;
		_scaleY = previousScaleY;
		_skewX = previousSkewX;
		_skewY = previousSkewY;
		_x = previousX;
		_y = previousY;
		__renderBlendOverride = previousRenderBlendOverride;
		updateLocalMatrixCache();
		_flattenTexture = previousTexture;
		_flattenBounds.copyFrom(previousBounds);

		if (caughtError != null)
		{
			captureTexture.dispose();
			throw caughtError;
		}

		if (previousTexture != null)
		{
			previousTexture.dispose();
		}

		_flattenBounds.copyFrom(captureBounds);
		_flattenTexture = captureTexture;
		invalidateRenderState();
	}

	/** Restores live rendering after a previous {@link flatten} call. */
	public function unflatten():Void
	{
		if (_flattenTexture == null) return;
		disposeFlattenedSnapshot();
		invalidateRenderState();
	}

	/**
	 * Removes the object from its parent container.
	 *
	 * @param dispose If `true`, also disposes the object after removal.
	 */
	public function removeFromParent(dispose:Bool = false):Void
	{
		if (parent != null) parent.removeChild(this, dispose);
		else if (dispose) this.dispose();
	}

	/**
	 * Returns the local transformation matrix for the object.
	 *
	 * @param out Optional matrix to reuse.
	 * @return The local transformation matrix.
	 */
	public function getLocalMatrix(?out:Matrix):Matrix
	{
		if (_localMatrixDirty)
		{
			updateLocalMatrixCache();
		}

		if (out == null) return _localMatrixCache;
		return out.copyFrom(_localMatrixCache);
	}

	/**
	 * Returns the concatenated transformation matrix from this object to stage space.
	 *
	 * @param out Optional matrix to reuse.
	 * @return World transformation matrix.
	 */
	public function getWorldMatrix(?out:Matrix):Matrix
	{
		return getTransformationMatrix(null, out);
	}

	/**
	 * Returns the transformation matrix from this object into another coordinate space.
	 *
	 * @param targetSpace Target coordinate space, or `null` for stage space.
	 * @param out Optional matrix to reuse.
	 * @return Transform from this object into the target space.
	 */
	public function getTransformationMatrix(?targetSpace:DisplayObject, ?out:Matrix):Matrix
	{
		if (out == null) out = new Matrix();
		else out.identity();

		if (targetSpace == this)
		{
			return out;
		}
		else if (targetSpace == parent || (targetSpace == null && parent == null))
		{
			return out.copyFrom(transformationMatrix);
		}

		if (targetSpace == null)
		{
			var stack = _transformationStackHelper;
			stack.resize(0);
			var current:DisplayObject = this;
			while (current != null)
			{
				stack.push(current);
				current = current.parent;
			}

			var index = stack.length - 1;
			while (index >= 0)
			{
				out.concat(stack[index].transformationMatrix);
				index--;
			}

			stack.resize(0);
			return out;
		}

		var selfToBase = getTransformationMatrix(null, out);
		var targetToBase = targetSpace.getTransformationMatrix(null, _transformationHelperAlt);
		targetToBase.invert();
		return Matrix.multiply(targetToBase, selfToBase, out);
	}

	/**
	 * Returns the object's bounds in another coordinate space.
	 *
	 * @param targetSpace Target coordinate space, or `null` for stage space.
	 * @param out Optional rectangle to reuse.
	 * @return Bounds in the requested coordinate space.
	 */
	public function getBounds(?targetSpace:DisplayObject, ?out:Rectangle):Rectangle
	{
		if (out == null) out = new Rectangle();
		var localBounds = getLocalBounds(_boundsHelper);
		if (targetSpace == this) return out.copyFrom(localBounds);
		return getTransformationMatrix(targetSpace, _transformationHelper).transformBounds(localBounds, out);
	}

	/**
	 * Performs a stage-space hit test against the object.
	 *
	 * @param stageX Stage x-coordinate.
	 * @param stageY Stage y-coordinate.
	 * @return The object itself when it is hit, otherwise `null`.
	 */
	public function hitTest(stageX:Float, stageY:Float):DisplayObject
	{
		if (!visible || !interactive) return null;
		var local = globalToLocal(stageX, stageY);
		return __hitTestLocal(local.x, local.y);
	}

	@:dox(hide)
	@:noCompletion
	public function __hitTestLocal(localX:Float, localY:Float):DisplayObject
	{
		if (!__passesHitTestMaskAndClip(localX, localY)) return null;
		return getLocalBounds(_boundsHelper).contains(localX, localY) ? this : null;
	}

	/** @return Untransformed local bounds width. */
	public function getLocalBoundsWidth():Float
	{
		return 0.0;
	}

	/** @return Untransformed local bounds height. */
	public function getLocalBoundsHeight():Float
	{
		return 0.0;
	}

	/**
	 * Returns the object's untransformed local bounds.
	 *
	 * @param out Optional rectangle to reuse.
	 * @return Local bounds rectangle.
	 */
	public function getLocalBounds(?out:Rectangle):Rectangle
	{
		if (out == null) out = new Rectangle();
		return out.setTo(0.0, 0.0, getLocalBoundsWidth(), getLocalBoundsHeight());
	}

	/**
	 * Whether a stage point would show this object: the object and every ancestor are visible, and the point is
	 * inside each of their clip rectangles and masks. It says nothing of the object's own bounds (use `getBounds` or
	 * `hitTest` for that), so a list clipped to a window can ask whether the pointer is over the window's open part.
	 * Allocates nothing.
	 *
	 * @param stageX Stage x-coordinate.
	 * @param stageY Stage y-coordinate.
	 * @return `false` when something hides or clips the point away.
	 */
	public function showsPoint(stageX:Float, stageY:Float):Bool
	{
		var node = this;
		while (node != null)
		{
			if (!node.visible) return false;
			if (node._clipRect != null || node._mask != null)
			{
				var local = node.globalToLocal(stageX, stageY, node._hitTestMaskPointAltHelper);
				var localX = local.x, localY = local.y;
				if (node._clipRect != null && !node._clipRect.contains(localX, localY)) return false;
				if (node._mask != null && !node.__maskCoversLocal(localX, localY)) return false;
			}
			node = node.parent;
		}
		return true;
	}

	/**
	 * Converts a local point into stage coordinates.
	 *
	 * @param localX Local x-coordinate.
	 * @param localY Local y-coordinate.
	 * @param out Optional point to reuse.
	 * @return Point in stage coordinates.
	 */
	public function localToGlobal(localX:Float = 0.0, localY:Float = 0.0, ?out:Point):Point
	{
		return getTransformationMatrix(null, _transformationHelper).transformPoint(localX, localY, out);
	}

	/**
	 * Converts a stage-space point into the object's local coordinates.
	 *
	 * @param globalX Stage x-coordinate.
	 * @param globalY Stage y-coordinate.
	 * @param out Optional point to reuse.
	 * @return Point in local coordinates.
	 */
	public function globalToLocal(globalX:Float, globalY:Float, ?out:Point):Point
	{
		var inverse = getTransformationMatrix(null, _transformationHelper).invert();
		return inverse.transformPoint(globalX, globalY, out);
	}

	/**
	 * Aligns the pivot inside the local bounds.
	 *
	 * @param horizontalAlign Horizontal alignment.
	 * @param verticalAlign Vertical alignment.
	 */
	public function alignPivot(horizontalAlign:Align = Align.CENTER, verticalAlign:Align = Align.CENTER):Void
	{
		var localBounds = getLocalBounds(_boundsHelper);
		pivotX = resolveAlignedValue(localBounds.x, localBounds.width, horizontalAlign);
		pivotY = resolveAlignedValue(localBounds.y, localBounds.height, verticalAlign);
	}

	/**
	 * Dispatches a bubbling event with a plain payload. As with `dispatch`, only the types of plain events compile.
	 *
	 * @param type Event type name.
	 * @param data Optional event payload.
	 */
	public function dispatchBubble(type:EventType<Event>, data:Dynamic = null):Void
	{
		var event = new Event(type, true, data);
		dispatchBubbleEvent(event);
	}

	/**
	 * Dispatches an existing event instance through this object's parent chain.
	 *
	 * @param event Event to dispatch.
	 */
	public function dispatchBubbleEvent(event:Event):Void
	{
		if (event == null) return;
		event.setTarget(this);

		var current:DisplayObject = this;
		while (current != null)
		{
			event.setCurrentTarget(current);
			current.dispatchLocal(event);
			if (event.propagationStopped) break;
			current = current.parent;
		}
	}

	/** @return The parent: a bubbling event goes on to it. */
	public override function getEventParent():Null<emitter.Emitter>
	{
		return parent;
	}

	// The stage calls an object for ENTER_FRAME and RENDER from its first listener of the type to its last, however
	// they come and go (adding, removing, `removeEventListeners`, a `once` listener called).
	private override function listenersChanged(type:String, present:Bool):Void
	{
		if (type == Event.ENTER_FRAME)
		{
			updateEnterFrameRegistration(present ? null : _stage);
		}
		else if (type == Event.RENDER)
		{
			updateRenderRegistration(present ? null : _stage);
		}
	}

	/**
	 * Sets translation, rotation, scale, and pivot in one call.
	 *
	 * @param x Local x-position.
	 * @param y Local y-position.
	 * @param rotation Rotation in radians.
	 * @param scaleX Horizontal scale factor.
	 * @param scaleY Vertical scale factor.
	 * @param pivotX Local pivot x-coordinate.
	 * @param pivotY Local pivot y-coordinate.
	 */
	public inline function setTransform2D(x:Float, y:Float, rotation:Float, scaleX:Float, scaleY:Float, pivotX:Float, pivotY:Float):Void
	{
		var transformChanged = _x != x
			|| _y != y
			|| _rotation != rotation
			|| _scaleX != scaleX
			|| _scaleY != scaleY
			|| _pivotX != pivotX
			|| _pivotY != pivotY;

		if (!transformChanged) return;

		_x = x;
		_y = y;
		_rotation = normalizeAngle(rotation);
		_scaleX = scaleX;
		_scaleY = scaleY;
		_pivotX = pivotX;
		_pivotY = pivotY;
		updateLocalMatrixCache();
		invalidateRenderState();
	}

	/**
	 * Sets display-state properties in one call.
	 *
	 * @param alpha Opacity multiplier in the range `0..1`.
	 * @param blendMode Optional blend mode override.
	 * @param visible Optional visibility override.
	 */
	public inline function setDisplayState(alpha:Float, ?blendMode:Null<BlendMode>, ?visible:Null<Bool>):Void
	{
		if (blendMode != null) blendMode = normalizeBlendMode(blendMode);
		var alphaChanged = _alpha != alpha;
		var blendChanged = blendMode != null && _blendMode != blendMode;
		var visibleChanged = visible != null && _visible != visible;

		if (!alphaChanged && !blendChanged && !visibleChanged) return;

		_alpha = alpha;
		if (blendMode != null) _blendMode = blendMode;
		if (visible != null) _visible = visible;
		if (visibleChanged) __forgetParentExtent();
		invalidateAppearance();
	}

	/**
	 * Sets translation, rotation, and alpha in one call.
	 *
	 * @param x Local x-position.
	 * @param y Local y-position.
	 * @param rotation Rotation in radians.
	 * @param alpha Opacity multiplier in the range `0..1`.
	 */
	public inline function setTransformState(x:Float, y:Float, rotation:Float, alpha:Float):Void
	{
		var transformChanged = _x != x || _y != y || _rotation != rotation;
		var alphaChanged = _alpha != alpha;

		if (!transformChanged && !alphaChanged) return;

		_x = x;
		_y = y;
		_rotation = normalizeAngle(rotation);
		_alpha = alpha;

		if (transformChanged)
		{
			updateLocalMatrixCache();
		}

		invalidateRenderState();
	}

	private inline function get_stage():Stage
	{
		return _stage;
	}

	private inline function get_runtime():gx.runtime.GraphaxeRuntime
	{
		var ret = _stage != null ? _stage.graphaxeRuntime : null;
		return ret;
	}

	private inline function get_base():DisplayObject
	{
		var current:DisplayObject = this;
		while (current.parent != null) current = current.parent;
		return current;
	}

	private inline function get_root():DisplayObject
	{
		var current:DisplayObject = this;
		while (current.parent != null)
		{
			if (Std.isOfType(current.parent, Stage)) return current;
			current = current.parent;
		}
		return null;
	}

	private inline function get_bounds():Rectangle
	{
		return getBounds(parent);
	}

	private function get_width():Float
	{
		return getBounds(parent, _boundsHelper).width;
	}

	private function set_width(value:Float):Float
	{
		var actualWidth:Float;
		var scaleIsNaN = _scaleX != _scaleX;
		var scaleIsZero = _scaleX < 1e-8 && _scaleX > -1e-8;

		if (scaleIsZero || scaleIsNaN)
		{
			scaleX = 1.0;
			actualWidth = width;
		}
		else
		{
			actualWidth = Math.abs(width / _scaleX);
		}

		if (actualWidth != 0.0) scaleX = value / actualWidth;
		return value;
	}

	private function get_height():Float
	{
		return getBounds(parent, _boundsHelper).height;
	}

	private inline function get_isFlattened():Bool
	{
		return _flattenTexture != null;
	}

	private function set_height(value:Float):Float
	{
		var actualHeight:Float;
		var scaleIsNaN = _scaleY != _scaleY;
		var scaleIsZero = _scaleY < 1e-8 && _scaleY > -1e-8;

		if (scaleIsZero || scaleIsNaN)
		{
			scaleY = 1.0;
			actualHeight = height;
		}
		else
		{
			actualHeight = Math.abs(height / _scaleY);
		}

		if (actualHeight != 0.0) scaleY = value / actualHeight;
		return value;
	}

	private inline function get_transformationMatrix():Matrix
	{
		if (_localMatrixDirty)
		{
			updateLocalMatrixCache();
		}
		return _localMatrixCache;
	}

	private function set_transformationMatrix(value:Matrix):Matrix
	{
		if (value == null) value = new Matrix();

		var piQuarter = Math.PI / 4.0;
		_localMatrixCache.copyFrom(value);
		_localMatrixDirty = false;

		_pivotX = 0.0;
		_pivotY = 0.0;
		_x = value.tx;
		_y = value.ty;
		_skewX = Math.atan(-value.c / value.d);
		_skewY = Math.atan(value.b / value.a);

		if (_skewX != _skewX) _skewX = 0.0;
		if (_skewY != _skewY) _skewY = 0.0;

		_scaleY = (_skewX > -piQuarter && _skewX < piQuarter) ? value.d / Math.cos(_skewX) : -value.c / Math.sin(_skewX);
		_scaleX = (_skewY > -piQuarter && _skewY < piQuarter) ? value.a / Math.cos(_skewY) : value.b / Math.sin(_skewY);

		if (isEquivalent(_skewX, _skewY))
		{
			_rotation = normalizeAngle(_skewX);
			_skewX = 0.0;
			_skewY = 0.0;
		}
		else
		{
			_rotation = 0.0;
		}

		invalidateRenderState();
		return _localMatrixCache;
	}

	private inline function get_alpha():Float
	{
		return _alpha;
	}

	private inline function get_clipRect():Rectangle
	{
		return _clipRect == null ? null : _clipRect.clone();
	}

	private function set_clipRect(value:Rectangle):Rectangle
	{
		if (value == null)
		{
			if (_clipRect == null) return null;
			_clipRect = null;
			invalidateAppearance();
			return null;
		}

		if (_clipRect != null && _clipRect.equals(value))
		{
			return value;
		}

		_clipRect = value.clone();
		invalidateAppearance();
		return value;
	}

	private inline function get_filter():FragmentFilter
	{
		return _filter;
	}

	private function set_filter(value:FragmentFilter):FragmentFilter
	{
		if (_filter == value) return value;
		if (_filter != null) _filter.removeEventListener(Event.CHANGE, onFilterChanged);
		_filter = value;
		if (_filter != null) _filter.addEventListener(Event.CHANGE, onFilterChanged);
		invalidateRenderState();
		return value;
	}

	private inline function get_backdropFilter():FragmentFilter
	{
		return _backdropFilter;
	}

	private function set_backdropFilter(value:FragmentFilter):FragmentFilter
	{
		if (_backdropFilter == value) return value;
		if (_backdropFilter != null) _backdropFilter.removeEventListener(Event.CHANGE, onFilterChanged);
		_backdropFilter = value;
		if (_backdropFilter != null) _backdropFilter.addEventListener(Event.CHANGE, onFilterChanged);
		invalidateRenderState();
		return value;
	}

	private inline function get_mask():DisplayObject
	{
		return _mask;
	}

	@:dox(hide)
	@:allow(gx.rendering.Painter)
	private inline function __isAssignedMask():Bool
	{
		return _maskOwner != null;
	}

	private function set_mask(value:DisplayObject):DisplayObject
	{
		if (value == this) value = null;
		if (_mask == value) return value;
		if (_mask != null) _mask.__setMaskOwner(null);
		_mask = value;
		if (_mask != null) _mask.__setMaskOwner(this);
		invalidateRenderState();
		return value;
	}

	private inline function set_alpha(value:Float):Float
	{
		var clamped = value < 0.0 ? 0.0 : (value > 1.0 ? 1.0 : value);
		if (_alpha == clamped) return value;
		_alpha = clamped;
		invalidateAppearance();
		return value;
	}

	private inline function get_blendMode():BlendMode
	{
		return _blendMode;
	}

	private inline function set_blendMode(value:BlendMode):BlendMode
	{
		value = normalizeBlendMode(value);
		if (_blendMode == value) return value;
		_blendMode = value;
		invalidateAppearance();
		return value;
	}

	private inline function get_pivotX():Float
	{
		return _pivotX;
	}

	private inline function set_pivotX(value:Float):Float
	{
		if (_pivotX == value) return value;
		_pivotX = value;
		invalidateTransformState();
		return value;
	}

	private inline function get_pivotY():Float
	{
		return _pivotY;
	}

	private inline function set_pivotY(value:Float):Float
	{
		if (_pivotY == value) return value;
		_pivotY = value;
		invalidateTransformState();
		return value;
	}

	private inline function get_rotation():Float
	{
		return _rotation;
	}

	private inline function set_rotation(value:Float):Float
	{
		value = normalizeAngle(value);
		if (_rotation == value) return value;
		_rotation = value;
		invalidateTransformState();
		return value;
	}

	private inline function get_scaleX():Float
	{
		return _scaleX;
	}

	private inline function set_scaleX(value:Float):Float
	{
		if (_scaleX == value) return value;
		_scaleX = value;
		invalidateTransformState();
		return value;
	}

	private inline function get_scaleY():Float
	{
		return _scaleY;
	}

	private inline function set_scaleY(value:Float):Float
	{
		if (_scaleY == value) return value;
		_scaleY = value;
		invalidateTransformState();
		return value;
	}

	private inline function get_scale():Float
	{
		return _scaleX;
	}

	private inline function set_scale(value:Float):Float
	{
		scaleX = value;
		scaleY = value;
		return value;
	}

	private inline function get_skewX():Float
	{
		return _skewX;
	}

	private inline function set_skewX(value:Float):Float
	{
		value = normalizeAngle(value);
		if (_skewX == value) return value;
		_skewX = value;
		invalidateTransformState();
		return value;
	}

	private inline function get_skewY():Float
	{
		return _skewY;
	}

	private inline function set_skewY(value:Float):Float
	{
		value = normalizeAngle(value);
		if (_skewY == value) return value;
		_skewY = value;
		invalidateTransformState();
		return value;
	}

	private inline function get_cursor():CursorStyle
	{
		return _cursor;
	}

	private inline function set_cursor(value:CursorStyle):CursorStyle
	{
		_cursor = CursorStyle.resolve(value);
		return _cursor;
	}

	private inline function get_visible():Bool
	{
		return _visible;
	}

	private inline function get_nativeResolution():Bool
	{
		return _nativeResolution;
	}

	private function set_nativeResolution(value:Bool):Bool
	{
		if (_nativeResolution == value) return value;
		_nativeResolution = value;
		invalidateRenderState();
		return value;
	}

	private inline function set_visible(value:Bool):Bool
	{
		if (_visible == value) return value;
		_visible = value;
		__forgetParentExtent();
		invalidateAppearance();
		return value;
	}

	private inline function get_x():Float
	{
		return _x;
	}

	private inline function set_x(value:Float):Float
	{
		if (_x == value) return value;
		_x = value;
		invalidateTransformState();
		return value;
	}

	private inline function get_y():Float
	{
		return _y;
	}

	private inline function set_y(value:Float):Float
	{
		if (_y == value) return value;
		_y = value;
		invalidateTransformState();
		return value;
	}

	@:allow(gx.display.DisplayObjectContainer)
	@:allow(gx.display.Sprite)
	/**
		Set by objects that need their world transform each time they are drawn (text that places its
		glyphs on device pixels): the Painter then calls __onRenderTransform before drawing their children.
	**/
	@:allow(gx.rendering.Painter)
	private var __observesRenderTransform:Bool = false;

	/**
		The world transform this object is being drawn with, before its children are drawn; null when it
		is drawn through a 3D projection. Called only when __observesRenderTransform is set.
	**/
	@:allow(gx.rendering.Painter)
	private function __onRenderTransform(world:Null<Matrix>):Void {}

	/**
	 * Works out where the object draws ({@link _extentState}), if it isn't known.
	 *
	 * @return Whether it is now: not for what takes long to measure and is still changing.
	 */
	@:allow(gx.display) @:allow(gx.rendering.Painter)
	private function __knowExtent():Bool
	{
		if (_extentState != EXTENT_UNKNOWN) return true;

		var state = _flattenTexture != null || _filter != null || _backdropFilter != null ? EXTENT_ANYWHERE : __measureExtent();
		if (state == EXTENT_UNKNOWN) return false;
		// Text may only lay its glyphs out once it's drawn.
		if (state == EXTENT_NOWHERE && __observesRenderTransform) state = EXTENT_ANYWHERE;

		if (state == EXTENT_KNOWN)
		{
			// From its own space to its parent's
			var matrix = transformationMatrix;
			var left = _extentLeft, top = _extentTop, right = _extentRight, bottom = _extentBottom;
			if (__observesRenderTransform)
			{
				left -= EXTENT_SETTLES_BY;
				top -= EXTENT_SETTLES_BY;
				right += EXTENT_SETTLES_BY;
				bottom += EXTENT_SETTLES_BY;
			}
			var aLeft = matrix.a * left, aRight = matrix.a * right, cTop = matrix.c * top, cBottom = matrix.c * bottom;
			var bLeft = matrix.b * left, bRight = matrix.b * right, dTop = matrix.d * top, dBottom = matrix.d * bottom;
			_extentLeft = (aLeft < aRight ? aLeft : aRight) + (cTop < cBottom ? cTop : cBottom) + matrix.tx;
			_extentRight = (aLeft < aRight ? aRight : aLeft) + (cTop < cBottom ? cBottom : cTop) + matrix.tx;
			_extentTop = (bLeft < bRight ? bLeft : bRight) + (dTop < dBottom ? dTop : dBottom) + matrix.ty;
			_extentBottom = (bLeft < bRight ? bRight : bLeft) + (dTop < dBottom ? dBottom : dTop) + matrix.ty;
		}

		_extentState = state;
		return true;
	}

	/**
	 * Measures where the object draws in its own space, but for its clip rectangle, into `_extentLeft` to `_extentBottom`.
	 *
	 * @return `EXTENT_KNOWN`, or another of the states, which sets none of them.
	 */
	private function __measureExtent():Int
	{
		return _renderKind == KIND_DISPLAY_OBJECT ? EXTENT_NOWHERE : EXTENT_ANYWHERE;
	}

	/** Whether the object's extent was lost so lately that it is likely to be again. */
	private inline function __extentSettling():Bool
	{
		return __extentFrame - _extentLostAt < EXTENT_SETTLING_FRAMES;
	}

	/** Where the object draws may have changed, and so where everything it is in does. */
	@:allow(gx.display)
	private function __forgetExtent():Void
	{
		var object:DisplayObject = this;
		while (object != null && object._extentState != EXTENT_UNKNOWN)
		{
			object._extentState = EXTENT_UNKNOWN;
			object._extentLostAt = __extentFrame;
			object = object.parent;
		}
	}

	/** It is drawn now, or isn't: where its parent draws may have changed. */
	private inline function __forgetParentExtent():Void
	{
		if (parent != null && parent._extentState != EXTENT_UNKNOWN) parent.__forgetExtent();
	}

	@:allow(gx.display.TileMap)
	@:allow(gx.display.TileMapView)
	@:allow(gx.video.Video)
	private function invalidateRenderState():Void
	{
		if (_extentState != EXTENT_UNKNOWN) __forgetExtent();
		invalidateAppearance();
	}

	/** As {@link invalidateRenderState}, for a change that draws nothing anywhere it wasn't drawn before. */
	@:allow(gx.display)
	private function invalidateAppearance():Void
	{
		if (_hasSourceCacheAncestor && parent != null)
		{
			parent.__invalidateSubtreeCache();
		}

		if (_stage != null)
		{
			_stage.__invalidateRender();
		}
		if (_inMask) __invalidateMasked();
	}

	/** What is masked by this, or by something this is in, can be kept drawn, or be on the stage, where this isn't. */
	private function __invalidateMasked():Void
	{
		var object = this;
		while (object != null && object._inMask)
		{
			var owner = object._maskOwner;
			if (owner != null)
			{
				// Those that mask each other would go round for ever
				object._maskOwner = null;
				owner.invalidateAppearance();
				object._maskOwner = owner;
			}
			object = object.parent;
		}
	}

	private function __setMaskOwner(owner:DisplayObject):Void
	{
		_maskOwner = owner;
		__setInMask(owner != null || parent != null && parent._inMask);
	}

	@:allow(gx.display.DisplayObjectContainer)
	private function __setInMask(value:Bool):Void
	{
		_inMask = value;
	}

	private inline function invalidateTransformState():Void
	{
		_localMatrixDirty = true;
		invalidateRenderState();
	}

	@:allow(gx.display.DisplayObjectContainer)
	private function __setHasSourceCacheAncestor(value:Bool):Void
	{
		_hasSourceCacheAncestor = value;
	}

	private function onFilterChanged(event:Event):Void
	{
		invalidateRenderState();
	}

	@:dox(hide)
	@:allow(gx.display)
	@:allow(gx.text)
	@:allow(gx.ui)
	private function __passesHitTestMaskAndClip(localX:Float, localY:Float):Bool
	{
		if (!visible || !interactive) return false;

		var clipRect = _clipRect;
		if (clipRect != null && !clipRect.contains(localX, localY))
		{
			return false;
		}

		return _mask == null || __maskCoversLocal(localX, localY);
	}

	/** Whether this object's mask, which is placed in it as a child would be, covers a point in its local space. */
	private function __maskCoversLocal(localX:Float, localY:Float):Bool
	{
		// Those that mask each other come to an end, as they do when they are drawn
		if (masksInHand.indexOf(_mask) >= 0) return true;
		var matrix = _mask.getLocalMatrix(_transformationHelperAlt);
		// Scaled to nothing, it covers nothing
		if (matrix.a * matrix.d - matrix.b * matrix.c == 0.0) return false;
		matrix.invert().transformPoint(localX, localY, _hitTestMaskPointHelper);
		masksInHand.push(_mask);
		var covers = _mask.__hitTestMaskLocal(_hitTestMaskPointHelper.x, _hitTestMaskPointHelper.y) != null;
		masksInHand.pop();
		return covers;
	}

	@:dox(hide)
	@:noCompletion
	public function __hitTestMaskLocal(localX:Float, localY:Float):DisplayObject
	{
		if (!visible) return null;
		if (_clipRect != null && !_clipRect.contains(localX, localY)) return null;
		if (_mask != null && !__maskCoversLocal(localX, localY)) return null;
		return getLocalBounds(_boundsHelper).contains(localX, localY) ? this : null;
	}

	private function updateLocalMatrixCache():Void
	{
		if (_skewX == 0.0 && _skewY == 0.0)
		{
			if (_rotation == 0.0)
			{
				_localMatrixCache.setTo(_scaleX, 0.0, 0.0, _scaleY, _x - _pivotX * _scaleX, _y - _pivotY * _scaleY);
			}
			else
			{
				var cos = Math.cos(_rotation);
				var sin = Math.sin(_rotation);
				var a = _scaleX * cos;
				var b = _scaleX * sin;
				var c = _scaleY * -sin;
				var d = _scaleY * cos;
				var tx = _x - _pivotX * a - _pivotY * c;
				var ty = _y - _pivotX * b - _pivotY * d;
				_localMatrixCache.setTo(a, b, c, d, tx, ty);
			}
		}
		else
		{
			_localMatrixCache.identity();
			_localMatrixCache.scale(_scaleX, _scaleY);
			applySkew(_localMatrixCache, _skewX, _skewY);
			_localMatrixCache.rotate(_rotation);
			// Not translate(), which moves along the matrix's own axes: the position is in the parent's
			_localMatrixCache.tx = _x - _localMatrixCache.a * _pivotX - _localMatrixCache.c * _pivotY;
			_localMatrixCache.ty = _y - _localMatrixCache.b * _pivotX - _localMatrixCache.d * _pivotY;
		}

		_localMatrixDirty = false;
	}

	@:allow(gx.rendering.Painter)
	private inline function __copyConcatenatedMatrix(parentTransform:Matrix, out:Matrix):Matrix
	{
		if (_localMatrixDirty)
		{
			updateLocalMatrixCache();
		}

		if (parentTransform == null)
		{
			return out.copyFrom(_localMatrixCache);
		}

		return out.setTo(
			parentTransform.a * _localMatrixCache.a + parentTransform.c * _localMatrixCache.b,
			parentTransform.b * _localMatrixCache.a + parentTransform.d * _localMatrixCache.b,
			parentTransform.a * _localMatrixCache.c + parentTransform.c * _localMatrixCache.d,
			parentTransform.b * _localMatrixCache.c + parentTransform.d * _localMatrixCache.d,
			parentTransform.a * _localMatrixCache.tx + parentTransform.c * _localMatrixCache.ty + parentTransform.tx,
			parentTransform.b * _localMatrixCache.tx + parentTransform.d * _localMatrixCache.ty + parentTransform.ty
		);
	}

	@:allow(gx.display.DisplayObjectContainer)
	private function __setParent(value:DisplayObjectContainer):Void
	{
		parent = value;
	}

	@:allow(gx.display.DisplayObjectContainer)
	private inline function __getMovieClipSubtreeCount():Int
	{
		return _movieClipSubtreeCount;
	}

	private function __applyMovieClipSubtreeDelta(delta:Int):Void
	{
		if (delta == 0) return;
		_movieClipSubtreeCount += delta;
		if (parent != null)
		{
			parent.__applyMovieClipSubtreeDelta(delta);
		}
	}

	@:allow(gx.display.DisplayObjectContainer)
	@:allow(gx.runtime.GraphaxeRuntime)
	private function __advanceMovieClips(deltaSeconds:Float):Int
	{
		return 0;
	}

	/** What has the focus when this is given it: a part of it, for one that has a part of it do the typing. */
	@:allow(gx.display.Stage)
	private function __getFocusTarget():DisplayObject
	{
		return this;
	}

	@:allow(gx.display.DisplayObjectContainer)
	@:allow(gx.display.Stage)
	@:allow(gx.display.BitmapData)
	private function __setStage(value:Stage):Void
	{
		var previousStage = _stage;
		if (previousStage != null && previousStage != value && previousStage.focus == this)
		{
			previousStage.focus = null;
		}
		if (previousStage != value) _toldOfStage = false;
		_stage = value;
		if (_flattenTexture != null && value != null && _flattenTexture.runtime != value.graphaxeRuntime)
		{
			disposeFlattenedSnapshot();
		}
		updateEnterFrameRegistration(previousStage);
		updateRenderRegistration(previousStage);
	}

	private inline function updateEnterFrameRegistration(previousStage:Stage):Void
	{
		if (previousStage != null)
		{
			previousStage.__removeEnterFrameListener(this);
		}

		if (_stage != null && hasEventListener(Event.ENTER_FRAME))
		{
			_stage.__addEnterFrameListener(this);
		}
	}

	private inline function updateRenderRegistration(previousStage:Stage):Void
	{
		if (previousStage != null)
		{
			previousStage.__removeRenderListener(this);
		}

		if (_stage != null && hasEventListener(Event.RENDER))
		{
			_stage.__addRenderListener(this);
		}
	}

	@:dox(hide)
	@:noCompletion
	public inline function __getRenderBlendMode():BlendMode
	{
		return __renderBlendOverride != null ? __renderBlendOverride : BlendMode.toRenderMode(_blendMode);
	}

	private static inline function normalizeAngle(value:Float):Float
	{
		if (value < -Math.PI || value > Math.PI)
		{
			var twoPi = Math.PI * 2.0;
			value = value % twoPi;
			if (value <= -Math.PI) value += twoPi;
			else if (value > Math.PI) value -= twoPi;
		}
		return value;
	}

	private static inline function isEquivalent(a:Float, b:Float, epsilon:Float = 0.0001):Bool
	{
		return Math.abs(a - b) <= epsilon;
	}

	private static inline function normalizeBlendMode(value:BlendMode):BlendMode
	{
		if (value == null) value = BlendMode.NORMAL;
		if (!BlendMode.isValid(value))
		{
			throw new ArgumentError("Invalid blend mode: " + value);
		}
		#if disable_advanced_compositing
		if (BlendMode.requiresBackdrop(value))
		{
			throw new gx.errors.NotSupportedError("Advanced compositing is disabled. Rebuild without -D disable_advanced_compositing.");
		}
		#end
		return value;
	}

	private static function applySkew(matrix:Matrix, skewX:Float, skewY:Float):Void
	{
		var sinX = Math.sin(skewX);
		var cosX = Math.cos(skewX);
		var sinY = Math.sin(skewY);
		var cosY = Math.cos(skewY);

		matrix.setTo(
			matrix.a * cosY - matrix.b * sinX,
			matrix.a * sinY + matrix.b * cosX,
			matrix.c * cosY - matrix.d * sinX,
			matrix.c * sinY + matrix.d * cosX,
			matrix.tx * cosY - matrix.ty * sinX,
			matrix.tx * sinY + matrix.ty * cosX
		);
	}

	private static inline function resolveAlignedValue(position:Float, size:Float, align:Align):Float
	{
		return switch (align)
		{
			case "left", "top":
				position;
			case "right", "bottom":
				position + size;
			default:
				position + size * 0.5;
		}
	}

	private function resolveFlattenBounds(out:Rectangle, runtimeScale:Float):Rectangle
	{
		if (out == null) out = new Rectangle();
		var bounds = getLocalBounds(out);
		var clipRect = _clipRect;
		if (clipRect != null)
		{
			bounds = bounds.intersection(clipRect, out);
		}

		var filter = _filter;
		if (filter != null)
		{
			var paddingLeft = filter.getPaddingLeftForScale(runtimeScale);
			var paddingRight = filter.getPaddingRightForScale(runtimeScale);
			var paddingTop = filter.getPaddingTopForScale(runtimeScale);
			var paddingBottom = filter.getPaddingBottomForScale(runtimeScale);
			if (paddingLeft != 0.0 || paddingRight != 0.0 || paddingTop != 0.0 || paddingBottom != 0.0)
			{
				bounds.x -= paddingLeft;
				bounds.y -= paddingTop;
				bounds.width += paddingLeft + paddingRight;
				bounds.height += paddingTop + paddingBottom;
			}
		}

		extendRectangleToWholePixels(bounds, runtimeScale);
		if (bounds.width <= 0.0 || bounds.height <= 0.0)
		{
			return out.setTo(0.0, 0.0, 0.0, 0.0);
		}

		return bounds;
	}

	private inline function disposeFlattenedSnapshot():Void
	{
		if (_flattenTexture != null)
		{
			_flattenTexture.dispose();
			_flattenTexture = null;
		}

		_flattenBounds.setTo(0.0, 0.0, 0.0, 0.0);
	}

	private static inline function extendRectangleToWholePixels(rect:Rectangle, scaleFactor:Float):Void
	{
		if (rect == null || scaleFactor <= 0.0) return;

		var left = Math.floor(rect.x * scaleFactor) / scaleFactor;
		var top = Math.floor(rect.y * scaleFactor) / scaleFactor;
		var right = Math.ceil(rect.right * scaleFactor) / scaleFactor;
		var bottom = Math.ceil(rect.bottom * scaleFactor) / scaleFactor;
		rect.setTo(left, top, right - left, bottom - top);
	}

	private static inline function resolveFlattenRuntimeScale(runtime:gx.runtime.GraphaxeRuntime):Float
	{
		if (runtime != null && runtime.config != null && runtime.config.contentScaleFactor > 0.0)
		{
			return runtime.config.contentScaleFactor;
		}

		return 1.0;
	}
}
