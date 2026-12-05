package scenes;

import gx.display.Image;
import gx.display.Sprite;
import gx.display.TileMapRenderMode;
import gx.runtime.GraphaxeRuntime;
import gx.textures.Texture;
import gx.textures.TextureBatchMode;
import gx.textures.TextureSmoothing;
import support.Lot;

/**
 * Something a game draws every frame. It goes by the number of the step and by lot, never by the clock, so that it is
 * the same pictures whatever draws it and however often. Tests look at a few small ones, the benchmark at large ones.
 * Only what both an old and a new checkout have may be used here.
 */
class TypicalScene {
	public final root = new Sprite();
	public final art:SceneArt;

	final way:SceneWay;
	final width:Int;
	final height:Int;
	final lot:Lot;

	function new(way:SceneWay, seed:Int) {
		this.way = way;
		width = way.width;
		height = way.height;
		lot = new Lot(seed);
		art = new SceneArt(way.mode, way.page, way.runtime);
	}

	/** Everything moves on by one. The first is step 0. **/
	public function step(n:Int):Void {}

	public function dispose():Void {
		root.dispose();
		art.dispose();
	}

	/** So many for a screen of this size, where a small one of 192 by 128 has `few`. **/
	function many(few:Int):Int return Math.ceil(few * width * height / (192 * 128));

	/** What is drawn pixel by pixel, or smoothly. **/
	static function image(texture:Texture, x:Float, y:Float, smooth:Bool = false):Image {
		var made = new Image(texture);
		made.textureSmoothing = smooth ? TextureSmoothing.BILINEAR : TextureSmoothing.NONE;
		made.x = x;
		made.y = y;
		return made;
	}
}

typedef SceneWay = {
	final width:Int;
	final height:Int;
	final runtime:GraphaxeRuntime;
	/** Null for no tree at all. **/
	final mode:Null<TextureBatchMode>;
	final page:Int;
	final map:TileMapRenderMode;
}
