package cases.rendering;

import gx.display.TileMapRenderMode;
import gx.textures.TextureBatchMode;
import scenes.Scenes;
import scenes.TypicalScene;
import support.GlRig;
import support.PageAudit;
import support.PictureFixture;
import utest.Assert;
import utest.Async;
import utest.Test;

/**
 * What games draw, drawn in every way there is: each has to look as it does with every picture in a texture of its own,
 * and take no more than what is written here.
 */
class TypicalScenesWebGlTest extends Test {
	static inline final WIDTH = 192;
	static inline final HEIGHT = 128;
	static inline final PAGE = 128;
	/**
	 * The system's letters aren't the same everywhere. Outside a browser some words are of more of them, and in Windows without
	 * font smoothing, as over Remote Desktop, a line is higher, so that a row that is scrolled away is drawn for longer.
	 **/
	static inline final LETTERS = 4;
	static final STEPS = [0, 1, 7, 12, 30, 31, 60];

	public function testEveryWayLooksTheSame():Void {
		for (api in ["webgl2", "webgl"]) for (slots in [0, 2, 4, 8, 16]) {
			var rig = GlRig.open(slots, api, WIDTH);
			if (rig == null) {
				Assert.pass();
				continue;
			}
			for (scene in Scenes.ALL) {
				var should = play(rig, scene, null, TileMapRenderMode.DIRECT).pictures;
				for (mode in [TextureBatchMode.STANDARD, TextureBatchMode.ADVANCED])
					// Only one of them has a tile map
					for (map in (scene.name == "ground" ? [TileMapRenderMode.DIRECT, TileMapRenderMode.SHARED, TileMapRenderMode.AUTO] : [TileMapRenderMode.AUTO]))
						same(play(rig, scene, mode, map).pictures, should, '${scene.name}, $api, $slots textures a draw, $mode, $map');
			}
			Assert.equals(0, rig.error());
			rig.dispose();
		}
	}

	// Long, for a busy PC: the next test would begin in the middle of it
	@:timeout(180000)
	public function testTheyComeBackWithALostCard(async:Async):Void {
		var until = haxe.Timer.stamp() + 120, left = [for (api in ["webgl2", "webgl"]) for (mode in [TextureBatchMode.STANDARD, TextureBatchMode.ADVANCED]) {api: api, mode: mode}];
		function next():Void {
			var way = left.shift(), rig = way == null ? null : GlRig.open(0, way.api, WIDTH);
			if (rig == null) {
				Assert.pass();
				async.done();
				return;
			}
			var playing = [for (scene in Scenes.ALL) {name: scene.name, it: scene.make(wayOf(rig, way.mode, TileMapRenderMode.AUTO))}];
			var before = [for (one in playing) {
				for (n in 0...8) one.it.step(n);
				rig.draw(one.it.root, WIDTH, HEIGHT, 0x203040);
			}];
			rig.lose(done -> {
				try {
					// By itself, before its time is up: what went on after that would be in the way of the tests that follow
					if (haxe.Timer.stamp() > until) throw "This took more than two minutes";
					// A driver can't be told to lose what it holds
					Assert.equals(GlRig.COUNTS, done);
					for (i => one in playing) {
						// The lights are drawn again as each frame does, for a texture that was drawn on is empty now
						if (one.name == "lights") one.it.step(7);
						if (one.name != "lights") same([rig.draw(one.it.root, WIDTH, HEIGHT, 0x203040)], [before[i]], '${one.name}, ${way.api}, ${way.mode}, after it was lost');
						for (n in 8...12) one.it.step(n);
						var fresh = play(rig, Scenes.ALL[i], null, TileMapRenderMode.DIRECT, [11]);
						if (one.name != "lights") same([rig.draw(one.it.root, WIDTH, HEIGHT, 0x203040)], fresh.pictures, '${one.name}, ${way.api}, ${way.mode}, going on');
						one.it.dispose();
					}
					Assert.equals(0, rig.error());
					rig.dispose();
				} catch (error:haxe.Exception) {
					// Nobody else would hear of it, and the run would wait for ever
					Assert.fail('${way.api}, ${way.mode}: $error');
					rig.dispose();
					async.done();
					return;
				}
				next();
			});
		}
		next();
	}

	public function testWhatTheyTake():Void {
		var rig = GlRig.open(0, "webgl2", WIDTH);
		if (rig == null) {
			Assert.pass();
			return;
		}
		for (scene in Scenes.ALL) for (i => mode in [TextureBatchMode.STANDARD, TextureBatchMode.ADVANCED]) {
			// Letters that other tests left behind
			gx.text.FontAtlas.clearIdleSharedGlyphTextures();
			// Those still in use elsewhere may lie in the same array, which takes a layer of memory here for each
			var others = gx.text.FontAtlas.residentAtlasPageCount, layers = mode == TextureBatchMode.ADVANCED ? others * LETTER_PAGE : 0;
			#if (js && html5)
			var were = rig.meter.sizes();
			#end
			var took = play(rig, scene, mode, TileMapRenderMode.SHARED).took, most = MOST[scene.name][i], said = '${scene.name}, $mode, took $took';
			// Where a draw reads one array only, the pictures of several take as many as they change
			var draws = GlRig.BINDS_ARRAYS_TOGETHER || mode != TextureBatchMode.ADVANCED ? most.draws : most.quads;
			Assert.isTrue(took.draws <= draws && took.quads <= most.quads + (scene.name == "interface" ? LETTERS : 0) && took.pages <= most.pages, said);
			#if (js && html5)
			Assert.isTrue(took.vertexBytes <= most.vertexBytes * 1.1, said);
			Assert.isTrue(took.first <= most.first + 4 && took.then <= most.then && took.memory <= most.memory + 4 + layers, '$said, textures there are now: ${rig.meter.sizes()}, before: $were, $others pages of letters elsewhere');
			#end
		}
		rig.dispose();
	}

