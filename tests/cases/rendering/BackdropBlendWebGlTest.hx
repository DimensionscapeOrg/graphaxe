package cases.rendering;

import gx.display.BlendMode;
import gx.display.Quad;
import gx.display.Sprite;
import support.GlRig;
import support.HandDrawn;
import support.PageAudit;
import utest.Assert;
import utest.Test;

/** A blend that reads what is under it leaves that as it is where the group has nothing to draw, and mixes with the right part where it has. */
class BackdropBlendWebGlTest extends Test {
	public function testWhatIsBehindStaysTheRightWayUp():Void {
		for (api in ["webgl2", "webgl"]) for (onScreen in [false, true]) {
			var rig = GlRig.open(0, api, 48);
			if (rig == null) {
				Assert.pass();
				continue;
			}
			var hand = new HandDrawn(48, 48, 0), scene = new Sprite(), group = new Sprite();
			var add = (to:Sprite, x:Int, y:Int, width:Int, height:Int, color:Int, blend:BlendMode) -> {
				var quad = new Quad(width, height, color);
				quad.x = x;
				quad.y = y;
				to.addChild(quad);
				hand.rect(x, y, width, height, (_, _) -> 0xFFFFFFFF, color, 1, blend);
			};
			rig.runtime.stage.addChild(scene);
			add(scene, 0, 0, 48, 20, 0xFF4020, NORMAL);
			add(scene, 0, 20, 48, 28, 0x2040FF, NORMAL);
			scene.addChild(group);
			add(group, 8, 8, 8, 8, 0x808080, BlendMode.DIFFERENCE);
			add(group, 32, 32, 8, 8, 0x808080, BlendMode.DIFFERENCE);
			group.blendMode = BlendMode.DIFFERENCE;
			var wrong = PageAudit.unlike(onScreen && GlRig.READS_SCREEN ? rig.drawScreen() : rig.drawStaged(scene, 48, 48), hand.picture, 2);
			Assert.isNull(wrong, '$api, ${onScreen ? "on the screen" : "in a texture"}: $wrong');
			scene.dispose();
			rig.dispose();
		}
	}
}
