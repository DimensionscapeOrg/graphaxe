package scenes;

import gx.display.TileMap;
import gx.display.TileMapLayer;
import gx.textures.TextureSmoothing;
import gx.textures.Tileset;
import scenes.TypicalScene.SceneWay;

/** Ground in three layers of tiles with water that moves, seen by a camera that goes over it, and a few things that stand between. **/
class GroundScene extends TypicalScene {
	static inline final TILE = 16;
	static inline final KINDS = 24;
	static inline final FRAMES = 4;

	final map:TileMap;
	final water:TileMapLayer;
	final waters:Array<{x:Int, y:Int, first:Int}> = [];

	public function new(way:SceneWay) {
		super(way, 11);
		var tiles = new Tileset();
		for (i in 0...KINDS + FRAMES) tiles.addTile(i, art.add('tile$i', TILE, TILE, i, i < 12 || i >= KINDS));
		map = new TileMap(TILE, TILE, 8, 8);
		map.renderMode = way.map;
		map.textureSmoothing = TextureSmoothing.NONE;
		var across = Std.int(width / TILE) + 14, down = Std.int(height / TILE) + 10;
		var ground = map.addLayer("ground", tiles);
		water = map.addLayer("water", tiles);
		var plants = map.addLayer("plants", tiles);
		for (layer in [ground, water, plants]) layer.beginEdit();
		for (y in 0...down) for (x in 0...across) {
			ground.setTile(x, y, lot.below(12), lot.below(4));
			if (lot.chance(5)) {
				var first = lot.below(FRAMES);
				waters.push({x: x, y: y, first: first});
				water.setTile(x, y, KINDS + first);
			}
			if (lot.chance(3)) plants.setTile(x, y, 12 + lot.below(KINDS - 12), 0, lot.chance(4) ? 0xC0FFC0 : 0xFFFFFF, lot.chance(6) ? 0.5 : 1);
		}
		for (layer in [ground, water, plants]) layer.endEdit();
		root.addChild(map);
		for (i in 0...many(6)) root.addChild(TypicalScene.image(art.add('rock$i', 14 + lot.below(20), 14 + lot.below(20), 40 + i), lot.below(width), lot.below(height)));
	}

	override public function step(n:Int):Void {
		map.x = -((n * 3) % 96);
		map.y = -(n % 48);
		// Every sixth step the water moves on: written out, as an animation goes by the clock
		if (n % 6 != 0) return;
		water.beginEdit();
		for (one in waters) water.setTile(one.x, one.y, KINDS + (one.first + Std.int(n / 6)) % FRAMES);
		water.endEdit();
	}
}
