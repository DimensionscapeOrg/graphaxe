package cases.rendering;

import gx._internal.lime.rendering.GLRenderContext;
import gx.display.DisplayObject;
import gx.display.DisplayObjectContainer;
import gx.display.Image;
import gx.display.MeshBatch;
import gx.display.Quad;
import gx.display.Sprite;
import gx.display.TileMap;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.particles.ParticleBatch;
import gx.rendering.Material;
import gx.rendering.Painter;
import gx.rendering.ShaderEffect;
import gx.rendering.ShaderMaterial;
import gx.text.BitmapFont;
import gx.text.TextField;
import gx.text.TextFormat;
import gx.textures.Texture;
import gx.textures.TextureSmoothing;
import gx.textures.Tileset;
import lime.graphics.opengl.GL;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** What is off the screen is left out, and what is on it looks the same as if nothing were. */
@:access(lime.graphics.opengl.GL)
@:access(gx.display)
class OffScreenSkipWebGlTest extends Test {
	#if (js && html5)
	static inline final SIZE = 48;

	var previous:lime.graphics.WebGLRenderContext;
	var context:Null<GLRenderContext>;
	var painter:Painter;
	var picture:Texture;
	var other:Texture;
	var tiles:Tileset;
	var seed = 1;

	public function setup():Void {
		seed = 1;
		previous = GL.context;
		context = null;
		var canvas = js.Browser.document.createCanvasElement();
		canvas.width = canvas.height = SIZE;
		var native:Dynamic = canvas.getContext("webgl2");
		if (native == null) return;
		GL.context = cast native;
		context = new GLRenderContext();
		painter = new Painter();
		picture = PictureFixture.numbered(8, 6).texture();
		other = PictureFixture.numbered(12, 12, null, 3).texture();
		tiles = new Tileset();
		tiles.addTile(1, picture);
	}

	public function teardown():Void {
		if (context != null) {
			picture.dispose();
			other.dispose();
			context.dispose();
		}
		GL.context = previous;
	}

	/** Scenes of everything there is, changed again and again in every way they can be. */
	public function testScenesLookTheSame():Void {
		if (!drawable()) return;
		var skipped = 0;
		for (scene in 0...60) {
			seed = scene * 7919 + 1;
			var all:Array<DisplayObject> = [], root = branch(all, 0);
			for (step in 0...12) {
				painter.skipsUnseen = true;
				var seen = PictureFixture.drawn(painter, context, root, SIZE, SIZE);
				skipped += painter.stats.skippedObjects;
				painter.skipsUnseen = false;
				Assert.equals(PictureFixture.drawn(painter, context, root, SIZE, SIZE), seen, 'scene $scene, step $step');
				for (_ in 0...1 + below(4)) change(all[below(all.length)], all, root);
			}
			root.dispose();
		}
		Assert.isTrue(skipped > 2000, 'Only $skipped objects were skipped');
		Assert.equals(GL.NO_ERROR, GL.getError());
	}

	public function testOnlyWhatIsOnTheScreenIsDrawn():Void {
		if (!drawable()) return;
		// A hundred things, ten across and ten down, each of two parts; nine of them are on the screen
		var field = new Sprite();
		for (i in 0...100) {
			var thing = new Sprite();
			thing.x = (i % 10) * 20 - 60;
			thing.y = Std.int(i / 10) * 20 - 60;
			thing.addChild(new Quad(8, 8, 0xFF0000));
			thing.addChild(new Image(picture));
			field.addChild(thing);
		}
		PictureFixture.drawn(painter, context, field, SIZE, SIZE);
		Assert.equals(91, painter.stats.skippedObjects);
		// The target's own sprite, the field, and the nine with both their parts
		Assert.equals(2 + 9 * 3, painter.stats.drawnObjects);

		// Zoomed in, there are four
		field.scaleX = field.scaleY = 2;
		PictureFixture.drawn(painter, context, field, SIZE, SIZE);
		Assert.equals(96, painter.stats.skippedObjects);

		// Something moved on to the screen is drawn, and something moved off isn't
		field.scaleX = field.scaleY = 1;
		field.getChildAt(0).x = field.getChildAt(0).y = 0;
		PictureFixture.drawn(painter, context, field, SIZE, SIZE);
		Assert.equals(90, painter.stats.skippedObjects);
		cast(field.getChildAt(0), Sprite).getChildAt(0).x = 500;
		PictureFixture.drawn(painter, context, field, SIZE, SIZE);
		Assert.equals(91, painter.stats.skippedObjects);

		field.dispose();
	}

