package cases.textures;

import gx.display.TileMap;
import gx.textures.Tileset;
import utest.Assert;
import utest.Test;

/** An animation's frame at any time, those of a browser's clock included, which counts from 1970: too many frames for an `Int`. */
class TilesetAnimationTest extends Test {
	static final TIMES = [0.0, 100.25, 1766531234.5, 4000000000.125];

	public function testOneThatIsPlayedOnce():Void {
		var tiles = new Tileset();
		for (fps in [2, 5, 10, 20, 40, 60]) {
			tiles.addAnimation(9, [0, 1, 2], fps, false);
			for (now in TIMES) {
				Assert.equals(now * fps < 3 ? 0 : 2, tiles.resolveFrameIndex(9, -1, now, 0, 1), '$fps frames a second at $now');
				// Begun now, a frame later, and before it begins
				Assert.equals(0, tiles.resolveFrameIndex(9, -1, now, -now, 1));
				Assert.equals(1, tiles.resolveFrameIndex(9, -1, now + 1.5 / fps, -now, 1));
				Assert.equals(2, tiles.resolveFrameIndex(9, -1, now + 60, -now, 1));
				Assert.equals(0, tiles.resolveFrameIndex(9, -1, now - 60, -now, 1));
			}
		}
	}

	public function testOneThatGoesRound():Void {
		var tiles = new Tileset();
		tiles.addAnimation(9, [0, 1, 2], 40);
		for (now in TIMES) {
			var first = tiles.resolveFrameIndex(9, -1, now + 0.01, 0, 1);
			for (step in 0...7) Assert.equals((first + step) % 3, tiles.resolveFrameIndex(9, -1, now + 0.01 + step / 40, 0, 1), 'at $now, $step on');
		}
		Assert.equals(2, tiles.resolveFrameIndex(9, -1, -0.01, 0, 1));
	}

	/** A cell keeps when its animation began to a fraction of a frame. */
	public function testACellKeepsWhenItBegan():Void {
		var tiles = new Tileset(), map = new TileMap(4, 4), layer = map.addLayer("ground", tiles);
		tiles.addAnimation(9, [0, 1], 4, false);
		layer.setTile(0, 0, 0);
		layer.setAnimationOverride(0, 0, 9, -1766531234.567, 1.1);
		@:privateAccess {
			var chunk = layer.chunks[0];
			Assert.isTrue(Math.abs(chunk.animationPhaseOffsets[0] + 1766531234.567) < 0.0001);
			// The same again is no change
			chunk.dirty = false;
			layer.setAnimationOverride(0, 0, 9, -1766531234.567, 1.1);
			Assert.isFalse(chunk.dirty);
		}
		map.dispose();
	}
}
