package cases.ui;

import gx.GraphaxeConfig;
import gx._internal.lime.rendering.GLRenderContext;
import gx.display.BitmapData;
import gx.display.Sprite;
import gx.runtime.GraphaxeRuntime;
import gx.ui.Theme;
import gx.ui.ThemeSkinSource;
import utest.Assert;
import utest.Test;

/** The page a theme packs its skins on has room for all of them, whatever their sizes and order. */
@:access(gx.runtime.GraphaxeRuntime)
class ThemeSkinAtlasTest extends Test {
	var previous:GraphaxeRuntime;
	var runtime:GraphaxeRuntime;
	var seed = 1;

	public function setup():Void {
		previous = GraphaxeRuntime.current;
		runtime = new GraphaxeRuntime(new GraphaxeConfig(64, 64), () -> new Sprite(), new IdleContext());
	}

	public function teardown():Void {
		runtime.dispose();
		GraphaxeRuntime.__setCurrentRuntime(previous);
	}

	/** Packed in rows one after another these are 256 by 156, but the page's own packer puts the last one in a row of its own. */
	public function testAFewOfDifferentHeights():Void check([[160, 16], [120, 32], [80, 12], [120, 96], [120, 96]]);

	public function testAnySizes():Void {
		for (round in 0...400) {
			seed = round * 7919 + 1;
			check([for (_ in 0...3 + below(20)) [1 + below(160), 1 + below(100)]]);
		}
	}

	function check(sizes:Array<Array<Int>>):Void {
		var theme = new SizedTheme(sizes), wrong = [];
		for (i in 0...sizes.length) {
			var texture = theme.getSkinTexture("skin" + i, runtime);
			if (texture == null) wrong.push('$i is missing');
			else if (texture.width != sizes[i][0] || texture.height != sizes[i][1]) wrong.push('$i is ${texture.width} by ${texture.height}');
		}
		Assert.equals("", wrong.join(", "), 'Of $sizes: ${wrong.join(", ")}');
	}

	function below(n:Int):Int {
		seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
		return (seed >> 8) % n;
	}
}

/** Nothing is drawn here, so it needs no window. */
private class IdleContext extends GLRenderContext {
	override public function flushCommands():Void {}
}

private class SizedTheme extends Theme {
	final sizes:Array<Array<Int>>;

	public function new(sizes:Array<Array<Int>>) {
		super();
		this.sizes = sizes;
	}

	override public function buildTextureSkinSources():Array<ThemeSkinSource> {
		var sources = super.buildTextureSkinSources();
		for (i in 0...sizes.length) sources.push(ThemeSkinSource.fromBitmapData("skin" + i, () -> new BitmapData(sizes[i][0], sizes[i][1], true, 0xFF336699)));
		return sources;
	}
}
