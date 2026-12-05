package cases.rendering;

import gx.display.BlendMode;
import gx.display.CacheMode;
import gx.display.Canvas;
import gx.display.DisplayObject;
import gx.display.Image;
import gx.display.MeshBatch;
import gx.display.Quad;
import gx.display.Sprite;
import gx.display.TileMap;
import gx.display.TileMapRenderMode;
import gx.events.Event;
import gx.filters.ColorMatrixFilter;
import gx.math.Rectangle;
import gx.text.BitmapFont;
import gx.text.TextField;
import gx.text.TextFormat;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.Tileset;
import support.GlRig;
import support.Lot;
import support.PageAudit;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/**
 * A tree of display objects that is changed by lot, frame after frame, always looks the same as one that is made anew from
 * a plain list of what it should be. So does what it says of itself: where things are, how large, and what is under a point.
 * What the renderer keeps from one frame to the next, and whatever stands in for the objects as it draws, may not show.
 */
class ChangingTreeWebGlTest extends Test {
	static inline final SIZE = 64;
	static final BLENDS = [BlendMode.NORMAL, BlendMode.NORMAL, BlendMode.ADD, BlendMode.MULTIPLY, BlendMode.SCREEN, BlendMode.SUBTRACT];

	var rig:GlRig;
	var lot:Lot;
	var pictures:Array<Texture>;
	/** Those of this walk. Among others than `NORMAL` nothing is kept drawn, whatever its `cacheMode`. **/
	var blends:Array<BlendMode>;
	/** Colors alone, seldom with a mask, and nothing else: only such a frame is kept whole and shown again. **/
	var plain:Bool;
	/** With tile maps, text, mesh batches, canvases and things turned in space as well. **/
	var rich:Bool;
	/** A canvas that is changed just before a frame is drawn isn't painted in time: `CanvasFaults`. **/
	var canvases:Bool;
	/** The tree that is changed, as it should be. **/
	var top:Like;
	var named:Int;
	/** While a walk goes on. What still listens as its tree is taken down has nothing to do any more. **/
	var walking:Bool;
	/** What was changed in this step, for whoever reads that it went wrong. **/
	var about:Array<String>;

	/** Between two frames, as an app does it. */
	public function testBetweenFrames():Void walks(1, change -> change());

	/** As a frame begins, by whoever listens for that, while the others still wait to hear of it. */
	public function testAsAFrameBegins():Void walks(2, change -> {
		var by = lot.pick(all(top)).live, heard = false;
		by.addEventListener(Event.ENTER_FRAME, function listen(_:Event) {
			by.removeEventListener(Event.ENTER_FRAME, listen);
			heard = true;
			change();
		});
		// Others that listen may be taken out by that, and come after it or before it
		var deaf = [for (_ in 0...3) lot.pick(all(top)).live], none = (_:Event) -> {};
		for (one in deaf) one.addEventListener(Event.ENTER_FRAME, none);
		rig.runtime.advanceTime(0.016);
		for (one in deaf) one.removeEventListener(Event.ENTER_FRAME, none);
		Assert.isTrue(heard);
	});

	/** Just before a frame is drawn: what is changed then is in that frame already. */
	public function testAsAFrameIsDrawn():Void walks(3, change -> {
		var by = lot.pick(all(top)).live;
		by.addEventListener(Event.RENDER, function listen(_:Event) {
			by.removeEventListener(Event.RENDER, listen);
			change();
		});
	});

	/** As something comes or goes, by whoever is told of it. */
	public function testAsThingsComeAndGo():Void {
		var inside = false;
		walks(4, change -> {
			for (one in all(top)) for (type in [Event.ADDED, Event.ADDED_TO_STAGE, Event.REMOVED, Event.REMOVED_FROM_STAGE]) if (lot.chance(3)) {
				one.live.addEventListener(type, function listen(_:Event) {
					one.live.removeEventListener(type, listen);
					if (inside || !walking) return;
					inside = true;
					// Where it is in the tree is being changed at this moment, so only how it and others look
					look(lot.pick(all(top)), lot.below(LOOKS));
					inside = false;
				});
			}
			change();
		});
	}

