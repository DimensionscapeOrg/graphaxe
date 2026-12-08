package cases.textures;

import gx.events.Event;
import gx.math.Rectangle;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureAtlas;
import gx.textures.TextureBook;
import gx.textures.TextureBookOptions;
import gx.textures.TextureData;
import gx.textures.TextureStream;
import gx.textures.TextureStreamOptions;
import gx.textures.TextureTree;
import gx.textures.TextureTreeOptions;
import gx.textures.Tileset;
import gx.textures.TilesetChange;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** Where a set of tiles gets its pictures from, and what it tells when they change. */
class TilesetTest extends Test {
	/** Of a picture cut into tiles, as many as fit are made, each from its own place, row by row. */
	public function testAPictureIsCutIntoTiles():Void {
		for (margin in [0, 1, 3]) for (spacing in [0, 1, 2]) for (size in [[4, 4], [5, 3], [31, 23], [16, 12]]) {
			var picture = PictureFixture.numbered(31, 23).texture(), columns = fitting(31, size[0], margin, spacing), rows = fitting(23, size[1], margin, spacing);
			if (columns == 0 || rows == 0) {
				Assert.raises(() -> Tileset.fromTextureGrid(picture, size[0], size[1], margin, spacing), gx.errors.ArgumentError);
				continue;
			}
			var tiles = Tileset.fromTextureGrid(picture, size[0], size[1], margin, spacing), name = '$size, $margin round, $spacing between';
			Assert.equals(columns * rows, tiles.numTiles, name);
			Assert.isTrue(tiles.isGridBacked);
			Assert.same([columns, rows, size[0], size[1]], [tiles.gridColumns, tiles.gridRows, tiles.gridTileWidth, tiles.gridTileHeight], name);
			for (row in 0...rows) for (column in 0...columns) {
				var id = tiles.getGridId(column, row);
				Assert.equals(row * columns + column, id);
				place(tiles.getTexture(id), picture, margin + column * (size[0] + spacing), margin + row * (size[1] + spacing), size[0], size[1]);
			}
			for (out in [[-1, 0], [columns, 0], [0, -1], [0, rows]]) Assert.raises(() -> tiles.getGridId(out[0], out[1]), gx.errors.LookupError);
			var first = tiles.getTexture(0);
			tiles.dispose();
			// Its own cuts go, the picture they were cut from stays
			Assert.isNull(first.data);
			Assert.notNull(picture.data);
			Assert.equals(0, tiles.numTiles);
			Assert.isFalse(tiles.isGridBacked);
			picture.dispose();
		}
	}

	/** What can't be cut is refused. */
	public function testWhatCannotBeCut():Void {
		var picture = PictureFixture.numbered(8, 8).texture();
		for (wrong in ([
			() -> {Tileset.fromTextureGrid(null, 4, 4);}, () -> {Tileset.fromTextureGrid(picture, 0, 4);}, () -> {Tileset.fromTextureGrid(picture, 4, 0);}, () -> {Tileset.fromTextureGrid(picture, 4, 4, -1);},
			() -> {Tileset.fromTextureGrid(picture, 4, 4, 0, -1);}, () -> {Tileset.fromTextureGrid(picture, 9, 4);}, () -> {Tileset.fromTextureGrid(picture, 4, 9);}, () -> {Tileset.fromTextureGrid(picture, 1, 1, 4);},
			() -> {Tileset.fromTextureAtlas(null);}, () -> new Tileset().addTile(-1, picture), () -> new Tileset().addTile(0, null), () -> new Tileset().addAnimation(-1, [0], 1), () -> new Tileset().addAnimation(0, [], 1),
			() -> new Tileset().addAnimation(0, null, 1), () -> new Tileset().addAnimation(0, [1], 0), () -> {new Tileset().setGridLayout(0, 1, 1, 1);}, () -> {new Tileset().setGridLayout(1, 0, 1, 1);},
			() -> {new Tileset().setGridLayout(1, 1, 0, 1);}, () -> {new Tileset().setGridLayout(1, 1, 1, 0);}, () -> {new Tileset().assignArrayFamily(null);}
		] : Array<Void->Void>)) Assert.raises(wrong, gx.errors.ArgumentError);
		Assert.raises(() -> new Tileset().getGridId(0, 0), gx.errors.StateError);
		Assert.raises(() -> new Tileset().assignArrayFamily(new TextureArrayFamily("none")), gx.errors.StateError);
		picture.dispose();
	}

