package cases.rendering;

import gx.display.Image;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.rendering.BatchProcessor;
import gx.rendering.Painter;
import gx.text.TextField;
import gx.text.TextFormat;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureSmoothing;
import lime.graphics.opengl.GL;
import support.CountingContext;
import support.PictureFixture;
import support.RecordingContext;
import utest.Assert;
import utest.Test;

/** A family of few textures, such as a font's pages, is drawn along with pictures outside it (`TextureArrayFamily.minimumLayers`). */
class TextureFamilyBatchTest extends Test
{
	private var context:RecordingContext;
	private var processor:BatchProcessor;
	private var pages:Array<Texture>;
	private var picture:Texture;
	private var family:TextureArrayFamily;

	public function setup():Void
	{
		context = new RecordingContext();
		context.arrays = true;
		processor = new BatchProcessor();
		pages = [for (i in 0...3) Texture.fromColor(4, 4, 0xFF0000)];
		picture = Texture.fromColor(4, 4, 0x00FF00);
		family = new TextureArrayFamily("font");
		context.names = [picture => "picture", pages[0] => "a", pages[1] => "b", pages[2] => "c"];
	}

	public function teardown():Void
	{
		for (page in pages) page.dispose();
		picture.dispose();
		family.dispose();
	}

	public function testAFamilyOfAnySizeIsAnArrayUnlessItSays():Void
	{
		family.addTexture(pages[0]);
		draws(["1: array font, none", "1: picture, none", "1: array font, none"], [pages[0], picture, pages[0]]);
		family.addTexture(pages[1]);
		draws(["2: array font, none", "1: picture, none"], [pages[0], pages[1], picture]);
	}

	public function testOneTooSmallForAnArrayGoesWithOtherPictures():Void
	{
		family.minimumLayers = 3;
		family.addTexture(pages[0]);
		draws(["fast"], [pages[0]]);
		draws(["4: picture+a, none"], [picture, pages[0], picture, pages[0]]);
		family.addTexture(pages[1]);
		draws(["4: a+b+picture, none"], [pages[0], pages[1], picture, pages[0]]);
		// Once it's big enough it's an array again.
		family.addTexture(pages[2]);
		draws(["3: array font, none", "1: picture, none", "1: array font, none"], [pages[0], pages[1], pages[2], picture, pages[0]]);
	}

	public function testTwoTooSmallGoWithOtherPicturesToo():Void
	{
		var other = new TextureArrayFamily("bold");
		family.minimumLayers = other.minimumLayers = 3;
		family.addTexture(pages[0]);
		other.addTexture(pages[1]);
		draws(["3: a+b+picture, none"], [pages[0], pages[1], picture]);
		other.dispose();
	}

	public function testOneTooSmallStillGoesWithAnotherFamilysArray():Void
	{
		family.minimumLayers = 3;
		family.addTexture(pages[0]);
		var tiles = new TextureArrayFamily("tiles");
		tiles.addTexture(pages[1]);
		tiles.addTexture(pages[2]);
		draws(["3: arrays font+tiles, none"], [pages[0], pages[1], pages[2]]);
		draws(["3: arrays tiles+font, none"], [pages[1], pages[2], pages[0]]);
		tiles.dispose();
	}

	/** The words on the controls of a tool: real ones, of two sizes, over pictures. */
	public function testWordsAndThePicturesTheyAreOnAreOneDraw():Void
	{
		#if (js && html5)
		var canvas = js.Browser.document.createCanvasElement();
		canvas.width = canvas.height = 128;
		var native:Dynamic = canvas.getContext("webgl2");
		if (native == null)
		{
			Assert.pass();
			return;
		}
		var previous = @:privateAccess GL.context;
		@:privateAccess GL.context = cast native;
		var context = new CountingContext(0), scene = new Sprite(), art = PictureFixture.numbered(16, 16).texture();
		for (i in 0...8)
		{
			var skin = new Image(art), words = new TextField(120, 16, "Words " + i, new TextFormat("_sans", i % 2 == 0 ? 11 : 13, 0xFFFFFF));
			skin.textureSmoothing = TextureSmoothing.NONE;
			skin.y = words.y = i * 16;
			scene.addChild(skin);
			scene.addChild(words);
		}
		PictureFixture.drawn(new Painter(), context, scene, 128, 128);
		Assert.isTrue(context.supportsTextureArrays());
		Assert.equals(1, context.draws);
		context.dispose();
		@:privateAccess GL.context = previous;
		#end
		Assert.pass();
	}

	private function draws(expected:Array<String>, textures:Array<Texture>, ?pos:haxe.PosInfos):Void
	{
		for (texture in textures)
		{
			var image = new Image(texture);
			image.textureSmoothing = TextureSmoothing.NONE;
			processor.addMesh(image, new Matrix(), 1, context);
		}
		processor.finish(context);
		Assert.same(expected, context.log, null, null, null, pos);
		context.log = [];
	}
}
