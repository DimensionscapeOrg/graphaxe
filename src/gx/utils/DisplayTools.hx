package gx.utils;

import gx.display.BlendMode;
import gx.display.DisplayObject;
import gx.display.DisplayObjectContainer;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.utils.CursorStyle;

/**
 * Convenience helpers for applying common scene-tree operations to display objects.
 */
class DisplayTools
{
	/**
	 * Applies the same blend mode to a display object and optionally its descendants.
	 *
	 * @param display The root display object to update.
	 * @param mode The blend mode to assign.
	 * @param includeRoot Set to `false` to leave the root untouched and only update descendants.
	 * @return The same display object for chaining.
	 */
	public static function blendTree<T:DisplayObject>(display:T, mode:BlendMode, includeRoot:Bool = true):T
	{
		applyToTree(display, includeRoot, function(node)
		{
			node.blendMode = mode;
		});
		return display;
	}

	/**
	 * Applies the same alpha multiplier to a display object and optionally its descendants.
	 *
	 * @param display The root display object to update.
	 * @param alpha The alpha multiplier to assign.
	 * @param includeRoot Set to `false` to leave the root untouched and only update descendants.
	 * @return The same display object for chaining.
	 */
	public static function alphaTree<T:DisplayObject>(display:T, alpha:Float, includeRoot:Bool = true):T
	{
		applyToTree(display, includeRoot, function(node)
		{
			node.alpha = alpha;
		});
		return display;
	}

	/**
	 * Sets the `interactive` flag on a display object and optionally its descendants.
	 *
	 * @param display The root display object to update.
	 * @param interactive The interaction state to assign.
	 * @param includeRoot Set to `false` to leave the root untouched and only update descendants.
	 * @return The same display object for chaining.
	 */
	public static function interactiveTree<T:DisplayObject>(display:T, interactive:Bool, includeRoot:Bool = true):T
	{
		applyToTree(display, includeRoot, function(node)
		{
			node.interactive = interactive;
		});
		return display;
	}

	/**
	 * Sets the `visible` flag on a display object and optionally its descendants.
	 *
	 * @param display The root display object to update.
	 * @param visible The visibility state to assign.
	 * @param includeRoot Set to `false` to leave the root untouched and only update descendants.
	 * @return The same display object for chaining.
	 */
	public static function visibleTree<T:DisplayObject>(display:T, visible:Bool, includeRoot:Bool = true):T
	{
		applyToTree(display, includeRoot, function(node)
		{
			node.visible = visible;
		});
		return display;
	}

	/**
	 * Assigns the same cursor style to a display object and optionally its descendants.
	 *
	 * @param display The root display object to update.
	 * @param cursor The cursor style to assign.
	 * @param includeRoot Set to `false` to leave the root untouched and only update descendants.
	 * @return The same display object for chaining.
	 */
	public static function cursorTree<T:DisplayObject>(display:T, cursor:CursorStyle, includeRoot:Bool = true):T
	{
		applyToTree(display, includeRoot, function(node)
		{
			node.cursor = cursor;
		});
		return display;
	}

	/**
	 * Moves a child to the highest index in its parent.
	 *
	 * @param display The display object to move.
	 * @return The same display object for chaining.
	 */
	public static function bringToFront<T:DisplayObject>(display:T):T
	{
		if (display == null || display.parent == null) return display;
		display.parent.setChildIndex(display, display.parent.numChildren - 1);
		return display;
	}

	/**
	 * Moves a child to the lowest index in its parent.
	 *
	 * @param display The display object to move.
	 * @return The same display object for chaining.
	 */
	public static function sendToBack<T:DisplayObject>(display:T):T
	{
		if (display == null || display.parent == null) return display;
		display.parent.setChildIndex(display, 0);
		return display;
	}

	/**
	 * Aligns a display object's pivot to its visual center.
	 *
	 * @param display The display object to update.
	 * @return The same display object for chaining.
	 */
	public static function pivotCenter<T:DisplayObject>(display:T):T
	{
		if (display == null) return display;
		display.alignPivot(Align.CENTER, Align.CENTER);
		return display;
	}

	/**
	 * Repositions a display object inside a target rectangle or display object using alignment rules.
	 *
	 * @param display The display object to move.
	 * @param target The target rectangle or display object to align within.
	 * @param horizontalAlign Horizontal alignment inside the target.
	 * @param verticalAlign Vertical alignment inside the target.
	 * @return The same display object for chaining.
	 */
	public static function centerIn<T:DisplayObject>(display:T, target:Dynamic, horizontalAlign:Align = Align.CENTER, verticalAlign:Align = Align.CENTER):T
	{
		if (display == null) return display;

		var targetRect = resolveTargetRect(display, target);
		if (targetRect == null) return display;

		var currentBounds = getBoundsInParentSpace(display);
		var desiredX = resolveAlignedCoordinate(targetRect.x, targetRect.width, currentBounds.width, horizontalAlign);
		var desiredY = resolveAlignedCoordinate(targetRect.y, targetRect.height, currentBounds.height, verticalAlign);
		display.x += desiredX - currentBounds.x;
		display.y += desiredY - currentBounds.y;
		return display;
	}