	/** From a sheet come all its pictures, or those that are named, in that order. They stay the sheet's. */
	public function testFromASheet():Void {
		var picture = PictureFixture.numbered(16, 16).texture(), sheet = new TextureAtlas(picture);
		for (i in 0...4) sheet.addRegion('part$i', new Rectangle(i * 4, 0, 4, 5));
		var all = Tileset.fromTextureAtlas(sheet), some = Tileset.fromTextureAtlas(sheet, ["part2", "none", "part0"]);
		Assert.equals(4, all.numTiles);
		var names = sheet.getNames(), shared = all.getTexture(3);
		for (i in 0...4) place(all.getTexture(i), picture, sheet.getRegion(names[i]).x, 0, 4, 5);
		Assert.equals(2, some.numTiles);
		place(some.getTexture(0), picture, 8, 0, 4, 5);
		place(some.getTexture(1), picture, 0, 0, 4, 5);
		Assert.isFalse(some.isGridBacked);
		for (id in [-1, 2]) Assert.isNull(some.getTexture(id));
		some.dispose();
		all.dispose();
		Assert.isTrue(shared.data == picture.data);
		sheet.dispose();
	}

	/** Tiles named from a book, a tree or a stream are there as soon as those have them, and gone when they go. */
	public function testTilesFollowTheirSource():Void {
		for (first in [0, 3]) for (source in sources()) {
			var tiles = new Tileset(), heard = listen(tiles);
			source.add("b");
			Assert.equals(tiles, source.bind(tiles, ["a", "b", "c"], first));
			Assert.equals(first + 3, tiles.numTiles, source.name);
			if (first > 0) for (id in 0...first) Assert.isNull(tiles.getTexture(id));
			follows(tiles, source, ["a", "b", "c"], first, "bound");
			Assert.same([[first, 3, 1]], heard.splice(0, heard.length), '${source.name}, bound');
			var content = tiles.contentRevision, layout = tiles.layoutRevision;
			source.add("c");
			follows(tiles, source, ["a", "b", "c"], first, "one more");
			told(heard, first + 2, 1, '${source.name}, one more');
			Assert.isTrue(tiles.contentRevision > content);
			Assert.equals(layout, tiles.layoutRevision);
			// What isn't a tile here is nothing to tell
			heard.resize(0);
			content = tiles.contentRevision;
			source.add("d");
			Assert.equals(0, heard.length, '${source.name}, another');
			Assert.equals(content, tiles.contentRevision);
			source.remove("b");
			follows(tiles, source, ["a", "b", "c"], first, "one less");
			Assert.isNull(tiles.getTexture(first + 1));
			told(heard, first + 1, 1, '${source.name}, one less');
			// A tile of one's own in the middle, and the source isn't followed any more
			var own = PictureFixture.numbered(4, 4).texture(), kept = tiles.getTexture(first + 2);
			heard.resize(0);
			layout = tiles.layoutRevision;
			tiles.addTile(first + 1, own);
			Assert.isTrue(tiles.layoutRevision > layout);
			Assert.same([[first, 3, 1]], heard.splice(0, heard.length), '${source.name}, one of its own');
			source.add("a");
			source.add("b");
			Assert.isNull(tiles.getTexture(first));
			Assert.equals(own, tiles.getTexture(first + 1));
			Assert.equals(kept, tiles.getTexture(first + 2));
			Assert.equals(0, heard.length);
			tiles.dispose();
			// They weren't the tiles' to throw away
			Assert.notNull(source.get("c").data);
			Assert.notNull(own.data);
			own.dispose();
			source.dispose();
		}
	}

