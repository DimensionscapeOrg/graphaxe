package scenes;

import gx.textures.Texture;
import gx.textures.TextureBatchMode;
import gx.textures.TextureTree;
import gx.textures.TextureTreeOptions;
import gx.runtime.GraphaxeRuntime;
import support.Lot;
import support.PictureFixture;

/** Where a scene gets its pictures: each a texture of its own, or on the pages of a tree. **/
class SceneArt {
	public final tree:Null<TextureTree>;

	final singles = new Map<String, Texture>();

	/** `mode` null is no tree. **/
	public function new(mode:Null<TextureBatchMode>, page:Int, runtime:GraphaxeRuntime)
		tree = mode == null ? null : new TextureTree(null, new TextureTreeOptions(page, page, 2, 1, null, CPU, mode), runtime);

	public function has(id:String):Bool return tree != null ? tree.hasTexture(id) : singles.exists(id);

	public function get(id:String):Texture return tree != null ? tree.getTexture(id) : singles[id];

	/** A shape on a clear ground, in shades by which every pixel can be told from its neighbors. **/
	public function add(id:String, width:Int, height:Int, seed:Int, solid:Bool = false):Texture {
		var picture = drawn(width, height, seed, solid);
		if (tree != null) return tree.addPixels(id, width, height, picture.pixels, false);
		var made = picture.texture();
		singles[id] = made;
		return made;
	}

	public function remove(id:String):Void {
		if (tree != null) tree.evict(id);
		else if (singles.exists(id)) {
			singles[id].dispose();
			singles.remove(id);
		}
	}

	/** What a game does once a frame. **/
	public function tidy():Void Tidy.a(tree);

	public function dispose():Void {
		if (tree != null) tree.dispose();
		for (one in singles) one.dispose();
		singles.clear();
	}

	static function drawn(width:Int, height:Int, seed:Int, solid:Bool):PictureFixture {
		var made = new PictureFixture(width, height), lot = new Lot(seed * 7919 + 1), base = [lot.below(160), lot.below(160), lot.below(160)];
		for (y in 0...height) for (x in 0...width) {
			var dx = (x + 0.5) / width * 2 - 1, dy = (y + 0.5) / height * 2 - 1;
			if (!solid && dx * dx + dy * dy > 1) continue;
			var shade = (x * 7 + y * 13 + seed * 5) % 64;
			// As stored: red first
			made.set(x, y, 0xFF000000 | (base[2] + shade << 16) | (base[1] + shade << 8) | (base[0] + shade));
		}
		return made;
	}
}
