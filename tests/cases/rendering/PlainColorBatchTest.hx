package cases.rendering;

import gx.display.BlendMode;
import gx.display.DisplayObject;
import gx.display.Image;
import gx.display.Mesh;
import gx.display.MeshBatch;
import gx.display.Quad;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.particles.ParticleEmitter;
import gx.particles.ParticleEmitterDrawMode;
import gx.rendering.BatchProcessor;
import gx.rendering.BatchTextureInfo;
import gx.rendering.Material;
import gx.rendering.Painter;
import gx.rendering.SDFMaterial;
import gx.rendering.SamplerState;
import gx.rendering.ShaderMaterial;
import gx.text.BitmapFont;
import gx.text.TextField;
import gx.text.TextFormat;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureSmoothing;
import lime.graphics.opengl.GL;
import lime.utils.Float32Array;
import lime.utils.UInt16Array;
import support.CountingContext;
import support.PictureFixture;
import support.RecordingContext;
import utest.Assert;
import utest.Test;

/** Plain colors are drawn along with pictures and words, and look as they do drawn by themselves. */
class PlainColorBatchTest extends Test
{
	private static final QUAD:Array<Float> = [0, 0, 0, 0, 1, 1, 1, 1, 4, 0, 1, 0, 1, 1, 1, 1, 4, 4, 1, 1, 1, 1, 1, 1, 0, 4, 0, 1, 1, 1, 1, 1];

	private var context:RecordingContext;
	private var processor:BatchProcessor;
	private var first:Texture;
	private var second:Texture;

	public function setup():Void
	{
		context = new RecordingContext();
		processor = new BatchProcessor();
		first = Texture.fromColor(4, 4, 0xFF0000);
		second = Texture.fromColor(4, 4, 0x00FF00);
		context.names = [first => "first", second => "second", Texture.sharedWhitePixel() => "white"];
	}

	public function teardown():Void
	{
		first.dispose();
		second.dispose();
	}

	public function testBoxesAndTheWordsOnThemAreOneDraw():Void
	{
		draws(["8: white+first, none"], [for (i in 0...8) i % 2 == 0 ? box() : picture(first, TextureSmoothing.NONE)]);
		draws(["4: first+white+second, none"], [
			picture(first, TextureSmoothing.NONE), box(), picture(second, TextureSmoothing.NONE), box()
		]);
		draws(["3: white+first, trilinear"], [box(), box(), picture(first, TextureSmoothing.TRILINEAR)]);
	}

	/** Each picture is sampled its own way: letters sharp, and the art under them smoothly. */
	public function testPicturesSampledDifferentlyAreOneDraw():Void
	{
		draws(["5: white+first+second, none+bilinear"], [
			box(), picture(first, TextureSmoothing.NONE), box(), picture(second, TextureSmoothing.BILINEAR), box()
		]);
		draws(["3: second+first, trilinear+none"], [
			picture(second, TextureSmoothing.TRILINEAR), picture(first, TextureSmoothing.NONE), picture(second, TextureSmoothing.TRILINEAR)
		]);
		// However a plain color says to sample, it has nothing to sample.
		var plain = box();
		plain.textureSmoothing = TextureSmoothing.NONE;
		draws(["fast"], [plain]);
		draws(["3: none, bilinear"], [box(), plain, box()]);
	}

	/** A texture is sampled one way at a time. */
	public function testOnePictureSampledTwoWaysIsTwoDraws():Void
	{
		draws(["2: first, none", "2: first, bilinear"], [
			picture(first, TextureSmoothing.NONE), picture(first, TextureSmoothing.NONE), picture(first, TextureSmoothing.BILINEAR),
			picture(first, TextureSmoothing.BILINEAR)
		]);
		draws(["2: first+second, none+bilinear", "1: first, bilinear"], [
			picture(first, TextureSmoothing.NONE), picture(second, TextureSmoothing.BILINEAR), picture(first, TextureSmoothing.BILINEAR)
		]);
		// Repeating is a way of sampling too.
		var tiled = picture(first, TextureSmoothing.NONE);
		tiled.textureRepeat = true;
		draws(["fast", "fast"], [picture(first, TextureSmoothing.NONE), tiled]);
	}