	/** Several sources each have their own tiles. One that is bound over some of another's puts that one out. */
	public function testSourcesSideBySide():Void {
		for (gap in [2, 1, 3]) {
			var tiles = new Tileset(), all = sources(), one = all[0], other = all[1];
			one.bind(tiles, ["a", "b"], 0);
			other.bind(tiles, ["a", "b"], gap);
			for (source in [one, other]) for (name in ["a", "b"]) source.add(name);
			follows(tiles, other, ["a", "b"], gap, 'from $gap');
			if (gap >= 2) follows(tiles, one, ["a", "b"], 0, 'before $gap');
			else Assert.isNull(tiles.getTexture(0));
			Assert.equals(gap + 2, tiles.numTiles);
			// Just before and just behind they don't touch
			var own = PictureFixture.numbered(4, 4).texture();
			tiles.addTile(gap + 2, own);
			other.remove("a");
			Assert.isNull(tiles.getTexture(gap));
			tiles.dispose();
			own.dispose();
			for (source in all) source.dispose();
		}
	}

	/** A page can be cut before it is there. */
	public function testAPageIsCutIntoTiles():Void {
		for (kind in 0...3) for (first in [0, 5]) for (early in [true, false]) {
			var name = 'kind $kind, from $first, before it is there $early', picture = PictureFixture.numbered(32, 32).texture();
			var book = new TextureBook(null, new TextureBookOptions(32, 32)), tree = new TextureTree(null, new TextureTreeOptions(32, 32, 1, 1, null, CPU, STANDARD, HYBRID)), stream = new TextureStream(null, new TextureStreamOptions(0, 0, MANUAL));
			var page:Texture = null;
			function come():Void page = switch (kind) {
				case 0: book.addTexturePage("page", picture).texture;
				case 1: tree.addTexturePage("page", picture).texture;
				case _: {
					stream.addTexture("page", picture);
					stream.request("page");
				}
			}
			if (!early) come();
			var tiles = switch (kind) {
				case 0: Tileset.fromTextureBookPageGrid(book, "page", 6, 8, 1, 2, first);
				case 1: Tileset.fromTextureTreePageGrid(tree, "page", 6, 8, 1, 2, first);
				case _: Tileset.fromTextureStreamPageGrid(stream, "page", 6, 8, 1, 2, first, early ? 32 : 0, early ? 32 : 0);
			}
			Assert.equals(first + 12, tiles.numTiles, name);
			Assert.equals(kind == 2, tiles.hasStreamingBindings, name);
			Assert.equals(first == 0, tiles.isGridBacked, name);
			if (first == 0) Assert.same([4, 3, 6, 8], [tiles.gridColumns, tiles.gridRows, tiles.gridTileWidth, tiles.gridTileHeight], name);
			var heard = listen(tiles);
			if (early) {
				for (id in 0...first + 12) Assert.isNull(tiles.getTexture(id), name);
				come();
				Assert.isTrue(heard.length > 0, name);
				for (change in heard) Assert.same([first, 12, 0], change, name);
			}
			for (row in 0...3) for (column in 0...4) place(tiles.getTexture(first + row * 4 + column), page, 1 + column * 8, 1 + row * 10, 6, 8);
			for (id in 0...first) Assert.isNull(tiles.getTexture(id));
			heard.resize(0);
			switch (kind) {
				case 0: book.removePage("page");
				case 1: tree.removePage("page");
				case _: stream.remove("page");
			}
			for (id in 0...first + 12) Assert.isNull(tiles.getTexture(id), '$name, gone');
			Assert.isTrue(heard.length > 0, name);
			for (change in heard) Assert.same([first, 12, 0], change, name);
			tiles.dispose();
			Assert.isFalse(tiles.hasStreamingBindings);
			for (one in ([book, tree, stream] : Array<Dynamic>)) one.dispose();
			picture.dispose();
		}
	}

