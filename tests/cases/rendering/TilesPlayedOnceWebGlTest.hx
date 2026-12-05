package cases.rendering;

import gx.display.TileMap;
import gx.textures.TextureSmoothing;
import gx.textures.Tileset;
import support.GlRig;
import support.PageAudit;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** A tile whose animation is played once goes from its first picture to its last and stays there, though the clock of a browser counts from 1970. */
class TilesPlayedOnceWebGlTest extends Test {
	public function testOneThatEndedLongAgoShowsItsLast():Void {
		// Some of these wrap around to a number above zero, and some below, whatever the time is
		for (fps in [2, 5, 10, 20, 40, 60]) play(fps, 0, (first, last) -> {
			Assert.isFalse(first(), '$fps frames a second: it shows the first');
			Assert.isTrue(last(), '$fps frames a second');
		});
	}

	public function testOneBegunNowGoesFromFirstToLast():Void {
		play(4, -haxe.Timer.stamp(), (first, last) -> {
			Assert.isTrue(first(), "it doesn't begin at the first");
			var from = haxe.Timer.stamp();
			while (haxe.Timer.stamp() - from < 0.6) {}
			Assert.isTrue(last(), "it doesn't end at the last");
		});
	}

	static function play(fps:Float, offset:Float, look:(first:Void->Bool, last:Void->Bool) -> Void):Void {
		var rig = GlRig.open(), map = new TileMap(6, 6), tiles = new Tileset(), arts = [for (i in 0...2) PictureFixture.numbered(6, 6, null, i + 1)];
		if (rig == null) {
			Assert.pass();
			return;
		}
		map.textureSmoothing = TextureSmoothing.NONE;
		for (i => art in arts) tiles.addTile(i, art.texture());
		tiles.addAnimation(9, [0, 1], fps, false);
		var layer = map.addLayer("a", tiles), shows = (i:Int) -> PageAudit.unlike(rig.draw(map, 6, 6), PageAudit.argb(arts[i]), 1) == null;
		layer.setTile(0, 0, 0);
		layer.setAnimationOverride(0, 0, 9, offset);
		look(() -> shows(0), () -> shows(1));
		map.dispose();
		rig.dispose();
	}
}
