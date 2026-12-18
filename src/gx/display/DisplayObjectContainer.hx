package gx.display;

import gx.errors.StateError;
import gx.events.Event;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.telemetry.Profile;
import gx.textures.RenderTexture;

/**
 * Display object that can own and render an ordered list of child display objects.
 */
class DisplayObjectContainer extends DisplayObject
{
	/** How far short of what it covers a child's bounds may come, by rounding on the way into its space and back. */
	private static inline final COVER_ROUNDING:Float = 0.001;
	private static var coverMatrix:Matrix = new Matrix();
	/** How many times any container's measuring stopped before its last child. */
	private static var coverStops:Int = 0;
	private static final ZONE_SORT:Int = Profile.zone("display.sortChildren");
	/** Past this many places moved, for each child there is, a list is sorted as one that isn't in order at all. */
	private static inline final SORT_STEPS_PER_CHILD:Int = 24;
	/** A container of more children than this takes long to measure. */
	private static inline final EXTENT_MANY_CHILDREN:Int = 64;

	private var boundsRect:Rectangle = new Rectangle();
	/** With `_boundsCovering`: the part of the container, in its own space, that its bounds are wanted for. */
	private var _boundsCover:Rectangle = null;
	/** The next measuring of the bounds may stop once they cover `_boundsCover`. */
	private var _boundsCovering:Bool = false;
	private var children:Array<DisplayObject> = [];
	@:allow(gx.rendering.Painter)
	private var _cacheMode:CacheMode = CacheMode.NONE;
	private var _sourceCacheContext:gx.rendering.ITextureGenerationContext;
	private var _sourceCacheGeneration:Int = -1;
	@:allow(gx.rendering.Painter)
	private var _sourceCacheBounds:Rectangle = new Rectangle();
	@:allow(gx.rendering.Painter)
	private var _sourceCacheDirty:Bool = true;
	@:allow(gx.rendering.Painter)
	private var _sourceCacheTexture:RenderTexture = null;
	private var _interactiveChildren:Bool = true;

	/** Source-caching policy for the container subtree. */
	public var cacheMode(get, set):CacheMode;
	/**
	 * With `cacheMode` `SOURCE`: cache only the part of the content on the render target (the screen, or the texture
	 * being drawn into), plus a margin for filters reaching in, not all of it. For a container much larger than the
	 * screen, such as a long scrolling list, this keeps the cache texture about screen-sized. The cache is drawn again
	 * when its content changes, or when the container moves so that part of what's on the target is outside it; then it
	 * also takes in some slack, so moving on doesn't draw it again every frame.
	 */
	public var cacheClipsToTarget(default, set):Bool = false;

	private function set_cacheClipsToTarget(value:Bool):Bool
	{
		if (cacheClipsToTarget == value) return value;
		cacheClipsToTarget = value;
		markOwnSourceCacheDirty();
		return value;
	}
	/** Whether child targets are returned directly during hit testing. */
	public var interactiveChildren(get, set):Bool;
	/** Number of child display objects currently attached. */
	public var numChildren(get, never):Int;

	/** Creates an empty display-object container. */
	public function new()
	{
		super();
		_renderKind = DisplayObject.KIND_CONTAINER;
	}

	/** Disposes the container and optionally all child resources. */
	public override function dispose():Void
	{
		disposeSourceCache();
		removeChildren(0, -1, true);
		super.dispose();
	}

	/**
	 * Appends a child to the top of the child list.
	 *
	 * @param child Child to add.
	 * @return The added child.
	 */
	public function addChild(child:DisplayObject):DisplayObject
	{
		return addChildAt(child, children.length);
	}