	/** Without a source, a name or room for a tile, nothing can be bound. */
	public function testWhatCannotBeBound():Void {
		var book = new TextureBook(null, new TextureBookOptions(32, 32)), tree = new TextureTree(null, new TextureTreeOptions(32, 32)), stream = new TextureStream(), tiles = new Tileset();
		for (wrong in ([
			() -> {tiles.bindTextureBookEntries(null, ["a"]);}, () -> {tiles.bindTextureBookEntries(book, null);}, () -> {tiles.bindTextureBookEntries(book, []);}, () -> {tiles.bindTextureBookEntries(book, ["a"], -1);},
			() -> {tiles.bindTextureTreeEntries(null, ["a"]);}, () -> {tiles.bindTextureTreeEntries(tree, null);}, () -> {tiles.bindTextureTreeEntries(tree, []);}, () -> {tiles.bindTextureTreeEntries(tree, ["a"], -1);},
			() -> {tiles.bindTextureBookPageGrid(null, "a", 4, 4);}, () -> {tiles.bindTextureBookPageGrid(book, null, 4, 4);}, () -> {tiles.bindTextureBookPageGrid(book, "", 4, 4);},
			() -> {tiles.bindTextureBookPageGrid(book, "a", 4, 4, 0, 0, -1);}, () -> {tiles.bindTextureBookPageGrid(book, "a", 33, 4);},
			() -> {tiles.bindTextureTreePageGrid(null, "a", 4, 4);}, () -> {tiles.bindTextureTreePageGrid(tree, null, 4, 4);}, () -> {tiles.bindTextureTreePageGrid(tree, "", 4, 4);},
			() -> {tiles.bindTextureTreePageGrid(tree, "a", 4, 4, 0, 0, -1);}, () -> {tiles.bindTextureTreePageGrid(tree, "a", 4, 33);},
			() -> {tiles.bindTextureStreamPageGrid(null, "a", 4, 4, 0, 0, 0, 32, 32);}, () -> {tiles.bindTextureStreamPageGrid(stream, null, 4, 4, 0, 0, 0, 32, 32);}, () -> {tiles.bindTextureStreamPageGrid(stream, "", 4, 4, 0, 0, 0, 32, 32);},
			() -> {tiles.bindTextureStreamPageGrid(stream, "a", 4, 4, 0, 0, -1, 32, 32);}, () -> {tiles.bindTextureStreamPageGrid(stream, "a", 4, 4);}, () -> {tiles.bindTextureStreamPageGrid(stream, "a", 4, 4, 0, 0, 0, 32);}
		] : Array<Void->Void>)) Assert.raises(wrong, gx.errors.ArgumentError);
		Assert.equals(0, tiles.numTiles);
		for (one in ([book, tree, stream] : Array<Dynamic>)) one.dispose();
	}

	/** Tiles of one's own: a new one, the same again, another in its place, and one far off. */
	public function testTilesOfOnesOwn():Void {
		var tiles = new Tileset(), heard = listen(tiles), one = PictureFixture.numbered(4, 4).texture(), two = PictureFixture.numbered(4, 4, 2).texture();
		tiles.addTile(0, one);
		tiles.addTile(0, one);
		Assert.same([[0, 1, 1]], heard.splice(0, heard.length));
		tiles.addTile(0, two);
		Assert.same([[0, 1, 0]], heard.splice(0, heard.length));
		tiles.addTile(4, one);
		Assert.same([[4, 1, 1]], heard.splice(0, heard.length));
		Assert.equals(5, tiles.numTiles);
		Assert.same([two, null, null, null, one].map(texture -> texture == null), [for (id in 0...5) tiles.getTexture(id) == null]);
		Assert.equals(3, tiles.contentRevision);
		Assert.equals(2, tiles.layoutRevision);
		tiles.addAnimation(4, [0, 4], 2);
		Assert.same([[4, 1, 0]], heard.splice(0, heard.length));
		Assert.equals(tiles, tiles.setGridLayout(5, 1, 4, 4));
		Assert.same([[0, 0, 1]], heard.splice(0, heard.length));
		Assert.equals(3, tiles.getGridId(3, 0));
		tiles.dispose();
		Assert.notNull(one.data);
		one.dispose();
		two.dispose();
	}

