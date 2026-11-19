package cases.motion;

import gx.display.Quad;
import gx.display.Sprite;
import gx.motion.tween.Tween;
import gx.motion.tween.TweenProperty;
import gx.motion.tween.TweenPropertyInfo;
import gx.motion.tween.Tweenable;
import utest.Assert;
import utest.Test;

/** `@:tween` fields: ids, reads and writes, names for an editor, and ids that a subclass counts on from. */
class TweenMacroTest extends Test
{
	public function testFieldsGetIdsAndTween():Void
	{
		var camera = new MacroCamera();
		new Tween(camera, 1.0).animate(MacroCamera.ZOOM, 2.0).animate(MacroCamera.FOLLOW_X, 100).advanceTime(0.5);
		Assert.floatEquals(1.5, camera.zoom);
		Assert.floatEquals(50.0, camera.followX);
		Assert.equals(TweenProperty.FIRST_CUSTOM, (MacroCamera.ZOOM : Int));
	}

	public function testAColourFieldBlendsPerChannel():Void
	{
		var camera = new MacroCamera();
		camera.tint = 0xFF000000;
		Assert.equals(TweenProperty.KIND_COLOR, MacroCamera.TINT.kind);
		new Tween(camera, 1.0).animate(MacroCamera.TINT, 0xFF8040FF).advanceTime(0.5);
		Assert.equals(0xFF40207F, camera.tint);
	}

	public function testASetterRuns():Void
	{
		var camera = new MacroCamera();
		new Tween(camera, 1.0).animate(MacroCamera.SHAKE, 4.0).advanceTime(1.0);
		Assert.equals(1, camera.shakeSets);
	}

	public function testNamesForTheEditor():Void
	{
		var camera = new MacroCamera();
		Assert.equals(MacroCamera.ZOOM, camera.findTweenProperty("zoom"));
		Assert.equals(TweenProperty.NONE, camera.findTweenProperty("nothing"));
		var listed:Array<TweenPropertyInfo> = [];
		camera.listTweenProperties(listed);
		Assert.same(["zoom", "followX", "tint", "shake"], [for (info in listed) info.name]);
	}

	public function testDisplayObjectsListTheirsByName():Void
	{
		var quad = new Quad(10, 10);
		Assert.equals(TweenProperty.ALPHA, quad.findTweenProperty("alpha"));
		Assert.equals(TweenProperty.COLOR, quad.findTweenProperty("color"));
		Assert.equals(TweenProperty.NONE, new Sprite().findTweenProperty("color"));
		Assert.equals(TweenProperty.Z, new Sprite().findTweenProperty("z"));
		var listed:Array<TweenPropertyInfo> = [];
		quad.listTweenProperties(listed);
		var names = [for (info in listed) info.name];
		Assert.isTrue(names.indexOf("x") >= 0 && names.indexOf("height") >= 0);
		Assert.equals("color", names[names.length - 1]); // the parent's first, the Quad's own last
	}

	public function testASubclassCountsOnFromItsParent():Void
	{
		Assert.equals(TweenProperty.FIRST_CUSTOM + 4, (MacroDolly.TRACK : Int));
		var dolly = new MacroDolly();
		Assert.equals(MacroCamera.ZOOM, dolly.findTweenProperty("zoom"));
		Assert.equals(MacroDolly.TRACK, dolly.findTweenProperty("track"));
		new Tween(dolly, 1.0).animate(MacroCamera.ZOOM, 3.0).animate(MacroDolly.TRACK, 10.0).advanceTime(1.0);
		Assert.floatEquals(3.0, dolly.zoom);
		Assert.floatEquals(10.0, dolly.track);
	}

	public function testADisplaySubclassAddsItsOwn():Void
	{
		var label = new MacroLabel();
		new Tween(label, 1.0).animate(MacroLabel.LIFT, 8.0).animate(TweenProperty.ALPHA, 0.0).advanceTime(0.5);
		Assert.floatEquals(4.0, label.lift);
		Assert.floatEquals(0.5, label.alpha);
		Assert.equals(MacroLabel.LIFT, label.findTweenProperty("lift"));
		Assert.equals(TweenProperty.X, label.findTweenProperty("x"));
	}
}

private class MacroCamera implements Tweenable
{
	@:tween public var zoom:Float = 1.0;
	@:tween public var followX:Float = 0.0;
	@:tween(color) public var tint:Int = 0;
	@:tween public var shake(default, set):Float = 0.0;

	public var shakeSets:Int = 0;

	public function new() {}

	function set_shake(value:Float):Float
	{
		shakeSets++;
		return shake = value;
	}
}

private class MacroDolly extends MacroCamera
{
	@:tween public var track:Float = 0.0;
}

private class MacroLabel extends Sprite
{
	@:tween public var lift:Float = 0.0;
}