	/**
	 * Inserts a child at a specific index.
	 *
	 * @param child Child to add.
	 * @param index Destination index. Values outside the valid range are clamped.
	 * @return The added child.
	 * @throws ArgumentError If the child is this container, or one that this container is in.
	 */
	public function addChildAt(child:DisplayObject, index:Int):DisplayObject
	{
		if (child == null) return null;

		var numChildren = children.length;
		if (index < 0) index = 0;
		if (index > numChildren) index = numChildren;

		if (child.parent == this)
		{
			setChildIndex(child, index);
			return child;
		}

		var ancestor:DisplayObject = this;
		while (ancestor != null)
		{
			if (ancestor == child) throw new gx.errors.ArgumentError("An object can't be added to itself or to something in it.");
			ancestor = ancestor.parent;
		}

		child.removeFromParent();
		children.insert(index, child);
		child.__setParent(this);
		__applyMovieClipSubtreeDelta(child.__getMovieClipSubtreeCount());
		refreshSourceCacheFlagsForChild(child);
		child.__setInMask(_inMask || child._maskOwner != null);

		var stageRef = resolveStageReference();
		updateStageReference(child, stageRef);

		markOwnSourceCacheDirty();
		invalidateRenderState();
		child.dispatch(Event.ADDED);
		if (stageRef != null) dispatchAddedToStage(child, stageRef);
		return child;
	}

	/**
	 * Removes a child by instance.
	 *
	 * @param child Child to remove.
	 * @param dispose If `true`, also disposes the child after removal.
	 * @return The removed child, or `null`.
	 */
	public function removeChild(child:DisplayObject, dispose:Bool = false):DisplayObject
	{
		if (child == null) return null;
		return removeChildAt(children.indexOf(child), dispose);
	}

	/**
	 * Removes a child by index.
	 *
	 * @param index Index of the child to remove.
	 * @param dispose If `true`, also disposes the child after removal.
	 * @return The removed child, or `null`.
	 */
	public function removeChildAt(index:Int, dispose:Bool = false):DisplayObject
	{
		if (index < 0 || index >= children.length) return null;

		var child = children[index];
		var stageRef = resolveStageReference();

		child.dispatch(Event.REMOVED);
		if (stageRef != null) dispatchRemovedFromStage(child);

		var currentIndex = children.indexOf(child);
		if (currentIndex < 0) return child; // a REMOVED listener already detached it; don't double-run bookkeeping

		children.splice(currentIndex, 1);
		__applyMovieClipSubtreeDelta(-child.__getMovieClipSubtreeCount());
		updateStageReference(child, null);
		child.__setParent(null);
		refreshDetachedSourceCacheFlags(child);
		child.__setInMask(child._maskOwner != null);
		markOwnSourceCacheDirty();
		invalidateRenderState();

		if (dispose) child.dispose();
		return child;
	}

	/**
	 * Removes a range of children.
	 *
	 * @param beginIndex First index to remove.
	 * @param endIndex Last index to remove. Negative values remove through the end.
	 * @param dispose If `true`, also disposes removed children.
	 */
	public function removeChildren(beginIndex:Int = 0, endIndex:Int = -1, dispose:Bool = false):Void
	{
		if (children.length == 0) return;

		if (beginIndex < 0) beginIndex = 0;
		if (endIndex < 0 || endIndex >= children.length) endIndex = children.length - 1;
		if (beginIndex > endIndex) return;

		// Snapshot the target children so re-entrant listeners that add/remove
		// siblings during REMOVED cannot desync the cached index range.
		var targets = children.slice(beginIndex, endIndex + 1);
		for (target in targets)
		{
			removeChild(target, dispose);
		}
	}

	/**
	 * Returns a child at an index.
	 *
	 * @param index Child index. Negative values count from the end.
	 * @return Matching child, or `null`.
	 */
	public function getChildAt(index:Int):DisplayObject
	{
		if (index < 0) index = children.length + index;
		return index >= 0 && index < children.length ? children[index] : null;
	}

	/**
	 * Returns the first child with a given name.
	 *
	 * @param name Child name to search for.
	 * @return Matching child, or `null`.
	 */
	public function getChildByName(name:String):DisplayObject
	{
		for (child in children)
		{
			if (child.name == name) return child;
		}

		return null;
	}