	/** What a cell shows at a time: a frame of its own animation if it has one, or of its tile's, or its tile. */
	public function testWhatIsShownWhen():Void {
		var pictures = [for (i in 0...4) PictureFixture.numbered(4, 4, i + 1).texture()], tiles = new Tileset(), frames = [2, 3];
		for (i in 0...4) tiles.addTile(i, pictures[i]);
		tiles.addAnimation(1, frames, 2);
		tiles.addAnimation(9, [3, 0, 1], 1, false);
		// A list that is changed later is one's own
		frames.push(0);
		Assert.same([2, 3], tiles.getAnimation(1).frames);
		Assert.equals(2.0, tiles.getAnimation(1).fps);
		Assert.isTrue(tiles.getAnimation(1).loop);
		Assert.isFalse(tiles.getAnimation(9).loop);
		Assert.isTrue(tiles.hasAnimation(9));
		Assert.isFalse(tiles.hasAnimation(0));
		Assert.isNull(tiles.getAnimation(0));
		var shown:Array<{tile:Int, own:Int, time:Float, offset:Float, speed:Float, is:Int}> = [
			{tile: 0, own: -1, time: 9, offset: 0, speed: 1, is: 0}, {tile: 1, own: -1, time: 0.1, offset: 0, speed: 1, is: 2}, {tile: 1, own: -1, time: 0.6, offset: 0, speed: 1, is: 3},
			{tile: 1, own: -1, time: 1.1, offset: 0, speed: 1, is: 2}, {tile: 1, own: -1, time: 0.1, offset: 0.5, speed: 1, is: 3}, {tile: 1, own: -1, time: 0.3, offset: 0, speed: 2, is: 3},
			{tile: 1, own: -1, time: 0.6, offset: 0, speed: 0, is: 3}, {tile: 1, own: -1, time: 0.6, offset: 0, speed: -1, is: 3}, {tile: 1, own: 7, time: 0.6, offset: 0, speed: 1, is: 3},
			{tile: 1, own: 9, time: 0.5, offset: 0, speed: 1, is: 3}, {tile: 0, own: 9, time: 1.5, offset: 0, speed: 1, is: 0}, {tile: 0, own: 9, time: 50, offset: 0, speed: 1, is: 1}, {tile: 0, own: 9, time: 0, offset: -5, speed: 1, is: 3},
			{tile: 0, own: 1, time: 0.6, offset: 0, speed: 1, is: 3}, {tile: 0, own: 7, time: 0.6, offset: 0, speed: 1, is: 0}
		];
		for (one in shown) {
			Assert.equals(one.is, tiles.resolveTileId(one.tile, one.own, one.time, one.offset, one.speed), '$one');
			Assert.equals(pictures[one.is], tiles.resolveTexture(one.tile, one.own, one.time, one.offset, one.speed), '$one');
		}
		Assert.equals(-1, tiles.resolveFrameIndex(0, -1, 1, 0, 1));
		tiles.dispose();
		Assert.isFalse(tiles.hasAnimation(1));
		for (picture in pictures) picture.dispose();
	}

