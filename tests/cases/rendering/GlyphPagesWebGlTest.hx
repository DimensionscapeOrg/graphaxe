package cases.rendering;

import gx.display.Image;
import gx.display.Sprite;
import gx.text.Font;
import gx.text.FontAtlas;
import gx.text.TextField;
import gx.text.TextFormat;
import gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer;
import gx.textures.TextureBatchMode;
import gx.textures.TextureSmoothing;
import gx.textures.TextureTree;
import gx.textures.TextureTreeOptions;
import gx.utils.Align;
import support.GlRig;
import support.Lot;
import support.PageAudit;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/**
 * The same words come, change and go with their letters kept in different places: in the pages all fonts share, and in a
 * texture tree among art that comes and goes as well. They look the same everywhere, and leave nothing behind.
 */
@:access(gx.text.Font)
@:access(gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer)
class GlyphPagesWebGlTest extends Test {
	static inline final WIDTH = 160;
	static inline final HEIGHT = 96;
	static final FONTS = ["_sans", "_serif"];
	/** What fits in one page is about a quarter of this: letters are thrown away and made again all the time. **/
	static inline final LITTLE = 300000;

	var idle:Int;
	var resident:Int;

	public function setup():Void {
		idle = FontAtlas.maxIdleSharedGlyphBytes;
		resident = FontAtlas.maxResidentAtlasBytes;
		GraphaxeTextRenderer._usualScale = 1;
		emptied(null);
	}

	public function teardown():Void {
		FontAtlas.maxIdleSharedGlyphBytes = idle;
		FontAtlas.maxResidentAtlasBytes = resident;
		GraphaxeTextRenderer._usualScale = 1;
		emptied(null);
	}

	public function testWordsLookTheSameWhereverTheirLettersAre():Void {
		for (api in ["webgl2", "webgl"]) {
			var rig = GlRig.open(0, api, WIDTH);
			if (rig == null) {
				Assert.pass();
				continue;
			}
			var should = walk(rig, null, false);
			for (way in [
				{mode: null, little: true}, {mode: TextureBatchMode.STANDARD, little: false}, {mode: TextureBatchMode.ADVANCED, little: false},
				{mode: TextureBatchMode.ADVANCED, little: true}
			]) {
				var seen = walk(rig, way.mode, way.little), wrong = null;
				for (i in 0...should.length) if (wrong == null) {
					wrong = PageAudit.unlike(seen[i], should[i], 1);
					Assert.isNull(wrong, '$api, ${way.mode}, little ${way.little}, step $i: $wrong');
				}
			}
			Assert.equals(0, rig.error());
			rig.dispose();
		}
	}

	/** Letters in a tree are drawn with its art: words between pictures take no draw of their own. */
	public function testWordsShareDrawsWithArt():Void {
		var rig = GlRig.open(0, "webgl2", WIDTH);
		if (rig == null) {
			Assert.pass();
			return;
		}
		var tree = treeOf(rig, TextureBatchMode.ADVANCED), scene = new Sprite();
		emptied(tree);
		for (i in 0...6) {
			var art = new Image(tree.addPixels('art$i', 10, 10, PictureFixture.numbered(10, 10, null, i + 1).pixels, false)), words = said("Name " + i, FONTS[i % 2], 12, 0xFFFFFF);
			// Letters are drawn pixel by pixel, and what is drawn with them has to be as well
			art.textureSmoothing = TextureSmoothing.NONE;
			art.y = words.y = i * 14;
			words.x = 14;
			scene.addChild(art);
			scene.addChild(words);
		}
		rig.draw(scene, WIDTH, HEIGHT);
		Assert.isTrue(rig.last.draws <= 2, '${rig.last.draws} draws');
		rig.draw(scene, WIDTH, HEIGHT);
		if (GlRig.COUNTS) Assert.equals(0, rig.last.textureBytes);
		scene.dispose();
		emptied(null);
		tree.dispose();
		rig.dispose();
	}

