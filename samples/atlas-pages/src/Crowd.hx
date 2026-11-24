import gx.assets.AssetManager;
import gx.assets.AssetRef;
import gx.display.Image;
import gx.display.Sprite;
import gx.textures.Texture;
import gx.textures.TextureSmoothing;
import gx.textures.TextureTree;

/** A crowd of creatures, each walking through its own pictures. **/
class Crowd extends Sprite {
	static inline final CREATURES = 24;
	static inline final SIZE = 900;
	static final DIRECTIONS = ["down", "up", "left", "right"];

	final walkers:Array<Walker> = [];
	var time:Float = 0;

	/** The crowd drawn from the pictures under `root`, or from `tree`, into which they are packed. **/
	public function new(assets:AssetManager, root:String, ?tree:TextureTree) {
		super();
		interactive = false;
		var walks = new Map<String, Array<Texture>>();
		for (creature in 1...CREATURES + 1) for (direction in DIRECTIONS) {
			var name = "creature-" + (creature < 10 ? "0" : "") + creature + "/" + direction;
			walks.set(name, [for (step in 1...5) {
				var ref:AssetRef<Texture> = cast assets.resolve('$root/$name-$step');
				var picture = assets.get(ref);
				tree != null ? tree.addTexture('$name-$step', picture) : picture;
			}]);
		}
		// Placed the same way every time, and drawn from the back of the crowd to the front
		var seed = 5, next = limit -> {
			seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
			return (seed >> 8) % limit;
		};
		for (i in 0...SIZE) {
			var creature = 1 + next(CREATURES);
			var walker = new Walker([for (direction in DIRECTIONS) walks.get("creature-" + (creature < 10 ? "0" : "") + creature + "/" + direction)], next(4),
				next(1000) / 250);
			walker.x = next(1280) - 32;
			walker.y = 60 + 600 * i / SIZE;
			walkers.push(walker);
			addChild(walker);
		}
	}

	public function advance(seconds:Float):Void {
		time += seconds;
		for (walker in walkers) walker.advance(time, seconds);
	}
}

private class Walker extends Image {
	final walks:Array<Array<Texture>>;
	final start:Float;
	var direction:Int;

	public function new(walks:Array<Array<Texture>>, direction:Int, start:Float) {
		super(walks[direction][0]);
		this.walks = walks;
		this.direction = direction;
		this.start = start;
		textureSmoothing = TextureSmoothing.NONE;
		scaleX = scaleY = 2;
	}

	public function advance(time:Float, seconds:Float):Void {
		// Those going sideways cross the screen and turn round; the rest mark time
		if (direction > 1) {
			x += (direction == 2 ? -40 : 40) * seconds;
			if (x < -48) direction = 3;
			else if (x > 1264) direction = 2;
		}
		texture = walks[direction][Std.int((time + start) * 6) % 4];
	}
}
