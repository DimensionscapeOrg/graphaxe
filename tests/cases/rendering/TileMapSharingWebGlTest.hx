package cases.rendering;

import gx._internal.lime.rendering.GLRenderContext;
import gx.display.Sprite;
import gx.display.TileMap;
import gx.display.TileMapRenderMode;
import gx.rendering.Painter;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.Tileset;
import lime.graphics.opengl.GL;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** A tile map looks the same whether or not it shares draws. */
@:access(lime.graphics.opengl.GL)
class TileMapSharingWebGlTest extends Test {
	#if (js && html5)
	static inline final SIZE = 48;

	var previous:lime.graphics.WebGLRenderContext;
	var context:Null<GLRenderContext>;
	var painter:Painter;
	var pictures:Array<Texture>;
	var seed = 1;

	public function setup():Void {
		previous = GL.context;
		context = null;
		pictures = [];
		var canvas = js.Browser.document.createCanvasElement();
		canvas.width = canvas.height = SIZE;
		var native:Dynamic = canvas.getContext("webgl2");
		if (native == null) return;
		GL.context = cast native;
		context = new GLRenderContext();
		painter = new Painter();
		pictures = [for (i in 0...4) PictureFixture.numbered(4, 4, null, i + 1).texture()];
	}

	public function teardown():Void {
		for (picture in pictures) picture.dispose();
		if (context != null) context.dispose();
		GL.context = previous;
	}

	/** A chunk of more tiles than a draw holds takes several, and every one of its tiles is there, the last too. */
	public function testAChunkOfMoreTilesThanADrawHolds():Void {
		if (!drawable()) return;
		var family = new TextureArrayFamily("large");
		for (i in 0...2) family.addTexture(pictures[2 + i], i);
		for (size in [[128, 128, 2], [127, 129, 1], [200, 170, 3]]) for (first in [0, 2]) {
			function made(chunkWidth:Int, chunkHeight:Int, mode:TileMapRenderMode):Sprite {
				var tiles = new Tileset(), map = new TileMap(1, 1, chunkWidth, chunkHeight), scene = new Sprite();
				tiles.addTile(0, pictures[first]);
				// The last tile is of a picture that the first draw may have no room for
				tiles.addTile(1, pictures[first + 1]);
				var layer = map.addLayer("layer", tiles);
				seed = 5;
				for (y in 0...size[1]) for (x in 0...size[0]) layer.setTile(x, y, x == size[0] - 1 && y == size[1] - 1 ? 1 : 0, 0, 0x404040 + below(0xBFBFBF));
				// Its lower right corner fills the screen
				map.x = SIZE - size[0];
				map.y = SIZE - size[1];
				map.renderMode = mode;
				scene.addChild(map);
				return scene;
			}
			var small = made(16, 16, TileMapRenderMode.DIRECT), expected = PictureFixture.drawn(painter, context, small, SIZE, SIZE);
			small.dispose();
			for (mode in [TileMapRenderMode.SHARED, TileMapRenderMode.DIRECT]) {
				var large = made(size[0], size[1], mode);
				Assert.equals(expected, PictureFixture.drawn(painter, context, large, SIZE, SIZE), '$size, from $first, $mode');
				if (mode == TileMapRenderMode.SHARED) Assert.equals(size[2], painter.stats.drawCalls, '$size, from $first');
				large.dispose();
			}
		}
		Assert.equals(GL.NO_ERROR, GL.getError());
		family.dispose();
	}

	function drawable():Bool {
		if (context == null) Assert.pass();
		return context != null;
	}

	inline function below(n:Int):Int {
		seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
		return (seed >> 8) % n;
	}
	#end
}