	/** Each picture the tiles are cut from goes into an array once, from the layer that is given on. */
	public function testTilesInAnArray():Void {
		for (layer in [-1, 2]) {
			var tiles = new Tileset(), pages = [for (i in 0...3) PictureFixture.numbered(16, 16, i + 1).texture()], family = new TextureArrayFamily("tiles");
			// Two of each, with nothing between
			for (i in 0...3) for (part in 0...2) tiles.addTile(i * 3 + part, pages[i].subTexture(new Rectangle(part * 4, 0, 4, 4)));
			Assert.equals(tiles, tiles.assignArrayFamily(family, layer));
			var from = layer < 0 ? 0 : layer;
			Assert.same([from, from + 1, from + 2], [for (page in pages) page.data.arrayFamilyLayer], 'from $layer');
			// Again, they are there already
			tiles.assignArrayFamily(family, layer);
			Assert.same([from, from + 1, from + 2], [for (page in pages) page.data.arrayFamilyLayer], 'again from $layer');
			var more = PictureFixture.numbered(16, 16, 9).texture();
			tiles.addTile(9, more);
			tiles.assignArrayFamily(family, layer);
			Assert.equals(from + 3, more.data.arrayFamilyLayer, 'one more from $layer');
			tiles.dispose();
			family.dispose();
			for (page in pages.concat([more])) page.dispose();
		}
	}

	// -- What the tests are made with

	/** How many of this size fit in a row, found by trying. **/
	static function fitting(room:Int, size:Int, margin:Int, spacing:Int):Int {
		var count = 0;
		while (margin * 2 + (count + 1) * size + count * spacing <= room) count++;
		return count;
	}

	static function place(tile:Texture, of:Texture, x:Float, y:Float, width:Float, height:Float):Void {
		if (tile == null) {
			Assert.fail('Nothing at $x, $y');
			return;
		}
		var region = tile.region;
		Assert.equals(of.data, tile.data);
		Assert.same([x, y, width, height], [region.x, region.y, region.width, region.height]);
	}

	/** What is told of each change: the first tile, how many, and 1 if there are others now. **/
	static function listen(tiles:Tileset):Array<Array<Int>> {
		var heard = [];
		tiles.addEventListener(Event.CHANGE, event -> {
			var change:TilesetChange = event.data;
			Assert.equals(tiles, change.tileset);
			Assert.equals(tiles.contentRevision, change.contentRevision);
			Assert.equals(tiles.layoutRevision, change.layoutRevision);
			heard.push([change.firstTileId, change.tileCount, change.layoutChanged ? 1 : 0]);
		});
		return heard;
	}

	/** Something was told, and only of these. **/
	static function told(heard:Array<Array<Int>>, first:Int, count:Int, name:String):Void {
		Assert.isTrue(heard.length > 0, name);
		for (change in heard.splice(0, heard.length)) Assert.same([first, count, 0], change, name);
	}

	static function follows(tiles:Tileset, source:Source, names:Array<String>, first:Int, when:String):Void
		for (i in 0...names.length) Assert.equals(source.get(names[i]), tiles.getTexture(first + i), '${source.name}, ${names[i]}, $when');

	static function sources():Array<Source> {
		var book = new TextureBook(null, new TextureBookOptions(4, 4)), tree = new TextureTree(null, new TextureTreeOptions(32, 32));
		return [
			{
				name: "a book", bind: (tiles, names, first) -> tiles.bindTextureBookEntries(book, names, first), add: name -> {book.addTexture(name, PictureFixture.numbered(4, 4).texture());},
				remove: name -> book.removePage(book.getEntry(name).page.id), get: name -> book.getTexture(name), dispose: () -> book.dispose()
			},
			{
				name: "a tree", bind: (tiles, names, first) -> tiles.bindTextureTreeEntries(tree, names, first), add: name -> {tree.addTexture(name, PictureFixture.numbered(4, 4).texture());},
				remove: name -> {tree.evict(name);}, get: name -> tree.getTexture(name), dispose: () -> tree.dispose()
			}
		];
	}
}

private typedef Source = {
	var name:String;
	var bind:(Tileset, Array<String>, Int) -> Tileset;
	var add:String->Void;
	var remove:String->Void;
	var get:String->Texture;
	var dispose:Void->Void;
}
