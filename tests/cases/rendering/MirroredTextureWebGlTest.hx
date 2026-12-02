package cases.rendering;

import gx._internal.lime.rendering.GLRenderContext;
import gx.display.Animation;
import gx.display.DisplayObject;
import gx.display.Image;
import gx.display.MeshBatch;
import gx.display.TileFlags;
import gx.display.TileMap;
import gx.math.Rectangle;
import gx.rendering.Material;
import gx.rendering.Painter;
import gx.textures.RenderTexture;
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

	/** The inset a tile map keeps from a tile's edges is within the picture whichever way it lies, and on a page that was drawn. **/
	public function testAnInsetTile():Void {
		var sheet = PictureFixture.numbered(32, 32).texture(), page = new RenderTexture(null, 32, 32, true, true, 1), tiles = new Tileset();
		var map = new TileMap(8, 8, 4, 4), layer = map.addLayer("ground", tiles), region = new Rectangle(8, 4, 8, 8);
		@:privateAccess map._subTextureInset = 0.5;
		for (texture in [sheet, page]) for (turned in [false, true]) for (flipX in [false, true]) for (flipY in [false, true]) {
			var tile = Texture.fromTexture(texture, region, null, turned, flipX, flipY), corners = [];
			tiles.addTile(0, tile);
			layer.setTile(0, 0, 0);
			@:privateAccess {
				var chunk = layer.chunks[0];
				map.rebuildChunk(layer, chunk, 0, false);
				var vertices = chunk.packets[0].localVertices;
				for (i in 0...4) corners.push([vertices[i * 8 + 2] * 32, vertices[i * 8 + 3] * 32]);
			}
			// From the first corner to the third, by way of the one beside it
			var top = texture == page ? 32 - 4 : 4, bottom = texture == page ? 32 - 12 : 12, inwards = texture == page ? -0.5 : 0.5;
			var far = turned ? !flipY : flipX, low = turned ? flipX : flipY, said = '${texture == page ? "a drawn page" : "a sheet"}, $turned, $flipX, $flipY';
			Assert.floatEquals(far ? 15.5 : 8.5, corners[0][0], said);
			Assert.floatEquals(low ? bottom - inwards : top + inwards, corners[0][1], said);
			Assert.floatEquals(far ? 8.5 : 15.5, corners[2][0], said);
			Assert.floatEquals(low ? top + inwards : bottom - inwards, corners[2][1], said);
			Assert.floatEquals(corners[turned ? 0 : 2][0], corners[1][0], said);
			Assert.floatEquals(corners[turned ? 2 : 0][1], corners[1][1], said);
		}
		map.dispose();
		sheet.dispose();
		page.dispose();
	}

	/** A tile is turned and mirrored as a whole: on its side on its page, trimmed of its clear edge or both, it is what its whole picture is. */
	public function testATileHoweverItLiesOnItsPage():Void {
		var canvas = js.Browser.document.createCanvasElement();
		canvas.width = canvas.height = 8;
		var native:Dynamic = canvas.getContext("webgl2");
		if (native == null) {
			Assert.pass();
			return;
		}
		var previous = GL.context;
		GL.context = cast native;
		var context = new GLRenderContext(), painter = new Painter(), tiles = new Tileset(), map = new TileMap(6, 6, 4, 4), layer = map.addLayer("ground", tiles);
		map.textureSmoothing = TextureSmoothing.NONE;
		// The art is two by four in a picture of six by six
		var picture = PictureFixture.numbered(6, 6, new Rectangle(1, 0, 2, 4)), art = picture.cut(1, 0, 2, 4), side = new PictureFixture(4, 2);
		for (y in 0...4) for (x in 0...2) side.set(3 - y, x, art.get(x, y));
		var sheet = PictureFixture.numbered(16, 16, null, 3).paste(art, 2, 3).paste(side, 7, 9).texture();
		for (turned in [false, true]) for (mirrorX in [false, true]) for (mirrorY in [false, true]) {
			var frame = new Rectangle(-(mirrorX ? 3 : 1), -(mirrorY ? 2 : 0), 6, 6);
			tiles.addTile(0, Texture.fromTexture(sheet, turned ? new Rectangle(7, 9, 4, 2) : new Rectangle(2, 3, 2, 4), frame, turned, mirrorX, mirrorY));
			for (turn in [TileFlags.NONE, TileFlags.ROTATE_90, TileFlags.ROTATE_180, TileFlags.ROTATE_270]) for (flipX in [false, true]) for (flipY in [false, true]) {
				var from = picture.mirrored(mirrorX, mirrorY), whole = new PictureFixture(6, 6);
				for (y in 0...6) for (x in 0...6) whole.set(x, y, switch (turn) {
					case TileFlags.ROTATE_90: from.get(y, 5 - x);
					case TileFlags.ROTATE_180: from.get(5 - x, 5 - y);
					case TileFlags.ROTATE_270: from.get(5 - y, x);
					default: from.get(x, y);
				});
				var loose = whole.mirrored(flipX, flipY).texture(), image = sharp(new Image(loose));
				layer.setTile(0, 0, 0, turn | (flipX ? TileFlags.FLIP_X : 0) | (flipY ? TileFlags.FLIP_Y : 0));
				Assert.equals(PictureFixture.drawn(painter, context, image, 8, 8), PictureFixture.drawn(painter, context, map, 8, 8),
					'on its side $turned, mirrored there $mirrorX $mirrorY, turned $turn, mirrored $flipX $flipY');
				loose.dispose();
			}
		}
		Assert.equals(GL.NO_ERROR, GL.getError());
		map.dispose();
		sheet.dispose();
		context.dispose();
		GL.context = previous;
	}
	#end
}
