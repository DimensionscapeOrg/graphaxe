package gx.display._internal;

import gx.display.CacheMode;
import gx.display.DisplayObject;
import gx.display.DisplayObjectContainer;
import gx.display.Stage;
import gx.display.TileMapLayer;

/**
 * What a tile map, or one view of it, has in sight of the pages its tiles stream from. Each keeps its own account, as one
 * may show what the other doesn't, on another stage or at another time.
 *
 * It lets go of a page once its stage was drawn without it. A frame that is shown again, or one that is skipped as nothing
 * changed, draws nothing and so tells nothing. Neither does one in which the map comes from what was kept of it.
 */
@:access(gx.display.DisplayObject)
@:access(gx.display.Stage)
class TileMapSight
{
	/** Another number each time the stage was drawn since. */
	public var look(default, null):Int = 1;

	private var viewer:DisplayObject;
	private var stage:Stage;
	private var drawings:Int = 0;
	private var drawn:Bool = false;

	public function new(viewer:DisplayObject)
	{
		this.viewer = viewer;
	}

	/** The viewer is being drawn, with the pages that are asked for next. */
	public inline function draws():Void
	{
		drawn = true;
	}

	/** Lets go of the pages that the last frame didn't show. Called as each frame begins. */
	public function settle(layers:Array<TileMapLayer>):Void
	{
		var now = viewer.stage;
		if (now == null || stage == now && now.__drawings == drawings) return;
		stage = now;
		drawings = now.__drawings;
		if (!drawn && isKeptDrawn()) return;
		for (layer in layers) if (layer != null) layer.__letGoOfUnseen(this);
		look++;
		drawn = false;
	}

	/** Lets go of all its pages: the viewer is gone. */
	public function close(layers:Array<TileMapLayer>):Void
	{
		look++;
		drawn = false;
		stage = null;
		for (layer in layers) if (layer != null) layer.__letGoOfUnseen(this);
	}

	/** Whether what is seen of the viewer was drawn before, into the texture of something that holds it. */
	private function isKeptDrawn():Bool
	{
		var object = viewer, kept = false, masks = false;
		while (object != null)
		{
			if (object._maskOwner != null && !masks)
			{
				// A mask is seen where what it masks is. Two can mask each other, so only once
				masks = true;
				object = object._maskOwner;
				var holder = Std.downcast(object, DisplayObjectContainer);
				if (holder != null && holder.cacheMode == CacheMode.SOURCE) kept = true;
			}
			if (!object.visible || object.alpha <= 0.0) return false;
			if (object._hasSourceCacheAncestor || object._flattenTexture != null) kept = true;
			object = object.parent;
		}
		return kept;
	}
}