	function walks(seed:Int, when:(change:Void->Void) -> Void):Void {
		canvases = seed != 3;
		if (!GlRig.READS_SCREEN) {
			Assert.pass();
			return;
		}
		for (api in ["webgl2", "webgl"]) {
			rig = GlRig.open(0, api, SIZE);
			if (rig == null) {
				Assert.pass();
				continue;
			}
			pictures = [for (i in 0...5) PictureFixture.numbered(i < 3 ? 7 + i * 2 : 13, i < 3 ? 12 - i : 9, i == 1 ? new Rectangle(2, 2, 4, 6) : null, i + 1).texture()];
			var family = new TextureArrayFamily("changing");
			for (i in 3...5) family.addTexture(pictures[i]);
			for (round in 0...18) if (!walk(seed * 100 + round, when, '$api, walk ${seed * 100 + round}')) break;
			Assert.equals(0, rig.error());
			family.dispose();
			for (picture in pictures) picture.dispose();
			rig.dispose();
		}
	}

	function walk(seed:Int, when:(change:Void->Void) -> Void, said:String):Bool {
		lot = new Lot(seed);
		named = 0;
		blends = seed % 4 == 0 ? BLENDS : [BlendMode.NORMAL];
		plain = seed % 2 == 1;
		rich = !plain && seed % 3 != 0;
		var stage = rig.runtime.stage, holder = new Sprite(), right = true;
		stage.addChild(holder);
		top = {kind: GROUP, name: named++, x: 0.0, kids: []};
		for (_ in 0...10) put(new_(), lot.pick(groups()));
		holder.addChild(make(top, true));
		walking = true;
		for (step in 0...40) {
			about = [];
			// Now and then nothing changes, for what is only kept once things are at rest
			if (step > 0 && !lot.chance(4)) when(() -> for (_ in 0...1 + (lot.chance(2) ? 0 : lot.below(4))) change());
			var is = rig.drawScreen(), again = lot.chance(3) ? rig.drawScreen() : is;
			holder.visible = false;
			var fresh = make(top, false);
			stage.addChild(fresh);
			rig.runtime.painter.invalidateRetainedScene();
			var should = rig.drawScreen(), at = '$said, step $step, after $about';
			for (seen in [is, again]) {
				var wrong = PageAudit.unlike(seen, should, 2);
				Assert.isNull(wrong, '$at: $wrong');
				if (wrong != null) right = false;
			}
			holder.visible = true;
			if (!sameWords(top, fresh, at)) right = false;
			fresh.dispose();
			// At rest again, so that only what is changed now can tell the renderer that something is
			for (_ in 0...3) rig.runtime.render();
			if (!right) break;
		}
		walking = false;
		holder.dispose();
		return right;
	}

	/** Every object says the same of where it is, and the same one is found under a point. **/
	function sameWords(like:Like, fresh:DisplayObject, said:String):Bool {
		var others = new Map<String, DisplayObject>(), right = true;
		function note(node:DisplayObject):Void {
			others.set(node.name, node);
			if (Std.isOfType(node, Sprite)) for (kid in cast(node, Sprite).getChildren()) note(kid);
		}
		note(fresh);
		for (one in all(like)) {
			var other = others.get("n" + one.name), a = one.live.getBounds(one.live.stage), b = other.getBounds(other.stage);
			for (pair in [[a.x, b.x], [a.y, b.y], [a.width, b.width], [a.height, b.height]]) if (Math.abs(pair[0] - pair[1]) > 0.01) right = false;
			var inParent = one.live.getBounds(one.live.parent), otherInParent = other.getBounds(other.parent);
			if (Math.abs(inParent.width - otherInParent.width) > 0.01 || Math.abs(inParent.x - otherInParent.x) > 0.01) right = false;
			Assert.isTrue(right, '$said: n${one.name} says it is at $a, and is at $b');
			if (!right) return false;
		}
		for (_ in 0...8) {
			var x = lot.below(SIZE) + 0.3, y = lot.below(SIZE) + 0.6, hit = like.live.hitTest(x, y), should = fresh.hitTest(x, y);
			var a = hit == null ? null : hit.name, b = should == null ? null : should.name;
			Assert.equals(b, a, '$said: under $x, $y');
			if (a != b) return false;
		}
		return true;
	}

