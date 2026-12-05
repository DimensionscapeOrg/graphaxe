package cases.rendering;

import gx.display.Image;
import gx.display.MeshBatch;
import gx.display.Quad;
import gx.display.Sprite;
import support.GlRig;
import support.HandDrawn;
import support.PageAudit;
import utest.Assert;
import utest.Test;

/**
 * A draw takes 16,383 quads. The last corner of one more would have the number 65535, which in WebGL 2 always means
 * "begin again", and half of that quad wasn't drawn.
 */
class FullDrawWebGlTest extends Test {
	public function testTheLastOfAFullDraw():Void {
		for (inOneMesh in [false, true]) for (count in [16383, 16384, 16385]) {
			var rig = GlRig.open(0, "webgl2");
			if (rig == null) {
				Assert.pass();
				return;
			}
			var hand = new HandDrawn(32, 32, 0), scene = new Sprite(), mesh = new MeshBatch();
			for (i in 0...count) {
				var last = i == count - 1 || i == 16383, made = last ? new Quad(12, 12, 0xFF8040) : new Quad(1, 1, 0x204060);
				var at = !last ? 0 : i == 16383 ? 2 : 18;
				made.x = made.y = at;
				if (inOneMesh && i < 16383) {
					mesh.addMesh(made, made.getLocalMatrix());
					made.dispose();
				} else {
					if (inOneMesh && mesh.parent == null) scene.addChild(mesh);
					scene.addChild(made);
				}
				if (last || i == 0) hand.rect(at, at, last ? 12 : 1, last ? 12 : 1, (_, _) -> 0xFFFFFFFF, last ? 0xFF8040 : 0x204060, 1, NORMAL);
			}
			if (mesh.parent == null) scene.addChild(mesh);
			var wrong = PageAudit.unlike(rig.draw(scene, 32, 32), hand.picture, 1);
			Assert.isNull(wrong, '$count, ${inOneMesh ? "in one mesh" : "each by itself"}: $wrong');
			scene.dispose();
			rig.dispose();
		}
	}
}