	/**
	 * Returns the index of a child.
	 *
	 * @param child Child to search for.
	 * @return Child index, or `-1`.
	 */
	public function getChildIndex(child:DisplayObject):Int
	{
		return children.indexOf(child);
	}

	/**
	 * Returns a snapshot of the current child list.
	 *
	 * @return Copy of the child array.
	 */
	public function getChildren():Array<DisplayObject>
	{
		return children.copy();
	}

	/**
	 * Moves a child to a new index.
	 *
	 * @param child Child to move.
	 * @param index Destination index. Values outside the valid range are clamped.
	 */
	public function setChildIndex(child:DisplayObject, index:Int):Void
	{
		var currentIndex = children.indexOf(child);
		if (currentIndex < 0) return;

		if (index < 0) index = 0;
		if (index >= children.length) index = children.length - 1;
		if (currentIndex == index) return;

		children.splice(currentIndex, 1);
		children.insert(index, child);
		markOwnSourceCacheDirty();
		invalidateAppearance();
	}

	/**
	 * Swaps the positions of two children.
	 *
	 * @param child1 First child.
	 * @param child2 Second child.
	 */
	public function swapChildren(child1:DisplayObject, child2:DisplayObject):Void
	{
		if (child1 == null || child2 == null || child1 == child2) return;
		swapChildrenAt(children.indexOf(child1), children.indexOf(child2));
	}

	/**
	 * Swaps the positions of two children by index.
	 *
	 * @param index1 First child index.
	 * @param index2 Second child index.
	 */
	public function swapChildrenAt(index1:Int, index2:Int):Void
	{
		if (index1 < 0 || index2 < 0 || index1 >= children.length || index2 >= children.length || index1 == index2) return;

		var child = children[index1];
		children[index1] = children[index2];
		children[index2] = child;
		markOwnSourceCacheDirty();
		invalidateAppearance();
	}

	/**
	 * Sorts the child list with a custom compare function. Children that compare equal keep their order.
	 *
	 * It is cheap where few children are out of place, so a list can be kept in order by sorting it every frame. Sorting a
	 * list that is in order already changes nothing, and draws nothing again.
	 *
	 * @param compareFunction Compare callback: below zero where the first child it is given goes before the second.
	 */
	public function sortChildren(compareFunction:DisplayObject->DisplayObject->Int):Void
	{
		if (compareFunction == null || children.length < 2) return;
		Profile.begin(ZONE_SORT);
		var sorted = sortMostlySorted(children, compareFunction);
		Profile.end(ZONE_SORT);
		if (!sorted) return;
		markOwnSourceCacheDirty();
		invalidateAppearance();
	}

	/**
	 * Sorts a list by moving each child that is out of place back to its place, for as long as that is little work.
	 *
	 * @return Whether any child moved.
	 */
	private static function sortMostlySorted(list:Array<DisplayObject>, compare:DisplayObject->DisplayObject->Int):Bool
	{
		var count = list.length, moved = false;
		var budget = count * SORT_STEPS_PER_CHILD;
		for (index in 1...count)
		{
			var child = list[index];
			if (compare(list[index - 1], child) <= 0) continue;

			// Its place is after the last of those before it that don't go after it: looked for in steps that double, and then
			// by halves
			moved = true;
			var above = index - 1, step = 1, below = index - 2;
			while (below >= 0 && compare(list[below], child) > 0)
			{
				above = below;
				step += step;
				below -= step;
			}
			if (below < -1) below = -1;
			while (above - below > 1)
			{
				var middle = (above + below) >> 1;
				if (compare(list[middle], child) > 0) above = middle;
				else below = middle;
			}

			budget -= index - above;
			if (budget < 0)
			{
				list.sort(compare);
				return true;
			}
			var at = index;
			while (at > above)
			{
				list[at] = list[at - 1];
				at--;
			}
			list[above] = child;
		}
		return moved;
	}

