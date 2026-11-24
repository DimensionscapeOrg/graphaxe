package cases.rendering;

import gx._internal.lime.rendering.GLRenderContext;
import gx.display.Animation;
import gx.display.DisplayObject;
import gx.display.Image;
import gx.display.MeshBatch;
import gx.display.TileMap;
import gx.math.Rectangle;
import gx.rendering.Material;
import gx.rendering.Painter;
import gx.textures.Texture;
import gx.textures.TextureSmoothing;
import gx.textures.Tileset;
import lime.graphics.opengl.GL;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/**
	A mirrored texture draws what a loose picture of the mirror image draws, whatever draws it, whole or cropped out of a
	sheet with a frame (`Texture.flipX`, `flipY`).
**/
@:access(lime.graphics.opengl.GL)
class MirroredTextureWebGlTest extends Test {
	#if (js && html5)
	static inline final W = 10;
	static inline final H = 8;

	public function testEveryDrawOfAMirroredTextureMatchesTheMirroredPicture():Void {
		var canvas = js.Browser.document.createCanvasElement();
		canvas.width = canvas.height = 48;
		var native:Dynamic = canvas.getContext("webgl2");
		if (native == null) {
			Assert.pass();
			return;
		}
		var previous = GL.context;
		GL.context = cast native;
		var context = new GLRenderContext(), painter = new Painter();
		try {
			// Art that touches no edge, so cropping changes it, and is the same nowhere, so mirroring does
			var art = new Rectangle(2, 1, 5, 6), picture = PictureFixture.numbered(W, H, art);
			var cropped = picture.cut(2, 1, 5, 6), sheet = PictureFixture.numbered(32, 32, null, 3).paste(cropped, 9, 13).texture();
			var whole = picture.texture();
			for (flipX in [false, true]) for (flipY in [false, true]) {
				var loose = picture.mirrored(flipX, flipY).texture();
				var view = Texture.fromTexture(whole, null, null, false, flipX, flipY);
				// The frame is the mirrored picture's: where its own art is, which mirroring moves
				var frame = new Rectangle(-(flipX ? W - 7 : 2), -(flipY ? H - 7 : 1), W, H);
				var crop = Texture.fromTexture(sheet, new Rectangle(9, 13, 5, 6), frame, false, flipX, flipY);
				Assert.equals(W * 1.0, crop.width);
				Assert.equals(H * 1.0, crop.height);
				for (name => draw in drawers()) {
					var expected = PictureFixture.drawn(painter, context, draw(loose), 48, 48);
					Assert.isTrue(expected.indexOf("28") >= 0, '$name drew nothing');
					Assert.equals(expected, PictureFixture.drawn(painter, context, draw(view), 48, 48), '$name, whole, flipX $flipX, flipY $flipY');
					Assert.equals(expected, PictureFixture.drawn(painter, context, draw(crop), 48, 48), '$name, cropped, flipX $flipX, flipY $flipY');
				}
				loose.dispose();
			}
			Assert.equals(GL.NO_ERROR, GL.getError());
			sheet.dispose();
			whole.dispose();
		} catch (error:Dynamic) {
			context.dispose();
			GL.context = previous;
			throw error;
		}
		context.dispose();
		GL.context = previous;
	}

	static function drawers():Map<String, Texture->DisplayObject> {
		return [
			"Image" => t -> placed(sharp(new Image(t)), 3, 4, 3),
			"Animation" => t -> placed(sharp(new Animation([t])), 3, 4, 3),
			"MeshBatch" => t -> {
				var batch = new MeshBatch(), material = new Material(t);
				material.textureSmoothing = TextureSmoothing.NONE;
				batch.addTexturedQuad(material, 5, 6, 2, 3);
				batch;
			},
			"TileMap" => t -> {
				var tiles = new Tileset();
				tiles.addTile(1, t);
				var map = new TileMap(W, H, 4, 4);
				map.textureSmoothing = TextureSmoothing.NONE;
				map.addLayer("ground", tiles).setTile(1, 2, 1);
				placed(map, 1, 1, 2);
			}
		];
	}

	static function sharp<T:Image>(image:T):T {
		image.textureSmoothing = TextureSmoothing.NONE;
		return image;
	}

	static function placed(node:DisplayObject, x:Float, y:Float, scale:Float):DisplayObject {
		node.x = x;
		node.y = y;
		node.scaleX = node.scaleY = scale;
		return node;
	}

	/** The inset a tile map keeps from a tile's edges is on the same sides of the picture when it is mirrored. **/
	public function testAnInsetTileIsMirrored():Void {
		var sheet = PictureFixture.numbered(32, 32).texture();
		var tile = Texture.fromTexture(sheet, new Rectangle(8, 4, 8, 8)), mirrored = Texture.fromTexture(tile, null, null, false, true, true);
		var map = new TileMap(8, 8, 4, 4);
		@:privateAccess {
			map._subTextureInset = 0.5;
			Assert.floatEquals(8.5 / 32, map.resolveTextureU1(tile));
			Assert.floatEquals(15.5 / 32, map.resolveTextureU2(tile));
			Assert.floatEquals(15.5 / 32, map.resolveTextureU1(mirrored));
			Assert.floatEquals(8.5 / 32, map.resolveTextureU2(mirrored));
			Assert.floatEquals(4.5 / 32, map.resolveTextureV1(tile));
			Assert.floatEquals(11.5 / 32, map.resolveTextureV1(mirrored));
			Assert.floatEquals(4.5 / 32, map.resolveTextureV2(mirrored));
		}
		map.dispose();
		sheet.dispose();
	}
	#end
}