	public function testArraysAreSampledTheirOwnWaysToo():Void
	{
		context.arrays = true;
		var letters = new TextureArrayFamily("letters"), tiles = new TextureArrayFamily("tiles");
		letters.addTexture(first);
		tiles.addTexture(second);
		draws(["3: arrays letters+tiles, none+bilinear"], [
			picture(first, TextureSmoothing.NONE), picture(second, TextureSmoothing.BILINEAR), picture(first, TextureSmoothing.NONE)
		]);
		draws(["1: array letters, none", "1: array letters, bilinear"], [picture(first, TextureSmoothing.NONE), picture(first, TextureSmoothing.BILINEAR)]);
		letters.dispose();
		tiles.dispose();
	}

	public function testPlainColorsAloneBindNoPicture():Void
	{
		draws(["fast"], [box()]);
		draws(["2: none, bilinear"], [box(), box()]);
		// A lone box before something it can't be drawn with keeps the fast path.
		draws(["fast", "fast"], [box(), blended(box())]);
		draws(["fast", "2: first, none"], [blended(box()), picture(first, TextureSmoothing.NONE), picture(first, TextureSmoothing.NONE)]);
	}

	public function testAFullBatchStartsAnother():Void
	{
		context.slots = 2;
		draws(["3: white+first, none", "2: second+white, none"], [
			box(), picture(first, TextureSmoothing.NONE), box(), picture(second, TextureSmoothing.NONE), box()
		]);
		// With room for one picture at a time, they can't be drawn together.
		context.slots = 1;
		draws(["fast", "fast", "2: none, bilinear"], [box(), picture(first, TextureSmoothing.NONE), box(), box()]);
	}

	public function testOtherMaterialsAreStillApart():Void
	{
		for (material in [(new SDFMaterial() : Material), new ShaderMaterial()])
		{
			material.texture = first;
			var other = picture(first, TextureSmoothing.BILINEAR);
			other.material = material;
			draws(["fast", "1: first, bilinear", "1: none, bilinear"], [box(), other, box()]);
		}
	}

	public function testPicturesGivenOneByOneJoinToo():Void
	{
		var place = new Matrix(), sharp = new SamplerState(TextureSmoothing.NONE);
		processor.addMesh(box(), place, 1, context);
		processor.addTexturedQuad(first, place, 4, 4, 1, BlendMode.NORMAL, context, sharp);
		processor.addMesh(box(), place, 1, context);
		finish(["3: white+first, none"]);

		processor.addTexturedQuad(null, place, 4, 4, 1, BlendMode.NORMAL, context);
		processor.addTexturedQuad(first, place, 4, 4, 1, BlendMode.NORMAL, context, sharp);
		finish(["2: white+first, none"]);

		for (smoothing in [TextureSmoothing.NONE, TextureSmoothing.BILINEAR])
		{
			processor.addMesh(box(), place, 1, context);
			raw(first, smoothing);
			processor.addMesh(box(), place, 1, context);
			raw(second, smoothing);
			finish(['4: white+first+second, $smoothing']);
		}
	}

	/** A tile map's packets can already have several pictures in each. */
	public function testGeometryOfSeveralPicturesKeepsThem():Void
	{
		var vertices = new Float32Array(QUAD.concat(QUAD)), indices = new UInt16Array([0, 1, 2, 0, 2, 3, 4, 5, 6, 4, 6, 7]);
		var info = BatchTextureInfo.multiSampler([first, second], new Float32Array([0.0, 0, 0, 0, 1, 1, 1, 1]), 8), sharp = new SamplerState(TextureSmoothing.NONE);
		processor.addRawBatch(vertices, 8, indices, 12, BlendMode.NORMAL, info, 2, true, context, sharp);
		finish(["2: first+second, none"]);
		for (count in 1...3)
		{
			for (i in 0...count) processor.addMesh(box(), new Matrix(), 1, context);
			processor.addRawBatch(vertices, 8, indices, 12, BlendMode.NORMAL, info, 2, true, context, sharp);
			processor.addMesh(box(), new Matrix(), 1, context);
			finish(count == 1 ? ["fast", "3: first+second+white, none"] : ["5: white+first+second, none"]);
		}
	}

	/** Draws each on its own, then all together, and compares the pictures. */
	public function testTheyLookAsTheyDoDrawnApart():Void
	{
		#if (js && html5)
		for (api in ["webgl", "webgl2"])
		{
			var apart = drawn(api, 1), together = drawn(api, 0);
			if (apart == null) continue;
			Assert.equals(apart.pixels, together.pixels, api);
			Assert.isTrue(together.draws * 3 < apart.draws, '$api: ${together.draws} draws together, ${apart.draws} apart');
		}
		#end
		Assert.pass();
	}