	/**
	 * Checks whether a child is contained anywhere in this subtree.
	 *
	 * @param child Candidate child.
	 * @return `true` when the child belongs to this subtree.
	 */
	public function contains(child:DisplayObject):Bool
	{
		while (child != null)
		{
			if (child == this) return true;
			child = child.parent;
		}

		return false;
	}

	@:dox(hide)
	@:allow(gx.rendering.Painter)
	private inline function __getChildrenUnsafe():Array<DisplayObject>
	{
		return children;
	}

	@:allow(gx.rendering.Painter)
	private inline function __canUseDirectChildTraversal(ignoreCurrentFilter:Bool):Bool
	{
		return _cacheMode == CacheMode.NONE
			&& _flattenTexture == null
			&& _clipRect == null
			&& _mask == null
			&& (ignoreCurrentFilter || (_filter == null && _backdropFilter == null));
	}

	@:allow(gx.runtime.GraphaxeRuntime)
	private override function __advanceMovieClips(deltaSeconds:Float):Int
	{
		if (_movieClipSubtreeCount == 0) return 0;
		var count = 0;
		var snapshot = children.copy();
		for (child in snapshot)
		{
			if (child != null && child.parent == this)
			{
				count += child.__advanceMovieClips(deltaSeconds);
			}
		}

		return count;
	}

	/**
	 * Performs a stage-space hit test against the container and its children.
	 *
	 * @param stageX Stage x-coordinate.
	 * @param stageY Stage y-coordinate.
	 * @return The topmost hit child or the container itself when `interactiveChildren` is `false`.
	 */
	public override function hitTest(stageX:Float, stageY:Float):DisplayObject
	{
		if (!visible || !interactive) return null;
		var local = globalToLocal(stageX, stageY);
		return __hitTestLocal(local.x, local.y);
	}

	@:dox(hide)
	@:noCompletion
	public override function __hitTestLocal(localX:Float, localY:Float):DisplayObject
	{
		if (!__passesHitTestMaskAndClip(localX, localY)) return null;

		var i = children.length - 1;
		while (i >= 0)
		{
			var child = children[i];
			// A mask isn't seen itself
			if (!child.visible || !child.interactive || child.__isAssignedMask())
			{
				i--;
				continue;
			}

			var matrix = child.transformationMatrix;
			var determinant = matrix.a * matrix.d - matrix.b * matrix.c;
			// Scaled to nothing, it is nowhere
			if (determinant == 0.0)
			{
				i--;
				continue;
			}

			var inverseDeterminant = 1.0 / determinant;
			var dx = localX - matrix.tx;
			var dy = localY - matrix.ty;
			var childLocalX = (matrix.d * dx - matrix.c * dy) * inverseDeterminant;
			var childLocalY = (-matrix.b * dx + matrix.a * dy) * inverseDeterminant;

			var target = child.__hitTestLocal(childLocalX, childLocalY);
			if (target != null) return _interactiveChildren ? target : this;
			i--;
		}

		return null;
	}

	@:dox(hide)
	@:noCompletion
	public override function __hitTestMaskLocal(localX:Float, localY:Float):DisplayObject
	{
		if (!visible) return null;
		if (clipRect != null && !clipRect.contains(localX, localY)) return null;
		if (_mask != null && !__maskCoversLocal(localX, localY)) return null;

		var i = children.length - 1;
		while (i >= 0)
		{
			var child = children[i];
			if (!child.visible || child.__isAssignedMask())
			{
				i--;
				continue;
			}

			var matrix = child.transformationMatrix;
			var determinant = matrix.a * matrix.d - matrix.b * matrix.c;
			// Scaled to nothing, it is nowhere
			if (determinant == 0.0)
			{
				i--;
				continue;
			}

			var inverseDeterminant = 1.0 / determinant;
			var dx = localX - matrix.tx;
			var dy = localY - matrix.ty;
			var childLocalX = (matrix.d * dx - matrix.c * dy) * inverseDeterminant;
			var childLocalY = (-matrix.b * dx + matrix.a * dy) * inverseDeterminant;

			var target = child.__hitTestMaskLocal(childLocalX, childLocalY);
			if (target != null) return target;
			i--;
		}

		return null;
	}

