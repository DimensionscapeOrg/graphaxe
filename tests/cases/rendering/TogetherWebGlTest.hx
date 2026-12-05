package cases.rendering;

import gx.display.BlendMode;
import gx.display.DisplayObject;
import gx.display.Image;
import gx.display.MeshBatch;
import gx.display.Quad;
import gx.display.Sprite;
import gx.math.Rectangle;
import gx.rendering.SDFMaterial;
import gx.text.BitmapFont;
import gx.text.TextField;
import gx.text.TextFormat;
import gx.textures.Texture;
import gx.textures.TextureBatchMode;
import gx.textures.TextureSmoothing;
import gx.textures.TextureTree;
import gx.textures.TextureTreeOptions;
import support.GlRig;
import support.Lot;
import support.PageAudit;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/**
 * What can't be worked out by hand, turned, stretched, smoothed and shaped by a shader, looks the same drawn along with
 * other things as it does drawn by itself.
 */
class TogetherWebGlTest extends Test {
	static inline final SIZE = 48;

	var lot:Lot;
	var arts:Array<Texture>;

	public function testInOneDrawOrInMany():Void {
		for (way in [
			{slots: 0, api: "webgl2", mode: TextureBatchMode.STANDARD}, {slots: 0, api: "webgl2", mode: TextureBatchMode.ADVANCED}, {slots: 2, api: "webgl2", mode: TextureBatchMode.ADVANCED},
			{slots: 1, api: "webgl2", mode: TextureBatchMode.ADVANCED}, {slots: 0, api: "webgl", mode: TextureBatchMode.STANDARD}, {slots: 2, api: "webgl", mode: TextureBatchMode.ADVANCED}
		]) {
			var rig = GlRig.open(way.slots, way.api);
			if (rig == null) {
				Assert.pass();
				continue;
			}
			var tree = new TextureTree(null, new TextureTreeOptions(64, 64, 2, 1, null, CPU, way.mode), rig.runtime), together = 0, apart = 0;
			arts = [for (i in 0...14) tree.addTexture('art/$i', PictureFixture.numbered(7 + i % 4 * 5, 9 + i % 3 * 6, null, i).texture())];
			// Two that are in no tree: one that can be repeated, and one of whatever size
			for (i in 0...2) arts.push(PictureFixture.numbered(i == 0 ? 8 : 11, i == 0 ? 16 : 5, null, 20 + i).texture());
			lot = new Lot(5);
			// Nothing at all is the same however it is drawn
			for (what => node in ["words" => (words() : DisplayObject), "a shape" => shaped()]) {
				Assert.notNull(PageAudit.unlike(rig.drawApart([node], SIZE, SIZE, 0x405060), rig.drawApart([], SIZE, SIZE, 0x405060), 9), '$what, $way: nothing is drawn');
				node.dispose();
			}
			for (round in 0...50) {
				lot = new Lot(round + 1);
				var scene = new Sprite(), nodes = [for (_ in 0...2 + lot.below(12)) thing(0)], where = 'round $round, $way';
				var alone = rig.drawApart(nodes, SIZE, SIZE, 0x405060);
				for (node in nodes) scene.addChild(node);
				var wrong = PageAudit.unlike(rig.draw(scene, SIZE, SIZE, 0x405060), alone, 1);
				Assert.isNull(wrong, '$where: $wrong');
				together += rig.last.draws;
				apart += nodes.length;
				scene.dispose();
			}
			Assert.isTrue(way.slots > 0 || together < apart, '$together draws for $apart things, $way');
			Assert.equals(0, rig.error());
			arts[14].dispose();
			arts[15].dispose();
			tree.dispose();
			rig.dispose();
		}
	}

	function thing(depth:Int):DisplayObject {
		var made:DisplayObject = switch (lot.below(depth == 0 ? 10 : 8)) {
			case 0 | 1: colored(new Quad(1 + lot.below(20), 1 + lot.below(20), lot.below(0x1000000)));
			case 2 | 3 | 4: picture();
			case 5: shaped();
			case 6:
				words();
			case 7:
				var mesh = new MeshBatch(), smoothing = lot.pick([TextureSmoothing.NONE, TextureSmoothing.BILINEAR]);
				for (_ in 0...1 + lot.below(4)) {
					var one = new Image(arts[lot.below(14)], lot.below(0x1000000));
					one.textureSmoothing = smoothing;
					place(one);
					one.blendMode = NORMAL;
					mesh.addMesh(one, one.getLocalMatrix(), one.alpha);
					one.dispose();
				}
				mesh;
			default:
				var group = new Sprite();
				for (_ in 0...1 + lot.below(4)) group.addChild(thing(depth + 1));
				if (lot.chance(2)) group.clipRect = new Rectangle(lot.below(10), lot.below(10), 5 + lot.below(30), 5 + lot.below(30));
				group;
		}
		place(made);
		return made;
	}

	function words():TextField
		return new TextField(40, 14, "Ab" + lot.below(100), new TextFormat(BitmapFont.MINI, BitmapFont.NATIVE_SIZE * (1 + lot.below(2)), lot.below(0x1000000)));

	function picture():Image {
		var which = lot.below(arts.length), made = new Image(arts[which], lot.chance(2) ? 0xFFFFFF : lot.below(0x1000000));
		made.textureSmoothing = lot.pick([TextureSmoothing.NONE, TextureSmoothing.BILINEAR]);
		if (which == 14 && lot.chance(2)) {
			made.textureRepeat = true;
			for (corner in 0...4) made.vertexData.setTexCoords(corner, corner == 1 || corner == 2 ? 2.5 : 0, (corner >> 1) * 1.5);
			made.setVertexDataChanged();
		}
		colored(made);
		return made;
	}

	/** Edges from a distance, as letters are drawn: what is in the shader's settings can't be another's. **/
	function shaped():Image {
		var made = new Image(arts[lot.below(14)], lot.below(0x1000000)), material = new SDFMaterial(0.1 * (1 + lot.below(3)), 0.3 + 0.1 * lot.below(4));
		switch (lot.below(4)) {
			case 0: material.setupOutline(0.25, lot.below(0x1000000), 1);
			case 1: material.setupGlow(0.2, lot.below(0x1000000), 0.7);
			case 2: material.setupDropShadow(0.2, 2, 2, lot.below(0x1000000), 0.7);
			default:
		}
		material.texture = made.texture;
		made.material = material;
		return made;
	}

	function colored<T:Quad>(quad:T):T {
		if (lot.chance(3)) {
			for (corner in 0...4) {
				quad.vertexData.setColor(corner, lot.below(0x1000000));
				quad.vertexData.setAlpha(corner, lot.part());
			}
			quad.setVertexDataChanged();
		}
		return quad;
	}

	function place(node:DisplayObject):Void {
		node.x = lot.below(SIZE);
		node.y = lot.below(SIZE);
		if (lot.chance(2)) node.rotation = lot.part() * 6.28;
		if (lot.chance(2)) {
			node.scaleX = lot.pick([0.4, 1.7, -1, 2]);
			node.scaleY = lot.pick([0.6, 1.3, -1.5, 2]);
		}
		node.alpha = lot.chance(2) ? 1 : lot.part();
		if (lot.chance(3)) node.blendMode = lot.pick([BlendMode.ADD, BlendMode.MULTIPLY, BlendMode.SCREEN]);
	}
}