	#if (js && html5)
	private static function drawn(api:String, slots:Int):{pixels:String, draws:Int}
	{
		var canvas = js.Browser.document.createCanvasElement();
		canvas.width = canvas.height = 160;
		var native:Dynamic = canvas.getContext(api);
		if (native == null) return null;
		var previous = @:privateAccess GL.context;
		@:privateAccess GL.context = cast native;
		var context = new CountingContext(slots), painter = new Painter(), scene = scene();
		var pixels = PictureFixture.drawn(painter, context, scene, 160, 160);
		Assert.equals(GL.NO_ERROR, GL.getError());
		context.dispose();
		@:privateAccess GL.context = previous;
		return {pixels: pixels, draws: context.draws};
	}

	private static function scene():Sprite
	{
		var scene = new Sprite(), art = PictureFixture.numbered(16, 16).texture();
		var background = new Quad(160, 160, 0x203040);
		scene.addChild(background);
		for (i in 0...12)
		{
			var box = new Quad(30, 14, 0x405060 + i * 0x0A0500);
			box.x = 3 + (i % 4) * 39;
			box.y = 4 + Std.int(i / 4) * 24;
			if (i % 3 == 1) box.alpha = 0.6;
			if (i % 5 == 2) box.rotation = 0.2;
			scene.addChild(box);
			var words = new TextField(30, 14, "Ok " + i, new TextFormat(BitmapFont.MINI, BitmapFont.NATIVE_SIZE, 0xFFFFFF));
			words.x = box.x;
			words.y = box.y;
			scene.addChild(words);
		}
		for (i in 0...6)
		{
			var box = new Quad(20, 20, 0x80A0C0), picture = new Image(art);
			box.x = picture.x = 4.5 + i * 25;
			box.y = picture.y = 88.25;
			picture.scaleX = picture.scaleY = 1.3;
			picture.alpha = 0.8;
			picture.textureSmoothing = i < 4 ? TextureSmoothing.BILINEAR : TextureSmoothing.NONE;
			if (i == 5) box.blendMode = BlendMode.ADD;
			scene.addChild(box);
			scene.addChild(picture);
		}
		for (mode in [ParticleEmitterDrawMode.AUTO, ParticleEmitterDrawMode.BATCHED]) for (blend in [BlendMode.NORMAL, BlendMode.ADD])
		{
			var sparks = new ParticleEmitter(art, 4), box = new Quad(12, 12, 0x608040);
			sparks.drawMode = mode;
			sparks.blendMode = blend;
			sparks.rotationMin = sparks.rotationMax = 0.4;
			sparks.emitBurst(0, 0, 1, 0xFFC080, 0, 0, 1, 1, 1, 1, 0.8);
			sparks.x = 104 + scene.numChildren % 7 * 8;
			sparks.y = 132;
			box.x = sparks.x - 4;
			box.y = 128;
			scene.addChild(box);
			scene.addChild(sparks);
		}
		var batch = new MeshBatch(), plain = new Quad(40, 20, 0xC04080), cut = new Image(art);
		cut.textureSmoothing = TextureSmoothing.NONE;
		plain.y = cut.y = 124;
		cut.x = 50;
		batch.addMesh(plain, plain.getLocalMatrix());
		if (batch.canAddMesh(cut)) batch.addMesh(cut, cut.getLocalMatrix());
		scene.addChild(batch);
		return scene;
	}
	#end

	private static function box():Quad
	{
		return new Quad(8, 8, 0x336699);
	}

	private static function picture(texture:Texture, smoothing:TextureSmoothing):Image
	{
		var image = new Image(texture);
		image.textureSmoothing = smoothing;
		return image;
	}

	private static function blended(mesh:Quad):Quad
	{
		mesh.blendMode = BlendMode.MULTIPLY;
		return mesh;
	}

	private function raw(texture:Texture, smoothing:TextureSmoothing):Void
	{
		processor.addRawBatch(new Float32Array(QUAD), 4, new UInt16Array([0, 1, 2, 0, 2, 3]), 6, BlendMode.NORMAL, BatchTextureInfo.single(texture), 1, true, context,
			new SamplerState(smoothing));
	}

	private function draws(expected:Array<String>, meshes:Array<Mesh>, ?pos:haxe.PosInfos):Void
	{
		for (mesh in meshes) processor.addMesh(mesh, new Matrix(), 1, context);
		finish(expected, pos);
	}

	private function finish(expected:Array<String>, ?pos:haxe.PosInfos):Void
	{
		processor.finish(context);
		Assert.same(expected, context.log, null, null, null, pos);
		context.log = [];
	}
}