	/** The bytes of a page of letters. **/
	static inline final LETTER_PAGE = 1048576;

	/** What each took on 24 December 2026, in a `STANDARD` tree and in an `ADVANCED` one. Bring them down with whatever gets better. **/
	static final MOST:Map<String, Array<Took>> = [
		"ground" => [
			{draws: 1, quads: 601, vertexBytes: 98832, first: 75376, then: 0, pages: 2, memory: 131072},
			{draws: 1, quads: 601, vertexBytes: 80240, first: 75372, then: 0, pages: 2, memory: 1048576}
		],
		"crowd" => [
			{draws: 24, quads: 145, vertexBytes: 20744, first: 156752, then: 0, pages: 2, memory: 163840},
			{draws: 42, quads: 145, vertexBytes: 19060, first: 123984, then: 0, pages: 2, memory: 1048576}
		],
		"lights" => [
			{draws: 16, quads: 48, vertexBytes: 6088, first: 36480, then: 0, pages: 1, memory: 163840},
			{draws: 16, quads: 48, vertexBytes: 2792, first: 36480, then: 0, pages: 1, memory: 1146880}
		],
		"interface" => [
			{draws: 5, quads: 143, vertexBytes: 17904, first: 1101828, then: 0, pages: 1, memory: 1114116},
			{draws: 16, quads: 143, vertexBytes: 17500, first: 1101824, then: 0, pages: 1, memory: 2097152}
		],
		"particles" => [
			{draws: 8, quads: 186, vertexBytes: 20640, first: 23296, then: 0, pages: 1, memory: 65536},
			{draws: 8, quads: 186, vertexBytes: 14560, first: 46592, then: 0, pages: 1, memory: 1114112}
		],
		"walk" => [
			{draws: 14, quads: 27, vertexBytes: 3328, first: 54064, then: 82240, pages: 2, memory: 131072},
			{draws: 15, quads: 27, vertexBytes: 3440, first: 54064, then: 82240, pages: 2, memory: 1048576}
		]
	];

	static function wayOf(rig:GlRig, mode:Null<TextureBatchMode>, map:TileMapRenderMode):SceneWay
		return {width: WIDTH, height: HEIGHT, runtime: rig.runtime, mode: mode, page: PAGE, map: map};

	static function play(rig:GlRig, scene:{name:String, make:SceneWay->TypicalScene}, mode:Null<TextureBatchMode>, map:TileMapRenderMode, ?looks:Array<Int>):{
		pictures:Array<PictureFixture>, took:Took
	} {
		if (looks == null) looks = STEPS;
		var it = scene.make(wayOf(rig, mode, map)), pictures = [], held = rig.textureMemory();
		var took:Took = {draws: 0, quads: 0, vertexBytes: 0, first: 0, then: 0, pages: 0, memory: 0};
		for (n in 0...looks[looks.length - 1] + 1) {
			// What a step draws for itself sends textures too
			var sent = rig.meter.allTextureBytes;
			it.step(n);
			it.art.tidy();
			if (!looks.contains(n)) continue;
			pictures.push(rig.draw(it.root, WIDTH, HEIGHT, 0x203040));
			var last = rig.last, pages = it.art.tree == null ? 0 : it.art.tree.pageCount;
			took.draws = most(took.draws, last.draws);
			took.quads = most(took.quads, last.quads);
			took.vertexBytes = most(took.vertexBytes, last.vertexBytes);
			sent = rig.meter.allTextureBytes - sent;
			if (pictures.length == 1) took.first = sent else took.then = most(took.then, sent);
			took.pages = most(took.pages, pages);
			took.memory = most(took.memory, rig.textureMemory() - held);
		}
		it.dispose();
		return {pictures: pictures, took: took};
	}

	static function same(is:Array<PictureFixture>, should:Array<PictureFixture>, said:String):Void {
		for (i in 0...should.length) {
			var wrong = PageAudit.unlike(is[i], should[i], 3);
			Assert.isNull(wrong, '$said, picture $i: $wrong');
			if (wrong != null) return;
		}
	}

	static inline function most(a:Int, b:Int):Int return a > b ? a : b;
}

private typedef Took = {
	var draws:Int;
	var quads:Int;
	var vertexBytes:Int;
	/** Bytes of texture sent with the first picture, and with the worst of the others. **/
	var first:Int;
	var then:Int;
	var pages:Int;
	/** Bytes of texture on the card. **/
	var memory:Int;
}