	// -- What is done to it

	/** How many of the changes in `look` there are. **/
	static inline final LOOKS = 15;

	function change():Void {
		var nodes = all(top), groups = groups(), one = lot.pick(nodes);
		switch (lot.below(LOOKS + 10) - LOOKS) {
			case 0 | 1 | 2: if (nodes.length < 30) add(new_(), lot.pick(groups));
			case 3:
				if (one == top || nodes.length < 6) return;
				about.push('n${one.name} goes');
				take(one);
				if (lot.chance(2)) one.live.dispose() else later(one);
			case 4 | 5:
				var into = lot.pick(groups);
				if (one == top || all(one).contains(into)) return;
				about.push('n${one.name} to n${into.name}');
				take(one, false);
				add(one, into);
			case 6 | 7:
				var kids = one.kids;
				if (kids == null || kids.length < 2) return;
				var from = lot.below(kids.length), to = lot.below(kids.length), sprite:Sprite = cast one.live, moved = kids[from];
				about.push('n${moved.name} from $from to $to in n${one.name}');
				if (lot.chance(2)) {
					kids.remove(moved);
					kids.insert(to, moved);
					sprite.setChildIndex(moved.live, to);
				} else {
					kids[from] = kids[to];
					kids[to] = moved;
					sprite.swapChildrenAt(from, to);
				}
			case 8 | 9:
				one = lot.pick(groups);
				about.push('n${one.name} sorted');
				one.kids.sort((a, b) -> a.name - b.name);
				cast(one.live, Sprite).sortChildren((a, b) -> Std.parseInt(a.name.substr(1)) - Std.parseInt(b.name.substr(1)));
			case what: look(one, what + LOOKS);
		}
	}

	/** One that was taken out is kept, and comes back or not. **/
	function later(one:Like):Void {
		var into = lot.pick(groups());
		look(one, lot.below(LOOKS));
		if (lot.chance(2)) add(one, into) else one.live.dispose();
	}

	function look(one:Like, what:Int):Void {
		var live = one.live, sprite:Sprite = one.kids != null ? cast live : null;
		if (plain && (what == 10 || what == 11)) what = 4;
		about.push('n${one.name} look $what');
		switch (what) {
			// Off the stage at times, so that what is left out as it can't be seen comes back
			case 0 | 1:
				one.x = lot.chance(4) ? lot.pick([-150, 150]) : place();
				one.y = place();
				live.x = one.x;
				live.y = one.y;
			case 2: live.scaleX = one.scaleX = lot.pick([1, 2, 0.5, -1]);
			case 3: live.rotation = one.rotation = lot.pick([0, 0.4, Math.PI / 2, -1.1]);
			case 4: live.alpha = one.alpha = one.alpha == 1 ? 0.5 : lot.pick([1, 0]);
			case 5: live.visible = one.visible = !(one.visible != false);
			case 6: live.blendMode = one.blend = lot.pick(blends);
			case 7:
				if (one.kids != null) return;
				inside(one);
				switch (one.kind) {
					case COLOR: cast(live, Quad).color = one.color;
					case PICTURE:
						cast(live, Image).color = one.color;
						cast(live, Image).texture = pictures[one.picture];
					case TILES:
						var layer = cast(live, TileMap).getLayerAt(0);
						for (i in 0...one.parts.length) layer.setTile(i % 4, i >> 2, one.parts[i]);
					case WORDS:
						cast(live, TextField).text = words(one);
						cast(live, TextField).format.color = one.color;
					case BATCH:
						cast(live, MeshBatch).clear();
						fill(cast live, one);
					default: draw(cast live, one);
				}
			case 8:
				one.clip = one.clip == null || lot.chance(2) ? [lot.below(10) - 3, lot.below(10) - 3, 1 + lot.below(30), 1 + lot.below(30)] : null;
				if (one.clip == null) live.clipRect = null
				else if (lot.chance(2)) live.setClipRectTo(one.clip[0], one.clip[1], one.clip[2], one.clip[3])
				else live.clipRect = new Rectangle(one.clip[0], one.clip[1], one.clip[2], one.clip[3]);
			case 9:
				if (one.kids == null || one.kids.length == 0) return;
				one.mask = one.mask == null ? lot.pick(one.kids) : null;
				live.mask = one.mask == null ? null : one.mask.live;
			case 10:
				if (one.kids == null) return;
				one.filtered = !(one.filtered == true);
				live.filter = one.filtered ? filter() : null;
			case 11:
				if (one.kids == null) return;
				one.cached = !(one.cached == true);
				sprite.cacheMode = one.cached ? CacheMode.SOURCE : CacheMode.NONE;
			case 12:
				one.alpha = lot.pick([1, 0.5]);
				one.visible = !lot.chance(5);
				if (lot.chance(2)) live.setDisplayState(one.alpha, one.blend, one.visible)
				else {
					live.visible = one.visible;
					one.x = place();
					one.y = place();
					one.rotation = lot.pick([0, 0.4]);
					live.setTransformState(one.x, one.y, one.rotation, one.alpha);
				}
			case 14:
				if (one.kids == null || !rich) return;
				sprite.rotationX = one.leaning = lot.pick([0, 0, 0.5, -1]);
			default:
				one.x = place();
				one.y = place();
				one.rotation = lot.pick([0, 0.7]);
				one.scaleX = lot.pick([1, 1.5]);
				one.pivotX = lot.below(8);
				live.setTransform2D(one.x, one.y, one.rotation, one.scaleX, live.scaleY, one.pivotX, live.pivotY);
		}
	}