	function walk(rig:GlRig, mode:Null<TextureBatchMode>, little:Bool):Array<PictureFixture> {
		var tree = mode == null ? null : treeOf(rig, mode), arts = new Map<String, PictureFixture>(), artLot = new Lot(77);
		FontAtlas.maxIdleSharedGlyphBytes = little ? 0 : idle;
		FontAtlas.maxResidentAtlasBytes = little ? LITTLE : resident;
		emptied(tree);
		var before = FontAtlas.residentAtlasPageCount, lot = new Lot(5), scene = new Sprite(), words:Array<TextField> = [], pictures = [], inked = 0, lettered = 0;
		for (step in 0...50) {
			for (_ in 0...1 + lot.below(3)) {
				if (words.length < 3 || words.length < 7 && lot.chance(3)) {
					var one = said(text(lot), lot.pick(FONTS), lot.pick([9, 12, 17, 30]), lot.pick([0xFFFFFF, 0xFF8040, 0x40C0FF]));
					one.x = lot.below(WIDTH - 40);
					one.y = lot.below(HEIGHT - 20);
					words.push(one);
					scene.addChild(one);
				} else {
					var one = lot.pick(words);
					switch (lot.below(4)) {
						case 0 | 1: one.text = text(lot);
						case 2: one.format = new TextFormat(lot.pick(FONTS), lot.pick([9, 12, 17, 30, 41]), 0xFFFFFF, Align.LEFT, Align.TOP);
						default:
							words.remove(one);
							one.removeFromParent();
							one.dispose();
					}
				}
			}
			if (tree != null) stir(tree, arts, artLot, step);
			var seen = rig.draw(scene, WIDTH, HEIGHT, 0x203040);
			pictures.push(seen);
			if (PageAudit.unlike(seen, new support.HandDrawn(WIDTH, HEIGHT, 0x203040).picture, 60) != null) inked++;
			if (tree != null && tree.textureCount > Lambda.count(arts)) lettered++;
			if (tree != null) for (id => art in arts) {
				var wrong = PageAudit.wrong(tree.getTexture(id), art, 1);
				if (wrong != null) Assert.fail('$mode, step $step, $id: $wrong');
			}
		}
		Assert.isTrue(inked > 45, 'only $inked pictures show any words');
		if (tree != null) Assert.isTrue(lettered > 45, 'letters were in the tree in only $lettered steps');
		scene.dispose();
		FontAtlas.maxIdleSharedGlyphBytes = 0;
		emptied(null);
		Assert.isTrue(FontAtlas.residentAtlasPageCount <= before, 'letters stay behind: ${FontAtlas.residentAtlasPageCount} pages, and $before before');
		if (tree != null) {
			Assert.equals(Lambda.count(arts), tree.textureCount, "letters stay behind in the tree");
			tree.dispose();
		}
		return pictures;
	}

	/** Art comes, goes, changes and is put together around the letters. **/
	static function stir(tree:TextureTree, arts:Map<String, PictureFixture>, lot:Lot, step:Int):Void {
		var art = PictureFixture.numbered(8 + lot.below(40), 8 + lot.below(40), null, step % 7 + 1);
		tree.addPixels('art$step', art.width, art.height, art.pixels, false);
		arts['art$step'] = art;
		var ids = [for (id in arts.keys()) id];
		ids.sort(Reflect.compare);
		if (ids.length > 6 || lot.chance(3)) {
			var gone = lot.pick(ids);
			tree.evict(gone);
			arts.remove(gone);
		}
		if (step % 8 == 7) tree.compact();
	}

	static function treeOf(rig:GlRig, mode:TextureBatchMode):TextureTree
		return new TextureTree(null, new TextureTreeOptions(512, 512, 1, 1, null, CPU, mode), rig.runtime);

	/** Both fonts without a letter, to keep those to come in `tree`. **/
	static function emptied(tree:Null<TextureTree>):Void {
		FontAtlas.clearIdleSharedGlyphTextures();
		for (name in FONTS) {
			var font = Font.resolve(name);
			font._fontAtlas.reset();
			font.glyphTextureTree = tree;
		}
	}

	static function said(text:String, font:String, size:Int, color:Int):TextField
		return new TextField(150, 50, text, new TextFormat(font, size, color, Align.LEFT, Align.TOP));

	static function text(lot:Lot):String {
		var letters = "ABCDEFGHKMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz0123456789&%@#";
		return [for (_ in 0...2 + lot.below(9)) letters.charAt(lot.below(letters.length))].join("");
	}
}