	/**
	 * Repositions a display object so its bounds center sits at the given point.
	 *
	 * @param display The display object to move.
	 * @param x The parent-space x coordinate for the visual center.
	 * @param y The parent-space y coordinate for the visual center.
	 * @return The same display object for chaining.
	 */
	public static function centerAt<T:DisplayObject>(display:T, x:Float, y:Float):T
	{
		if (display == null) return display;

		var currentBounds = getBoundsInParentSpace(display);
		display.x += x - (currentBounds.x + currentBounds.width * 0.5);
		display.y += y - (currentBounds.y + currentBounds.height * 0.5);
		return display;
	}

	/**
	 * Sets the display object's position directly.
	 *
	 * @param display The display object to move.
	 * @param x The new x position.
	 * @param y The new y position.
	 * @return The same display object for chaining.
	 */
	public static function moveTo<T:DisplayObject>(display:T, x:Float, y:Float):T
	{
		if (display == null) return display;
		display.x = x;
		display.y = y;
		return display;
	}

	/**
	 * Offsets the display object's position by a delta.
	 *
	 * @param display The display object to move.
	 * @param dx The x delta to add.
	 * @param dy The y delta to add.
	 * @return The same display object for chaining.
	 */
	public static function offsetBy<T:DisplayObject>(display:T, dx:Float, dy:Float):T
	{
		if (display == null) return display;
		display.x += dx;
		display.y += dy;
		return display;
	}

	/**
	 * Moves a display object to a new parent, optionally preserving its world transform.
	 *
	 * @param display The display object to reparent.
	 * @param newParent The destination container.
	 * @param keepWorldTransform Set to `true` to preserve the current world-space transform.
	 * @param index Optional insertion index in the new parent. Uses append when negative.
	 * @return The same display object for chaining.
	 */
	public static function reparentTo<T:DisplayObject>(display:T, newParent:DisplayObjectContainer, keepWorldTransform:Bool = true, index:Int = -1):T
	{
		if (display == null || newParent == null) return display;

		var displayObject:DisplayObject = display;
		var displayContainer:DisplayObjectContainer = Std.downcast(displayObject, DisplayObjectContainer);
		if (displayContainer != null && displayContainer.contains(newParent)) return display;

		if (display.parent == newParent)
		{
			if (index >= 0) newParent.setChildIndex(display, index);
			return display;
		}

		if (!keepWorldTransform)
		{
			addToParent(display, newParent, index);
			return display;
		}

		var localMatrix = display.getTransformationMatrix(null, new Matrix());
		var parentMatrix = newParent.getTransformationMatrix(null, new Matrix()).invert();
		Matrix.multiply(parentMatrix, localMatrix, localMatrix);

		var pivotX = display.pivotX;
		var pivotY = display.pivotY;
		addToParent(display, newParent, index);
		applyMatrixPreservingPivot(display, localMatrix, pivotX, pivotY);
		return display;
	}

	/**
	 * Removes a display object from its parent and disposes it.
	 *
	 * @param display The display object to remove and dispose.
	 * @return The same display object for chaining.
	 */
	public static function removeAndDispose<T:DisplayObject>(display:T):T
	{
		if (display == null) return display;
		display.removeFromParent(true);
		return display;
	}

	private static function addToParent(display:DisplayObject, parent:DisplayObjectContainer, index:Int):Void
	{
		if (index >= 0) parent.addChildAt(display, index);
		else parent.addChild(display);
	}

	private static function applyMatrixPreservingPivot(display:DisplayObject, matrix:Matrix, pivotX:Float, pivotY:Float):Void
	{
		display.transformationMatrix = matrix;
		if (pivotX == 0.0 && pivotY == 0.0) return;

		var a = matrix.a;
		var b = matrix.b;
		var c = matrix.c;
		var tx = matrix.tx;
		var ty = matrix.ty;

		display.pivotX = pivotX;
		display.pivotY = pivotY;
		display.x = tx + a * pivotX + c * pivotY;
		display.y = ty + b * pivotX + matrix.d * pivotY;
	}

	private static function applyToTree(display:DisplayObject, includeRoot:Bool, operation:DisplayObject->Void):Void
	{
		if (display == null || operation == null) return;
		if (includeRoot) operation(display);

		var container:DisplayObjectContainer = Std.downcast(display, DisplayObjectContainer);
		if (container == null) return;

		var childIndex = 0;
		while (childIndex < container.numChildren)
		{
			var child = container.getChildAt(childIndex);
			if (child != null)
			{
				operation(child);
				applyToTree(child, false, operation);
			}
			childIndex++;
		}
	}

	private static function getBoundsInParentSpace(display:DisplayObject):Rectangle
	{
		var targetSpace = display.parent != null ? cast(display.parent, DisplayObject) : null;
		return display.getBounds(targetSpace, new Rectangle());
	}

	private static function resolveTargetRect(display:DisplayObject, target:Dynamic):Rectangle
	{
		if (target == null) return null;

		var rect:Rectangle = Std.downcast(target, Rectangle);
		if (rect != null) return rect.clone();

		var targetDisplay:DisplayObject = Std.downcast(target, DisplayObject);
		if (targetDisplay == null) return null;

		var targetSpace = display.parent != null ? cast(display.parent, DisplayObject) : null;
		return targetDisplay.getBounds(targetSpace, new Rectangle());
	}

	private static function resolveAlignedCoordinate(start:Float, available:Float, itemSize:Float, align:Align):Float
	{
		return switch (align)
		{
			case Align.RIGHT, Align.BOTTOM: start + available - itemSize;
			case Align.CENTER: start + (available - itemSize) * 0.5;
			default: start;
		}
	}
}