	function add(one:Like, into:Like):Void {
		var at = put(one, into);
		about.push('n${one.name} into n${into.name} at $at');
		if (one.live == null) make(one, true);
		cast(into.live, Sprite).addChildAt(one.live, at);
	}

	/** On paper only. **/
	function put(one:Like, into:Like):Int {
		var at = lot.below(into.kids.length + 1);
		into.kids.insert(at, one);
		return at;
	}

	/** Out of what holds it, which can't be masked with it any more. **/
	function take(one:Like, live:Bool = true):Void {
		for (group in groups()) if (group.kids.contains(one)) {
			if (group.mask == one) {
				group.mask = null;
				group.live.mask = null;
			}
			group.kids.remove(one);
		}
		// Added elsewhere it leaves by itself
		if (live) one.live.removeFromParent();
	}

	// -- What it should be

	function new_():Like {
		var kind = plain ? lot.pick([GROUP, COLOR, COLOR]) : rich ? lot.pick([GROUP, GROUP, GROUP, COLOR, PICTURE, PICTURE, TILES, WORDS, BATCH, canvases ? CANVAS : COLOR]) : lot.pick([GROUP, GROUP, COLOR, COLOR, PICTURE, PICTURE, PICTURE]), made:Like = {kind: kind, name: named++, x: place(), y: place(), blend: lot.pick(blends)};
		if (kind == GROUP) made.kids = [];
		inside(made);
		made.width = 1 + lot.below(25);
		made.height = 1 + lot.below(25);
		return made;
	}

	/** What it is made of, by lot. **/
	function inside(one:Like):Void {
		one.color = lot.below(0x1000000);
		one.picture = lot.below(pictures.length);
		one.parts = [for (_ in 0...12) lot.below(4) - 1];
	}

	/** Some of a few letters. **/
	static function words(one:Like):String return [for (part in one.parts.slice(0, 5)) part < 0 ? " " : "AbC".charAt(part)].join("");

	/** Four plain quads at most. **/
	static function fill(batch:MeshBatch, one:Like):Void {
		for (i in 0...4) if (one.parts[i] >= 0) {
			var part = new Quad(5 + one.parts[i], 4 + i, one.color ^ (i * 0x304050));
			part.x = i * 4;
			part.y = one.parts[i + 4] * 5;
			// An empty batch takes the blend of the first that is added
			part.blendMode = batch.blendMode;
			batch.addMesh(part);
			part.dispose();
		}
	}