	/** One thing all on the screen says nothing of the next. */
	public function testWhatIsPartlyOnIsLookedThrough():Void {
		if (!drawable()) return;
		var scene = new Sprite(), here = new Sprite(), there = new Sprite();
		scene.addChild(here);
		scene.addChild(there);
		for (i in 0...5) here.addChild(new Quad(4, 4)).x = i * 5;
		for (i in 0...10) there.addChild(new Quad(4, 4)).x = i * 100;
		PictureFixture.drawn(painter, context, scene, SIZE, SIZE);
		Assert.equals(9, painter.stats.skippedObjects);
		// Turned, its corners are off the screen though the box round them isn't
		scene.rotation = Math.PI / 4;
		scene.x = 24;
		for (i in 0...5) here.getChildAt(i).x = -16 + i * 8;
		here.getChildAt(0).x = -40;
		PictureFixture.drawn(painter, context, scene, SIZE, SIZE);
		Assert.isTrue(painter.stats.skippedObjects >= 9);
		scene.dispose();
	}

	/** What an object is made of can bring it on to the screen. */
	public function testWhatGrowsOnToTheScreenIsDrawn():Void {
		if (!drawable()) return;
		var scene = new Sprite(), bar = new Quad(10, 10, 0xFF0000), tile = new Image(picture), batch = new MeshBatch();
		for (child in ([bar, tile, batch] : Array<DisplayObject>)) scene.addChild(child);
		bar.x = -30;
		tile.x = -9;
		tile.y = 30;
		var sharpened = new Material(picture);
		batch.addTexturedQuad(sharpened, 100, 0);
		PictureFixture.drawn(painter, context, scene, SIZE, SIZE);
		Assert.equals(2, painter.stats.skippedObjects);
		tile.x = -12;
		PictureFixture.drawn(painter, context, scene, SIZE, SIZE);
		Assert.equals(3, painter.stats.skippedObjects);

		bar.width = 60;
		PictureFixture.drawn(painter, context, scene, SIZE, SIZE);
		Assert.equals(2, painter.stats.skippedObjects);
		tile.texture = Texture.fromTexture(other, new Rectangle(0, 0, 12, 12));
		tile.width = 20;
		PictureFixture.drawn(painter, context, scene, SIZE, SIZE);
		Assert.equals(1, painter.stats.skippedObjects);
		batch.addTexturedQuad(sharpened, 10, 10);
		PictureFixture.drawn(painter, context, scene, SIZE, SIZE);
		Assert.equals(0, painter.stats.skippedObjects);
		batch.clear();
		bar.width = 10;
		PictureFixture.drawn(painter, context, scene, SIZE, SIZE);
		Assert.equals(1, painter.stats.skippedObjects);
		scene.dispose();
	}

	public function testWhatIsClippedAwayIsNotDrawn():Void {
		if (!drawable()) return;
		var list = new Sprite();
		for (i in 0...10) {
			var row = new Quad(40, 4, 0x00FF00);
			row.y = i * 5;
			list.addChild(row);
		}
		list.clipRect = new Rectangle(0, 0, 40, 12);
		PictureFixture.drawn(painter, context, list, SIZE, SIZE);
		// The last one on is the one it shows half of, and one more that is within two pixels of it
		Assert.equals(7, painter.stats.skippedObjects);
		list.clipRect = null;
		PictureFixture.drawn(painter, context, list, SIZE, SIZE);
		Assert.equals(0, painter.stats.skippedObjects);
		list.dispose();
	}

