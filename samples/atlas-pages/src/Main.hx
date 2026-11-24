import atlaspages.assets.Bundles;
import gx.assets.AssetBundleRef;
import gx.assets.AssetKind;
import gx.display.Quad;
import gx.display.Sprite;
import gx.events.EnterFrameEvent;
import gx.events.Event;
import gx.text.TextField;
import gx.text.TextFormat;
import gx.textures.TextureTree;
import gx.textures.TextureTreeOptions;
import gx.ui.Button;
import gx.utils.Align;

typedef Way = {
	var key:String;
	var name:String;
	var root:String;
	var bundle:AssetBundleRef;
	var packed:Bool;
	var results:Array<Result>;
}

typedef Result = {
	var files:Int;
	var milliseconds:Float;
	var draws:Int;
	var kilobytes:Float;
}

/**
	The same crowd from the same folder of pictures, kept four ways by the build (see Graphaxe.hx) and drawn five. It
	measures each in turn, three times over, then shows whichever you pick.

	A way's first load is the one that counts for a player starting the game, and the first way measured is the only one to
	start from nothing: name another to start with it (index.html?sheets, or the same after the program's name).
**/
class Main extends Sprite {
	static inline final ROUNDS = 3;
	/** Frames a way is shown for before it is measured. **/
	static inline final FRAMES = 45;

	final ways:Array<Way> = [];
	final table = new TextField(0, 0, "", new TextFormat("_typewriter", 16, 0xF4FBFF, Align.LEFT, Align.TOP));
	final hud = new Sprite();
	var crowd:Crowd;
	var tree:TextureTree;
	var loaded:Way;
	var turn:Int = 0;
	var frames:Int = 0;

	public function new() {
		super();
		addEventListener(Event.ADDED_TO_STAGE, onAdded);
	}

	function onAdded(_):Void {
		removeEventListener(Event.ADDED_TO_STAGE, onAdded);
		add("loose", "Loose files", "loose", Bundles.loose, false);
		add("compacted", "Compacted files", "compacted", Bundles.compacted, false);
		add("pages", "Pages", "pages", Bundles.pages, false);
		add("sheets", "A sheet a folder", "sheets", Bundles.sheets, false);
		add("tree", "Sheets, in a tree", "sheets", Bundles.sheets, true);
		buildHud();
		addEventListener(Event.ENTER_FRAME, onEnterFrame);
		var first = #if html5 js.Browser.location.search.substr(1) #elseif sys Sys.args()[0] #else null #end;
		for (way in ways) if (way.key == first) {
			ways.remove(way);
			ways.unshift(way);
			break;
		}
		show(ways[0]);
	}

	function add(key:String, name:String, root:String, bundle:AssetBundleRef, packed:Bool):Void {
		ways.push({key: key, name: name, root: root, bundle: bundle, packed: packed, results: []});
	}

	function show(way:Way):Void {
		clear();
		var started = haxe.Timer.stamp();
		runtime.assets.prepare(way.bundle, (_, _, _) -> {}, () -> {
			loaded = way;
			if (way.packed) tree = new TextureTree(runtime.assets, new TextureTreeOptions(1024, 1024, 2), runtime);
			crowd = new Crowd(runtime.assets, way.root, tree);
			addChildAt(crowd, 0);
			frames = 0;
			way.results.push({files: countFiles(way), milliseconds: (haxe.Timer.stamp() - started) * 1000, draws: 0, kilobytes: 0});
		}, error -> trace('${way.name} failed to load: $error'), 8);
	}

	function clear():Void {
		if (crowd != null) crowd.removeFromParent(true);
		if (tree != null) tree.dispose();
		if (loaded != null) for (entry in runtime.assets.entriesAt(loaded.root, true)) runtime.assets.evict(cast entry.id);
		crowd = null;
		tree = null;
		loaded = null;
	}

	/** The files a way loads: one for each picture that has its own, two for each page. **/
	function countFiles(way:Way):Int {
		var files = new Map<String, Int>();
		for (entry in runtime.assets.entriesAt(way.root, true)) {
			var page = entry.kind == AssetKind.ATLAS || entry.subTextureName != null;
			files.set(entry.runtimePath, page ? 2 : 1);
		}
		var count = 0;
		for (value in files) count += value;
		return count;
	}

	function onEnterFrame(event:Event):Void {
		if (crowd == null) return;
		crowd.advance((cast event : EnterFrameEvent).passedTime);
		frames++;
		// The text is out of the way of the numbers while they are taken
		hud.visible = !isMeasuring() || frames > FRAMES;
		if (!isMeasuring() || frames != FRAMES) return;
		var result = loaded.results[loaded.results.length - 1];
		result.draws = runtime.getDrawCallCount();
		var memory = runtime.getTextureMemoryStats();
		result.kilobytes = memory != null ? (memory.texture2DBytes + memory.textureArrayBytes) / 1024 : 0;
		turn++;
		write();
		if (isMeasuring()) haxe.Timer.delay(() -> show(ways[turn % ways.length]), 1);
		else trace("MEASURED\n" + table.text);
	}

	inline function isMeasuring():Bool
		return turn < ROUNDS * ways.length;

	function write():Void {
		var lines = [cell("", 22) + cell("files", 8) + cell("first load", 12) + cell("again", 10) + cell("draw calls", 12) + cell("textures", 10)];
		for (way in ways) {
			if (way.results.length == 0 || way.results[0].draws == 0) continue;
			var first = way.results[0], last = way.results[way.results.length - 1];
			lines.push(cell(way.name, 22) + cell('${first.files}', 8) + cell(time(first), 12) + cell(last != first ? time(last) : "", 10)
				+ cell('${first.draws}', 12) + cell(Std.int(first.kilobytes) + " KB", 10));
		}
		table.text = lines.join("\n");
	}

	static function time(result:Result):String
		return Math.round(result.milliseconds * 10) / 10 + " ms";

	static function cell(text:String, width:Int):String
		return StringTools.rpad(text, " ", width);

	function buildHud():Void {
		var back = new Quad(760, 152, 0x0A1119);
		back.alpha = 0.85;
		hud.addChild(back);
		table.x = table.y = 12;
		table.width = 740;
		table.height = 132;
		hud.addChild(table);
		hud.x = 16;
		hud.y = 16;
		for (i in 0...ways.length) {
			var button = new Button(ways[i].name);
			button.setSize(190, 36);
			button.x = 16 + i * 204 - hud.x;
			button.y = 668 - hud.y;
			button.addEventListener(Event.TRIGGERED, _ -> if (!isMeasuring()) show(ways[i]));
			hud.addChild(button);
		}
		hud.visible = false;
		addChild(hud);
	}
}