	/**
	 * Broadcasts a non-bubbling event to all descendants with a matching listener.
	 *
	 * @param type Event type name.
	 * @param data Optional event payload.
	 * @throws StateError If used with a bubbling event instance.
	 */
	public function broadcast(type:String, data:Dynamic = null):Void
	{
		broadcastEvent(new Event(type, false, data));
	}

	/**
	 * Broadcasts a non-bubbling event instance to all descendants with a matching listener. Each is given this event, with
	 * itself as the `target`, and one that stops it stops it for its own listeners only. If any of them prevents its
	 * default action, it is prevented afterwards.
	 *
	 * @param event Event to broadcast.
	 * @throws StateError If the event bubbles.
	 */
	public function broadcastEvent(event:Event):Void
	{
		if (event == null) return;
		if (event.bubbles) throw new StateError("Broadcast of bubbling events is prohibited.");

		var listeners:Array<DisplayObject> = [];
		collectEventTargets(this, event.type, listeners);

		// It may be one a listener was given and hands on, whose dispatch goes on after this
		var target = event.target, currentTarget = event.currentTarget, prevented = event.defaultPrevented;
		for (listener in listeners)
		{
			event.reuse();
			listener.dispatchEvent(event);
			if (event.defaultPrevented) prevented = true;
		}
		event.reuse();
		event.setTarget(target);
		event.setCurrentTarget(currentTarget);
		if (prevented) event.preventDefault();
	}

	/**
	 * Convenience helper that broadcasts a non-bubbling event by name.
	 *
	 * @param type Event type name.
	 * @param data Optional event payload.
	 */
	public function broadcastEventWith(type:String, data:Dynamic = null):Void
	{
		broadcastEvent(new Event(type, false, data));
	}

	public override function getLocalBoundsWidth():Float
	{
		return measureBounds().width;
	}

	public override function getLocalBoundsHeight():Float
	{
		return measureBounds().height;
	}

	public override function getLocalBounds(?out:Rectangle):Rectangle
	{
		if (out == null) out = new Rectangle();
		return out.copyFrom(measureBounds());
	}

	private function get_numChildren():Int
	{
		return children.length;
	}

	private function get_cacheMode():CacheMode
	{
		return _cacheMode;
	}

	private function set_cacheMode(value:CacheMode):CacheMode
	{
		if (value == null) value = CacheMode.NONE;
		if (!CacheMode.isValid(value))
		{
			throw new gx.errors.ArgumentError("Invalid cache mode: " + value);
		}

		if (_cacheMode == value) return value;
		_cacheMode = value;
		refreshSourceCacheFlagsForChildren();
		markOwnSourceCacheDirty();
		if (value == CacheMode.NONE)
		{
			disposeSourceCache();
		}
		invalidateRenderState();
		return value;
	}

	private function get_interactiveChildren():Bool
	{
		return _interactiveChildren;
	}

	private function set_interactiveChildren(value:Bool):Bool
	{
		_interactiveChildren = value;
		return value;
	}

	/** Marks the source cache dirty so it will be rebuilt on the next render. */
	public function invalidateCache():Void
	{
		markOwnSourceCacheDirty();
		invalidateRenderState();
	}

	private function resolveStageReference():Stage
	{
		var currentStage = stage;
		if (currentStage != null) return currentStage;
		return Std.downcast(this, Stage);
	}

