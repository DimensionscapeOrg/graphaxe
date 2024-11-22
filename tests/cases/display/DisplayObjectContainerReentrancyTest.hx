package cases.display;

import gx.display.Sprite;
import gx.events.Event;
import utest.Assert;
import utest.Test;

/**
 * Regression coverage for the re-entrancy hardening in
 * `gx.display.DisplayObjectContainer`.
 *
 * Before the fix, `removeChildAt` dispatched `REMOVED` (and
 * `REMOVED_FROM_STAGE`) BEFORE splicing the child out, then spliced using the
 * stale captured index. A `REMOVED` listener that removed an EARLIER sibling
 * shifted the array under the in-flight removal, so the original target was
 * spliced at an out-of-bounds index and left attached. `removeChildren` had
 * the same class of hazard via a cached, decremented index range.
 */
class DisplayObjectContainerReentrancyTest extends Test
{
	// A REMOVED handler that detaches an earlier sibling must not leave the
	// child being removed attached. (Old code: target stayed a child.)
	public function testRemoveChildAtSurvivesReentrantEarlierSiblingRemoval():Void
	{
		var parent = new Sprite();
		var a = new Sprite();
		var b = new Sprite();
		var c = new Sprite();
		parent.addChild(a);
		parent.addChild(b);
		parent.addChild(c);

		c.addEventListener(Event.REMOVED, function(_:Event):Void
		{
			// Remove an earlier sibling while C itself is mid-removal.
			if (a.parent == parent) parent.removeChild(a);
		});

		parent.removeChild(c);

		Assert.equals(1, parent.numChildren);
		Assert.isTrue(parent.getChildAt(0) == b);
		Assert.isNull(c.parent); // C must be fully detached, not just dispatched-on
		Assert.isNull(a.parent); // A detached by the re-entrant listener
	}

	// The re-entrant listener fires exactly once and the subtree stays consistent.
	public function testReentrantRemovalDispatchesRemovedOncePerChild():Void
	{
		var parent = new Sprite();
		var a = new Sprite();
		var c = new Sprite();
		parent.addChild(a);
		parent.addChild(c);

		var aRemoved = 0;
		var cRemoved = 0;
		a.addEventListener(Event.REMOVED, function(_:Event):Void aRemoved++);
		c.addEventListener(Event.REMOVED, function(_:Event):Void
		{
			cRemoved++;
			if (a.parent == parent) parent.removeChild(a);
		});

		parent.removeChild(c);

		Assert.equals(1, cRemoved);
		Assert.equals(1, aRemoved);
		Assert.equals(0, parent.numChildren);
	}

	// removeChildren over a range must remove every targeted child exactly once
	// even when a listener detaches another in-range sibling mid-sweep.
	public function testRemoveChildrenSurvivesReentrantSiblingRemoval():Void
	{
		var parent = new Sprite();
		var a = new Sprite();
		var b = new Sprite();
		var c = new Sprite();
		var d = new Sprite();
		parent.addChild(a);
		parent.addChild(b);
		parent.addChild(c);
		parent.addChild(d);

		b.addEventListener(Event.REMOVED, function(_:Event):Void
		{
			// Detach a later, still-in-range sibling during the sweep.
			if (d.parent == parent) parent.removeChild(d);
		});

		parent.removeChildren(0, 3);

		Assert.equals(0, parent.numChildren);
		Assert.isNull(a.parent);
		Assert.isNull(b.parent);
		Assert.isNull(c.parent);
		Assert.isNull(d.parent);
	}
}