	static function draw(canvas:Canvas, one:Like):Void {
		canvas.graphics.clear();
		canvas.graphics.beginFill(one.color).drawRect(one.parts[0] * 3, one.parts[1] * 3, 9, 7).endFill();
		if (one.parts[2] > 0) canvas.graphics.beginFill(one.color ^ 0x808080).drawRect(5, one.parts[3] * 4, 6, 12).endFill();
	}

	function place():Int return lot.below(40) - 6;

	function all(from:Like):Array<Like> {
		var found = [from];
		if (from.kids != null) for (kid in from.kids) for (one in all(kid)) found.push(one);
		return found;
	}

	function groups():Array<Like> return all(top).filter(one -> one.kids != null);

	static function filter():ColorMatrixFilter return new ColorMatrixFilter([0, 0, 1, 0, 0, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, 1]);

	function make(one:Like, keep:Bool):DisplayObject {
		var made:DisplayObject = switch (one.kind) {
			case GROUP:
				var sprite = new Sprite();
				for (kid in one.kids) sprite.addChild(make(kid, keep));
				if (one.leaning != null) sprite.rotationX = one.leaning;
				if (one.cached == true) sprite.cacheMode = CacheMode.SOURCE;
				if (one.filtered == true) sprite.filter = filter();
				if (one.mask != null) sprite.mask = sprite.getChildAt(one.kids.indexOf(one.mask));
				sprite;
			case COLOR: new Quad(one.width, one.height, one.color);
			case PICTURE: new Image(pictures[one.picture], one.color);
			case TILES:
				var map = new TileMap(6, 5, 2, 2), set = new Tileset();
				map.renderMode = one.name % 2 == 0 ? TileMapRenderMode.SHARED : TileMapRenderMode.DIRECT;
				for (id in 0...3) set.addTile(id, pictures[id + 2]);
				var layer = map.addLayer("ground", set);
				for (i in 0...one.parts.length) layer.setTile(i % 4, i >> 2, one.parts[i]);
				map;
			case WORDS: new TextField(40, 12, words(one), new TextFormat(BitmapFont.MINI, BitmapFont.NATIVE_SIZE, one.color));
			case BATCH:
				var batch = new MeshBatch();
				fill(batch, one);
				batch;
			case CANVAS:
				var canvas = new Canvas();
				draw(canvas, one);
				canvas;
		}
		made.name = "n" + one.name;
		made.x = one.x;
		if (one.y != null) made.y = one.y;
		if (one.scaleX != null) made.scaleX = one.scaleX;
		if (one.rotation != null) made.rotation = one.rotation;
		if (one.pivotX != null) made.pivotX = one.pivotX;
		if (one.alpha != null) made.alpha = one.alpha;
		if (one.visible != null) made.visible = one.visible;
		if (one.blend != null) made.blendMode = one.blend;
		if (one.clip != null) made.clipRect = new Rectangle(one.clip[0], one.clip[1], one.clip[2], one.clip[3]);
		if (keep) one.live = made;
		return made;
	}
}

private enum Kind {
	GROUP;
	COLOR;
	PICTURE;
	TILES;
	WORDS;
	BATCH;
	CANVAS;
}

private typedef Like = {
	var kind:Kind;
	var name:Int;
	var x:Float;
	var ?y:Float;
	var ?scaleX:Float;
	var ?rotation:Float;
	var ?pivotX:Float;
	var ?alpha:Float;
	var ?visible:Bool;
	var ?blend:BlendMode;
	var ?color:Int;
	var ?picture:Int;
	/** Tiles, letters or parts, none where it is below 0. **/
	var ?parts:Array<Int>;
	var ?leaning:Float;
	var ?width:Int;
	var ?height:Int;
	var ?clip:Array<Int>;
	var ?mask:Like;
	var ?filtered:Bool;
	var ?cached:Bool;
	var ?kids:Array<Like>;
	var ?live:DisplayObject;
}
