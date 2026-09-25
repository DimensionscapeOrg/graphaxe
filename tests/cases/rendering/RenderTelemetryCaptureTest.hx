package cases.rendering;

#if telemetry
import gx.display.Sprite;
import gx.rendering.RenderTelemetryCapture;
#end
import utest.Assert;
import utest.Test;

class RenderTelemetryCaptureTest extends Test
{
	#if telemetry
	function testTraversalMatchesFullAncestry():Void
	{
		var root = new Sprite();
		root.name = "root";
		var parent = new Sprite();
		var child = new Sprite();
		root.addChild(parent);
		parent.addChild(child);
		var capture = new RenderTelemetryCapture();
		capture.pushObject(child, 2);
		var full = capture.snapshotCurrentSource();
		capture.reset();
		capture.pushObject(root, 0);
		capture.pushObject(parent, 1);
		capture.pushObject(child, 2);
		Assert.same(full.toDynamic(), capture.snapshotCurrentSource().toDynamic());
		Assert.same(["root", "Sprite#0", "Sprite#0"], full.path);
		capture.popObject();
		Assert.same(["root", "Sprite#0"], capture.snapshotCurrentSource().path);
		capture.popObject();
		capture.popObject();
		capture.popObject();
		Assert.equals("unknown", capture.snapshotCurrentSource().key);
	}

	function testDetachedAndUnrelatedSourcesUseActualParents():Void
	{
		var root = new Sprite();
		root.name = "root";
		var other = new Sprite();
		other.name = "other";
		var child = new Sprite();
		other.addChild(child);
		var capture = new RenderTelemetryCapture();
		capture.pushObject(root, 0);
		capture.pushObject(child, 8);
		var source = capture.snapshotCurrentSource();
		Assert.same(["other", "Sprite#0"], source.path);
		Assert.equals(8, source.depth);
		capture.popObject();
		capture.pushObject(null, 1);
		Assert.equals("unknown", capture.snapshotCurrentSource().key);
		capture.reset();
		capture.pushObject(child, 0);
		Assert.same(source.path, capture.snapshotCurrentSource().path);
	}

	function testRenameReorderAndReparentAreReflectedNextTraversal():Void
	{
		var root = new Sprite();
		root.name = "root";
		var first = new Sprite();
		var child = new Sprite();
		root.addChild(first);
		root.addChild(child);
		var capture = new RenderTelemetryCapture();
		capture.pushObject(root, 0);
		capture.pushObject(child, 1);
		var saved = capture.snapshotCurrentSource();
		capture.reset();
		root.name = "renamed";
		root.setChildIndex(child, 0);
		capture.pushObject(root, 0);
		capture.pushObject(child, 1);
		Assert.same(["renamed", "Sprite#0"], capture.snapshotCurrentSource().path);
		Assert.same(["root", "Sprite#1"], saved.path);
		capture.reset();
		first.name = "new parent";
		first.addChild(child);
		capture.pushObject(root, 0);
		capture.pushObject(first, 1);
		capture.pushObject(child, 2);
		Assert.same(["renamed", "new parent", "Sprite#0"], capture.snapshotCurrentSource().path);
	}
	#end
}