	private function updateStageReference(child:DisplayObject, value:Stage):Void
	{
		child.__setStage(value);

		var container:DisplayObjectContainer = Std.downcast(child, DisplayObjectContainer);
		if (container == null) return;

		for (grandChild in container.children)
		{
			container.updateStageReference(grandChild, value);
		}
	}

	private static function dispatchAddedToStage(child:DisplayObject, stage:Stage):Void
	{
		// Listed first: the listeners add children, which are told as they are added, and move or remove others
		var reached:Array<DisplayObject> = [];
		collectSubtree(child, reached);
		for (object in reached)
		{
			if (object._toldOfStage || object.stage != stage) continue;
			object._toldOfStage = true;
			object.dispatch(Event.ADDED_TO_STAGE);
		}
	}

	private static function collectSubtree(object:DisplayObject, out:Array<DisplayObject>):Void
	{
		out.push(object);
		var container:DisplayObjectContainer = Std.downcast(object, DisplayObjectContainer);
		if (container == null) return;
		for (child in container.children) collectSubtree(child, out);
	}

	private function dispatchRemovedFromStage(child:DisplayObject):Void
	{
		child.dispatch(Event.REMOVED_FROM_STAGE);

		var container:DisplayObjectContainer = Std.downcast(child, DisplayObjectContainer);
		if (container == null) return;

		for (grandChild in container.children)
		{
			dispatchRemovedFromStage(grandChild);
		}
	}

	@:allow(gx.display.DisplayObject)
	@:allow(gx.display.DisplayObjectContainer)
	private function __invalidateSubtreeCache():Void
	{
		if (__supportsSourceCache())
		{
			markOwnSourceCacheDirty();
		}
		if (_hasSourceCacheAncestor && parent != null)
		{
			parent.__invalidateSubtreeCache();
		}
	}

	@:allow(gx.rendering.Painter)
	private function __supportsSourceCache():Bool
	{
		return _cacheMode == CacheMode.SOURCE && !Std.isOfType(this, Stage) && _renderKind == DisplayObject.KIND_CONTAINER;
	}

	@:allow(gx.rendering.Painter)
	private function __isSourceCacheDirty():Bool
	{
		return _sourceCacheDirty;
	}

	@:allow(gx.rendering.Painter)
	private function __clearSourceCache():Void
	{
		disposeSourceCache();
		markOwnSourceCacheDirty();
	}

	@:allow(gx.rendering.Painter)
	private function __markSourceCacheClean(bounds:Rectangle):Void
	{
		_sourceCacheContext = runtime != null ? runtime.getTextureGenerationContext() : null;
		_sourceCacheGeneration = _sourceCacheContext != null ? _sourceCacheContext.getTextureGeneration() : -1;
		if (bounds != null)
		{
			_sourceCacheBounds.copyFrom(bounds);
		}
		_sourceCacheDirty = false;
	}

	@:allow(gx.rendering.Painter)
	private function __matchesSourceCacheBounds(bounds:Rectangle, runtimeScale:Float):Bool
	{
		if (_sourceCacheTexture == null || bounds == null) return false;
		var context = runtime != null ? runtime.getTextureGenerationContext() : null;
		if (context != _sourceCacheContext || (context != null && context.getTextureGeneration() != _sourceCacheGeneration)) return false;
		if (_sourceCacheTexture.runtime != runtime) return false;
		if (_sourceCacheTexture.scale != runtimeScale) return false;
		return _sourceCacheBounds.x == bounds.x
			&& _sourceCacheBounds.y == bounds.y
			&& _sourceCacheBounds.width == bounds.width
			&& _sourceCacheBounds.height == bounds.height;
	}

	@:allow(gx.rendering.Painter)
	private function __isSourceCacheCompatible():Bool
	{
		for (child in children)
		{
			if (!isSourceCacheCompatibleChild(child)) return false;
		}

		return true;
	}