	public function testWhatCannotBeMeasuredIsAlwaysDrawn():Void {
		if (!drawable()) return;
		var moved = new Image(picture), shader = new ShaderMaterial();
		shader.texture = picture;
		moved.material = shader;
		Assert.equals(DisplayObject.EXTENT_KNOWN, extent(moved));
		shader.effect = new MovingEffect();
		Assert.equals(DisplayObject.EXTENT_ANYWHERE, extent(moved));

		var turned = new Sprite();
		turned.addChild(new Quad(4, 4));
		Assert.equals(DisplayObject.EXTENT_KNOWN, extent(turned));
		turned.rotationY = 0.4;
		Assert.equals(DisplayObject.EXTENT_ANYWHERE, extent(turned));
		turned.rotationY = 0;
		Assert.equals(DisplayObject.EXTENT_KNOWN, extent(turned));

		Assert.equals(DisplayObject.EXTENT_ANYWHERE, extent(new ParticleBatch(picture)));
		var holder = new Sprite();
		holder.addChild(new Quad(4, 4));
		Assert.equals(DisplayObject.EXTENT_KNOWN, extent(holder));
		var map = new TileMap(8, 8, 4, 4);
		holder.addChild(map);
		Assert.equals(DisplayObject.EXTENT_ANYWHERE, extent(holder));
		map.visible = false;
		Assert.equals(DisplayObject.EXTENT_KNOWN, extent(holder));
		map.visible = true;
		holder.filter = new gx.filters.BlurFilter();
		map.removeFromParent();
		Assert.equals(DisplayObject.EXTENT_ANYWHERE, extent(holder));
		holder.filter = null;
		Assert.equals(DisplayObject.EXTENT_KNOWN, extent(holder));

		Assert.equals(DisplayObject.EXTENT_NOWHERE, extent(new Sprite()));
		// Words may not be laid out until they're drawn
		Assert.equals(DisplayObject.EXTENT_ANYWHERE, extent(new TextField(30, 10, "", new TextFormat(BitmapFont.MINI, BitmapFont.NATIVE_SIZE, 0xFFFFFF))));
		holder.dispose();
	}

	/** A crowd in which somebody always moves isn't measured over and over. */
	public function testAChangingCrowdIsSeldomMeasured():Void {
		var crowd = new Sprite();
		for (i in 0...100) crowd.addChild(new Quad(4, 4)).x = i;
		var measured = 0;
		for (frame in 0...120) {
			DisplayObject.__extentFrame++;
			crowd.getChildAt(frame % 100).x += 1;
			if (crowd.__knowExtent()) measured++;
		}
		Assert.isTrue(measured >= 3 && measured <= 5, 'Measured $measured times in 120 frames');
		// Once they stand still, it is
		DisplayObject.__extentFrame += 60;
		Assert.isTrue(crowd.__knowExtent());
		Assert.equals(0.0 + 100 + 4, crowd._extentRight);
		crowd.dispose();
	}

	function drawable():Bool {
		if (context == null) Assert.pass();
		return context != null;
	}

	static function extent(object:DisplayObject):Int {
		DisplayObject.__extentFrame += 100;
		object.__knowExtent();
		return object._extentState;
	}

	function next():Int {
		seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
		return seed >> 8;
	}

	inline function below(n:Int):Int return next() % n;

	inline function between(from:Float, to:Float):Float return from + (to - from) * (next() % 1000) / 1000;

	function branch(all:Array<DisplayObject>, depth:Int):DisplayObjectContainer {
		var made = new Sprite();
		place(made);
		all.push(made);
		for (_ in 0...2 + below(5)) made.addChild(depth < 3 && below(3) > 0 ? branch(all, depth + 1) : leaf(all));
		return made;
	}

