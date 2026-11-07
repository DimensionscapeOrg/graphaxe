package cases.display;

import gx.core.StatsDisplay;
import utest.Assert;
import utest.Test;

class StatsDisplayModeTest extends Test {
	public function testCompactShowsOnlyFpsAndMemory():Void {
		var stats = new StatsDisplay();
		var full = lines(@:privateAccess stats.labels.text);
		Assert.isTrue(full.length > 2);
		var fullHeight:Float = @:privateAccess stats.background.height;

		stats.compact = true;
		Assert.same(["fps:", "mem:"], lines(@:privateAccess stats.labels.text));
		Assert.equals(2, lines(@:privateAccess stats.values.text).length);
		Assert.isTrue((@:privateAccess stats.background.height : Float) < fullHeight);

		stats.compact = false;
		Assert.same(full, lines(@:privateAccess stats.labels.text));
		Assert.floatEquals(fullHeight, @:privateAccess stats.background.height);
		stats.dispose();
	}

	public function testBackgroundAlphaIsClamped():Void {
		var stats = new StatsDisplay();
		stats.backgroundAlpha = 0.25;
		Assert.floatEquals(0.25, stats.backgroundAlpha);
		stats.backgroundAlpha = 3;
		Assert.floatEquals(1.0, stats.backgroundAlpha);
		stats.backgroundAlpha = -1;
		Assert.floatEquals(0.0, stats.backgroundAlpha);
		stats.dispose();
	}

	/** The field's lines, however it stores its line breaks. **/
	static function lines(text:String):Array<String> {
		return StringTools.replace(StringTools.replace(text, "\r\n", "\n"), "\r", "\n").split("\n");
	}
}