	private function isSourceCacheCompatibleChild(child:DisplayObject):Bool
	{
		if (child == null) return true;
		if (child.blendMode != BlendMode.NORMAL) return false;
		if (child._renderKind == DisplayObject.KIND_PROJECTED_SPRITE) return false;

		var container:DisplayObjectContainer = Std.downcast(child, DisplayObjectContainer);
		if (container == null) return true;

		for (grandChild in container.children)
		{
			if (!container.isSourceCacheCompatibleChild(grandChild)) return false;
		}

		return true;
	}

	private inline function markOwnSourceCacheDirty():Void
	{
		_sourceCacheDirty = true;
	}

	private inline function hasSourceCacheInChain():Bool
	{
		return _hasSourceCacheAncestor || __supportsSourceCache();
	}

	private function refreshSourceCacheFlagsForChildren():Void
	{
		var hasCachedAncestor = hasSourceCacheInChain();
		for (child in children)
		{
			refreshSourceCacheFlagsRecursive(child, hasCachedAncestor);
		}
	}

	private inline function refreshSourceCacheFlagsForChild(child:DisplayObject):Void
	{
		refreshSourceCacheFlagsRecursive(child, hasSourceCacheInChain());
	}

	private function refreshDetachedSourceCacheFlags(child:DisplayObject):Void
	{
		refreshSourceCacheFlagsRecursive(child, false);
	}

	@:allow(gx.display.DisplayObject)
	private override function __setInMask(value:Bool):Void
	{
		if (_inMask == value) return;
		_inMask = value;
		for (child in children) child.__setInMask(value || child._maskOwner != null);
	}

	private function refreshSourceCacheFlagsRecursive(child:DisplayObject, hasCachedAncestor:Bool):Void
	{
		if (child == null) return;

		child.__setHasSourceCacheAncestor(hasCachedAncestor);

		var container:DisplayObjectContainer = Std.downcast(child, DisplayObjectContainer);
		if (container == null) return;

		var childCachedAncestor = hasCachedAncestor || container.__supportsSourceCache();
		for (grandChild in container.children)
		{
			container.refreshSourceCacheFlagsRecursive(grandChild, childCachedAncestor);
		}
	}

	private function disposeSourceCache():Void
	{
		_sourceCacheContext = null;
		_sourceCacheGeneration = -1;
		if (_sourceCacheTexture != null)
		{
			_sourceCacheTexture.dispose();
			_sourceCacheTexture = null;
		}

		_sourceCacheBounds.setTo(0.0, 0.0, 0.0, 0.0);
	}

	/**
	 * The container's local bounds for a caller that only wants the part of them in `cover` (in local space): the same as
	 * {@link getLocalBounds}, or, once the children measured cover all of `cover`, the bounds of those alone. Either way
	 * they overlap `cover` in the same rectangle, without measuring a whole world to learn that it fills the screen.
	 */
	@:allow(gx.rendering.Painter)
	private function __getLocalBoundsCovering(cover:Rectangle, out:Rectangle):Rectangle
	{
		var stops = coverStops;
		__coverBounds(cover);
		getLocalBounds(out);
		_boundsCovering = false;
		// A container whose own getLocalBounds does more with what it measured can leave a gap where one in it stopped
		if (coverStops != stops && !nearlyContains(out, cover)) getLocalBounds(out);
		return out;
	}

	private static inline function nearlyContains(outer:Rectangle, inner:Rectangle):Bool
	{
		return outer.x <= inner.x + COVER_ROUNDING && outer.y <= inner.y + COVER_ROUNDING
			&& outer.right >= inner.right - COVER_ROUNDING && outer.bottom >= inner.bottom - COVER_ROUNDING;
	}

	private function __coverBounds(rect:Rectangle):Void
	{
		if (_boundsCover == null) _boundsCover = new Rectangle();
		_boundsCover.copyFrom(rect);
		_boundsCovering = true;
	}

