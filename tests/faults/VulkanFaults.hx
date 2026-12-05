package faults;

import gx.display.BlendMode;
import gx.display.DisplayObject;
import gx.display.Image;
import gx.display.MeshBatch;
import gx.display.Quad;
import gx.display.Sprite;
import gx.display.TileMap;
import gx.display.TileMapRenderMode;
import gx.particles.ParticleBatch;
import gx.rendering.SDFMaterial;
import gx.textures.DynamicTextureAtlas;
import gx.textures.DynamicTextureAtlasOptions;
import gx.textures.Texture;
import gx.textures.TextureSmoothing;
import gx.textures.Tileset;
import support.GlRig;
import support.HandDrawn;
import support.PageAudit;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/**
 * What is drawn otherwise with Vulkan than it should be, one small thing at a time. With OpenGL and in a browser all of this
 * is right, so there these pass. To run them: `haxelib run lime test tests/native/graphics hl -Dvulkan -Dfaults` with
 * `TESTS=Vulkan` in the environment.
 */
class VulkanFaults extends Test {
	static inline final SIZE = 32;
	static final BLENDS = [BlendMode.NORMAL, BlendMode.ADD, BlendMode.MULTIPLY, BlendMode.SCREEN, BlendMode.SUBTRACT];

	var rig:GlRig;
	var hand:HandDrawn;
	var art:PictureFixture;
	var page:Texture;

	/** Every kind of thing with every blend, by itself. */
	public function testEachAlone():Void each((kind, blend, alpha) -> [thing(kind, 4, 3, blend, alpha)]);

	/** A plain quad over every kind of thing. */
	public function testAQuadAfterEach():Void each((kind, blend, alpha) -> [thing(kind, 4, 3, NORMAL, 1), thing("quad", 8, 6, blend, alpha)]);

	/** Every kind of thing over a plain quad. */
	public function testEachAfterAQuad():Void each((kind, blend, alpha) -> [thing("quad", 8, 6, NORMAL, 1), thing(kind, 4, 3, blend, alpha)]);

	public function testADistanceFieldIsDrawn():Void {
		if (!open()) return;
		var made = new Image(page, 0xFFFFFF), material = new SDFMaterial(0.3, 0.5);
		material.setupOutline(0.25, 0xFF8020, 1);
		material.texture = page;
		made.material = material;
		var wrong = PageAudit.unlike(rig.draw(made, SIZE, SIZE, 0x405060), rig.draw(new Sprite(), SIZE, SIZE, 0x405060), 9);
		Assert.notNull(wrong, "nothing is drawn");
		made.dispose();
		close();
	}

	/** `runtime.drawTextureToTexture`, and so a page that is made on the card, between two frames. */
	public function testATextureIsDrawnIntoBetweenFrames():Void {
		if (!open()) return;
		var atlas = new DynamicTextureAtlas(rig.runtime, new DynamicTextureAtlasOptions(32, 32, 1, 1, GPU)), fault:Dynamic = null;
		try atlas.addTexture("a", page) catch (error:Dynamic) fault = error;
		Assert.isNull(fault, '$fault');
		atlas.dispose();
		close();
	}

	/** A group with a blend that reads what is behind it, over one plain color. */
	public function testABlendThatReadsWhatIsBehind():Void {
		if (!open()) return;
		var wrong = [];
		for (blend in [BlendMode.OVERLAY, BlendMode.HARDLIGHT, BlendMode.DIFFERENCE, BlendMode.EXCLUSION]) {
			hand = new HandDrawn(SIZE, SIZE, 0x405060);
			var group = new Sprite(), quad = new Quad(10, 8, 0xC08040), scene = new Sprite();
			group.addChild(quad);
			quad.x = 6;
			quad.y = 5;
			group.blendMode = blend;
			scene.addChild(group);
			rig.runtime.stage.addChild(scene);
			hand.rect(6, 5, 10, 8, (_, _) -> 0xFFFFFFFF, 0xC08040, 1, blend);
			var fault = PageAudit.unlike(rig.drawStaged(scene, SIZE, SIZE, 0x405060), hand.picture, 5);
			if (fault != null) wrong.push('$blend: $fault');
			scene.dispose();
		}
		Assert.same([], wrong, wrong.join("\n"));
		close();
	}

	// -- What the tests are made with

	function each(things:(kind:String, blend:BlendMode, alpha:Float) -> Array<DisplayObject>):Void {
		if (!open()) return;
		var wrong = [];
		for (kind in ["quad", "image", "particle", "mesh", "tiles shared", "tiles direct"]) for (blend in BLENDS) for (alpha in [1, 0.5]) {
			hand = new HandDrawn(SIZE, SIZE, 0x405060);
			var scene = new Sprite();
			for (one in things(kind, blend, alpha)) scene.addChild(one);
			var fault = PageAudit.unlike(rig.draw(scene, SIZE, SIZE, 0x405060), hand.picture, 5);
			if (fault != null) wrong.push('$kind, $blend, $alpha: $fault');
			scene.dispose();
		}
		Assert.same([], wrong, wrong.join("\n"));
		close();
	}

	function thing(kind:String, x:Int, y:Int, blend:BlendMode, alpha:Float):DisplayObject {
		var made:DisplayObject = null, color = kind == "quad" ? 0x80C020 : 0xFFFFFF;
		switch (kind) {
			case "quad": made = new Quad(art.width, art.height, color);
			case "image": made = sharp(new Image(page));
			case "mesh":
				var mesh = new MeshBatch(), image = sharp(new Image(page));
				image.blendMode = blend;
				mesh.addMesh(image);
				made = mesh;
			case "particle":
				var cloud = new ParticleBatch(page, 4);
				cloud.quads.x[0] = art.width / 2;
				cloud.quads.y[0] = art.height / 2;
				cloud.quads.rotation[0] = 0;
				cloud.quads.scaleX[0] = cloud.quads.scaleY[0] = 1;
				cloud.quads.red[0] = cloud.quads.green[0] = cloud.quads.blue[0] = cloud.quads.alpha[0] = 1;
				cloud.quads.frame[0] = 0;
				cloud.quads.count = 1;
				cloud.setParticlesChanged();
				made = cloud;
			default:
				// A tile map has no blends of its own
				blend = NORMAL;
				var map = new TileMap(art.width, art.height, 1, 1), set = new Tileset();
				map.renderMode = kind == "tiles shared" ? TileMapRenderMode.SHARED : TileMapRenderMode.DIRECT;
				map.textureSmoothing = TextureSmoothing.NONE;
				set.addTile(0, page);
				map.addLayer("ground", set).setTile(0, 0, 0);
				made = map;
		}
		made.x = x;
		made.y = y;
		made.alpha = alpha;
		made.blendMode = blend;
		hand.rect(x, y, art.width, art.height, kind == "quad" ? (_, _) -> 0xFFFFFFFF : PageAudit.argb(art).get, color, alpha, blend);
		return made;
	}

	static function sharp(image:Image):Image {
		image.textureSmoothing = TextureSmoothing.NONE;
		return image;
	}

	function open():Bool {
		rig = GlRig.open(0, "webgl2", SIZE);
		if (rig == null) {
			Assert.pass();
			return false;
		}
		art = PictureFixture.numbered(12, 10);
		page = art.texture();
		return true;
	}

	function close():Void {
		Assert.equals(0, rig.error());
		page.dispose();
		rig.dispose();
	}
}
