import gx.tools.build.internal.PngPicture;
import sys.FileSystem;
import sys.io.File;

/**
	Draws the sample's art: two dozen creatures, each a folder of sixteen pictures, four steps of a walk in each of four
	directions. As in most games' art, each picture is mostly empty, steps repeat, and walking right is walking left
	mirrored.

	Run it in the sample's folder: haxe -cp ../../src -cp tools --run MakeArt
**/
class MakeArt {
	static inline final SIZE = 32;
	static inline final CREATURES = 24;

	static function main():Void {
		for (i in 0...CREATURES) {
			var folder = "art/creature-" + (i < 9 ? "0" : "") + (i + 1);
			FileSystem.createDirectory(folder);
			for (direction in ["down", "up", "left"]) for (step in 1...5) {
				var picture = draw(i, direction, step);
				File.saveBytes('$folder/$direction-$step.png', picture.encode());
				if (direction == "left") File.saveBytes('$folder/right-$step.png', mirrored(picture).encode());
			}
		}
	}

	static function draw(creature:Int, direction:String, step:Int):PngPicture {
		var picture = new PngPicture(SIZE, SIZE);
		var hue = creature / CREATURES, body = colour(hue, 0.55, 0.85), dark = colour(hue, 0.6, 0.55), light = colour(hue, 0.35, 1);
		var wide = 4 + creature % 4, tall = 4 + Std.int(creature / 4) % 3, foot = 29;
		// Steps 1 and 3 stand; 2 and 4 each lift a foot
		var lifted = step == 2 ? -1 : step == 4 ? 1 : 0;
		var side = direction == "left";
		for (leg in [-1, 1]) {
			var reach = side ? lifted * leg * 2 : 0, up = !side && lifted == leg ? 2 : 0;
			box(picture, 16 + leg * (side ? 2 : 3) + reach - 1, foot - 4, 2, 4 - up, dark);
		}
		var waist = foot - 4 - tall, bob = lifted != 0 ? 1 : 0;
		blob(picture, 16, waist - bob + 1, wide, tall, dark);
		blob(picture, 16, waist - bob, wide, tall - 1, body);
		var head = waist - tall - 2 - bob, size = 3 + creature % 2;
		// Something on its head
		switch (creature % 5) {
			case 1:
				for (ear in [-1, 1]) box(picture, 16 + ear * (size - 1) - 1, head - size - 3, 2, 4, dark);
			case 2: box(picture, 15, head - size - 4, 2, 5, light);
			case 3: box(picture, 16 - size, head - size, size * 2, 2, light);
			case 4: blob(picture, 16, head - size, 2, 2, light);
			case _:
		}
		blob(picture, 16, head, size, size, body);
		if (direction == "down") for (eye in [-1, 1]) box(picture, 16 + eye * 2 - 1, head - 1, 1, 2, 0xFF201010);
		if (side) box(picture, 16 - size + 1, head - 1, 1, 2, 0xFF201010);
		return picture;
	}

	static function mirrored(picture:PngPicture):PngPicture {
		var result = new PngPicture(SIZE, SIZE);
		for (y in 0...SIZE) for (x in 0...SIZE) result.pixels.setInt32((y * SIZE + x) * 4, picture.pixels.getInt32((y * SIZE + SIZE - 1 - x) * 4));
		return result;
	}

	static function blob(picture:PngPicture, x:Int, y:Int, w:Int, h:Int, colour:Int):Void {
		for (row in -h...h) for (column in -w...w) {
			var dx = (column + 0.5) / w, dy = (row + 0.5) / h;
			if (dx * dx + dy * dy <= 1) box(picture, x + column, y + row, 1, 1, colour);
		}
	}

	static function box(picture:PngPicture, x:Int, y:Int, w:Int, h:Int, colour:Int):Void {
		for (row in y...y + h) for (column in x...x + w)
			if (row >= 0 && row < SIZE && column >= 0 && column < SIZE) picture.pixels.setInt32((row * SIZE + column) * 4, colour);
	}

	static function colour(hue:Float, saturation:Float, value:Float):Int {
		var part = channel -> {
			var k = (channel + hue * 6) % 6, dip = Math.max(0, Math.min(Math.min(k, 4 - k), 1));
			return Std.int((value - value * saturation * dip) * 255);
		};
		return 0xFF000000 | (part(1) << 16) | (part(3) << 8) | part(5);
	}
}