	function leaf(all:Array<DisplayObject>):DisplayObject {
		var made:DisplayObject = switch (below(7)) {
			case 0, 1: new Quad(between(1, 20), between(1, 20), next() & 0xFFFFFF);
			case 2, 3: sharp(new Image(below(2) == 0 ? picture : other));
			case 4:
				var batch = new MeshBatch();
				for (_ in 0...below(4)) addTo(batch);
				batch;
			case 5:
				new TextField(30, 10, "abc", new TextFormat(BitmapFont.MINI, BitmapFont.NATIVE_SIZE, 0xFFFFFF));
			case _:
				var map = new TileMap(8, 6, 4, 4);
				map.textureSmoothing = TextureSmoothing.NONE;
				map.addLayer("ground", tiles).setTile(below(4), below(4), 1);
				map;
		}
		place(made);
		all.push(made);
		return made;
	}

	function addTo(batch:MeshBatch):Void {
		var material = new Material(picture);
		material.textureSmoothing = TextureSmoothing.NONE;
		batch.addTexturedQuad(material, between(-40, 40), between(-40, 40), between(0.5, 2), between(0.5, 2));
	}

	function place(object:DisplayObject):Void {
		object.x = between(-60, 60);
		object.y = between(-60, 60);
		if (below(4) == 0) object.rotation = below(3) == 0 ? Math.PI / 2 : between(-3, 3);
		if (below(4) == 0) object.scaleX = between(-2, 2);
		if (below(4) == 0) object.scaleY = between(-2, 2);
		if (below(8) == 0) object.skewX = between(-1, 1);
		if (below(8) == 0) object.pivotX = between(-10, 10);
		if (below(8) == 0) object.clipRect = new Rectangle(between(-20, 5), between(-20, 5), between(1, 30), between(1, 30));
		if (below(10) == 0) object.visible = false;
	}

	function change(object:DisplayObject, all:Array<DisplayObject>, root:DisplayObjectContainer):Void {
		switch (below(14)) {
			case 0, 1: object.x += between(-60, 60);
			case 2: object.y += between(-60, 60);
			case 3: object.rotation += between(-1, 1);
			case 4: object.scaleX = between(-2, 2);
			case 5: object.visible = !object.visible;
			case 6: object.clipRect = object.clipRect != null ? null : new Rectangle(between(-20, 5), between(-20, 5), between(1, 30), between(1, 30));
			case 7: object.transformationMatrix = new Matrix(1, between(-1, 1), between(-1, 1), 1, between(-40, 40), between(-40, 40));
			case 8: object.setTransform2D(between(-60, 60), between(-60, 60), 0, 1, 1, 0, 0);
			case 9:
				// Somewhere else in the scene
				var to = Std.downcast(all[below(all.length)], DisplayObjectContainer);
				if (object != root && to != null && !Std.isOfType(to, TextField) && !(Std.isOfType(object, DisplayObjectContainer) && cast(object, DisplayObjectContainer).contains(to)))
					to.addChildAt(object, below(to.numChildren + 1));
			case 10: object.alpha = below(3) / 2;
			case 11:
				if (object.parent != null) object.parent.sortChildren((a, b) -> a.y < b.y ? -1 : a.y > b.y ? 1 : 0);
			case 12:
				// What it is made of
				if (Std.isOfType(object, Image)) cast(object, Image).texture = below(2) == 0 ? picture : other;
				else if (Std.isOfType(object, Quad)) object.width = between(1, 40);
				else if (Std.isOfType(object, MeshBatch)) below(3) == 0 ? cast(object, MeshBatch).clear() : addTo(cast object);
				else if (Std.isOfType(object, TextField)) cast(object, TextField).text = below(2) == 0 ? "" : "wider words";
				else object.pivotY = between(-10, 10);
			case _:
				if (object.parent != null && object != root && below(2) == 0) object.parent.setChildIndex(object, 0);
				else object.skewY = between(-1, 1);
		}
	}

	static function sharp(image:Image):Image {
		image.textureSmoothing = TextureSmoothing.NONE;
		return image;
	}
	#end
}

private class MovingEffect extends ShaderEffect {
	public function new() super("cases.rendering.OffScreenSkipWebGlTest.moving");

	override public function getVertexSource():Null<String> return "moving";
}