	private function measureChildCovering(child:DisplayObject, cover:Rectangle, out:Rectangle):Void
	{
		var container:DisplayObjectContainer = Std.downcast(child, DisplayObjectContainer);
		if (container != null)
		{
			var matrix = coverMatrix.copyFrom(child.transformationMatrix);
			if (matrix.a * matrix.d - matrix.b * matrix.c != 0.0)
			{
				container.__coverBounds(matrix.invert().transformBounds(cover, out));
			}
		}

		child.getBounds(this, out);
		if (container != null) container._boundsCovering = false;
	}

	override private function __measureExtent():Int
	{
		// Anything turned in 3D
		if (_renderKind != DisplayObject.KIND_CONTAINER) return DisplayObject.EXTENT_ANYWHERE;
		if (children.length > EXTENT_MANY_CHILDREN && __extentSettling()) return DisplayObject.EXTENT_UNKNOWN;

		var left = Math.POSITIVE_INFINITY, top = Math.POSITIVE_INFINITY, right = Math.NEGATIVE_INFINITY, bottom = Math.NEGATIVE_INFINITY;
		for (child in children)
		{
			if (!child._visible) continue;
			if (!child.__knowExtent()) return DisplayObject.EXTENT_UNKNOWN;
			if (child._extentState == DisplayObject.EXTENT_ANYWHERE) return DisplayObject.EXTENT_ANYWHERE;
			if (child._extentState == DisplayObject.EXTENT_NOWHERE) continue;
			if (child._extentLeft < left) left = child._extentLeft;
			if (child._extentTop < top) top = child._extentTop;
			if (child._extentRight > right) right = child._extentRight;
			if (child._extentBottom > bottom) bottom = child._extentBottom;
		}
		if (right < left) return DisplayObject.EXTENT_NOWHERE;
		_extentLeft = left;
		_extentTop = top;
		_extentRight = right;
		_extentBottom = bottom;
		return DisplayObject.EXTENT_KNOWN;
	}

	private function measureBounds():Rectangle
	{
		// Taken up at once, so that nothing else that measures the container stops short
		var cover = _boundsCovering ? _boundsCover : null;
		_boundsCovering = false;

		var result = boundsRect;
		if (children.length == 0)
		{
			return result.setTo(0.0, 0.0, 0.0, 0.0);
		}

		var first = true;
		var minX = 0.0;
		var minY = 0.0;
		var maxX = 0.0;
		var maxY = 0.0;

		for (child in children)
		{
			var covered = false;
			if (cover != null)
			{
				var stops = coverStops;
				measureChildCovering(child, cover, result);
				covered = coverStops != stops && nearlyContains(result, cover);
			}
			else child.getBounds(this, result);

			if (first)
			{
				minX = result.x;
				minY = result.y;
				maxX = result.right;
				maxY = result.bottom;
				first = false;
			}
			else
			{
				if (result.x < minX) minX = result.x;
				if (result.y < minY) minY = result.y;
				if (result.right > maxX) maxX = result.right;
				if (result.bottom > maxY) maxY = result.bottom;
			}

			if (covered)
			{
				// All of it, to the last bit
				if (cover.x < minX) minX = cover.x;
				if (cover.y < minY) minY = cover.y;
				if (cover.right > maxX) maxX = cover.right;
				if (cover.bottom > maxY) maxY = cover.bottom;
				break;
			}
			if (cover != null && minX <= cover.x && minY <= cover.y && maxX >= cover.right && maxY >= cover.bottom)
			{
				coverStops++;
				break;
			}
		}

		return result.setTo(minX, minY, maxX - minX, maxY - minY);
	}

	private function collectEventTargets(object:DisplayObject, eventType:String, out:Array<DisplayObject>):Void
	{
		if (object == null) return;
		if (object.hasEventListener(eventType)) out.push(object);

		var container:DisplayObjectContainer = Std.downcast(object, DisplayObjectContainer);
		if (container == null) return;

		for (child in container.children)
		{
			collectEventTargets(child, eventType, out);
		}
	}
}
