package cases.rendering;

import gx._internal.lime.rendering.GLRenderContext;
import gx.display.Image;
import gx.display.Mesh;
import gx.display.MeshBatch;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.rendering.BatchProcessor;
import gx.rendering.IndexData;
import gx.rendering.Material;
import gx.rendering.Painter;
import gx.rendering.Projection3D;
import gx.rendering.VertexData;
import gx.runtime.Viewport;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import lime.graphics.opengl.GL;
import support.PictureFixture;
import support.RetainedAllocationFaults;
import utest.Assert;
import utest.Test;

/** Only what is not as it was in the last frame is sent to the graphics card, and what is drawn is the same. */
@:access(lime.graphics.opengl.GL)
@:access(gx._internal.lime.rendering.GLRenderContext)
class GeometryUploadWebGlTest extends Test {
	#if (js && html5)
	static inline final SIZE = 64;
	/** More than the 2,048 that used to be compared. */
	static inline final MANY = 3000;

	var previous:lime.graphics.WebGLRenderContext;
	var context:Null<GLRenderContext>;
	var painter:Painter;
	var target:RenderTexture;
	var pictures:Array<Texture>;
	/** What was sent since it was last set to 0: corners with what goes with them, and their order. */
	var vertices = 0;
	var order = 0;

	public function setup():Void {
		previous = GL.context;
		context = null;
		pictures = [];
		var canvas = js.Browser.document.createCanvasElement();
		canvas.width = canvas.height = SIZE;
		var native:Dynamic = canvas.getContext("webgl2");
		if (native == null) return;
		var seen = (to:Int, bytes:Int) -> if (to == GL.ELEMENT_ARRAY_BUFFER) order += bytes else vertices += bytes;
		js.Syntax.code("{0}.bufferSubData = (function(gl, was, seen) { return function(to, at, data) { seen(to, data.byteLength); return was.apply(gl, arguments); }; })({0}, {0}.bufferSubData, {1})",
			native, seen);
		GL.context = cast native;
		context = new GLRenderContext();
		painter = new Painter();
		target = new RenderTexture(null, SIZE, SIZE, true, true, 1);
	}

	public function teardown():Void {
		for (picture in pictures) picture.dispose();
		if (context != null) {
			target.dispose();
			context.dispose();
		}
		GL.context = previous;
	}

	public function testOnlyWhatChangedIsSent():Void {
		if (!drawable()) return;
		for (kind in ["separate", "an array", "two arrays"]) {
			var textures = [for (i in 0...4) picture(i)], root = new Sprite(), images = [];
			if (kind != "separate") {
				var families = [for (i in 0...(kind == "an array" ? 1 : 2)) new TextureArrayFamily(kind + i)];
				for (i in 0...4) families[i % families.length].addTexture(textures[i]);
			}
			for (i in 0...MANY) {
				var image = new Image(textures[i % 4]);
				image.x = (i * 7) % (SIZE - 8);
				image.y = (i * 13) % (SIZE - 8);
				// An opaque picture hides what is under it, which isn't drawn then
				image.alpha = 0.5;
				root.addChild(image);
				images.push(image);
			}
			forgetWhatWasSent();
			draw(root);
			Assert.equals(1, painter.stats.drawCalls, kind);
			var corners = MANY * 4 * 32, selectors = MANY * 4 * 4;
			Assert.equals(corners + selectors * (kind == "two arrays" ? 2 : 1), vertices, '$kind: all of it at first');
			draw(root);
			Assert.equals(0, vertices, '$kind: nothing the second time');

			images[0].x++;
			images[MANY - 1].y++;
			draw(root);
			Assert.isTrue(vertices > 0 && vertices <= 2 * 128, '$kind: two pictures moved, and $vertices bytes were sent');
			looksRight(root, '$kind: moved');

			images[1500].texture = textures[(1500 + 1) % 4];
			draw(root);
			Assert.isTrue(vertices > 0 && vertices <= 128 + 32, '$kind: one is another picture, and $vertices bytes were sent');
			looksRight(root, '$kind: another picture');

			// One less at the front: all after it are elsewhere now
			root.removeChild(images[0]);
			draw(root);
			Assert.isTrue(vertices > corners >> 1, '$kind: all that came after it');
			looksRight(root, '$kind: one less');
			for (image in images) image.dispose();
			root.dispose();
		}
	}

	/** What didn't arrive because something failed on the way is sent the next time, though it is the same then. */
	public function testWhatFailedIsSentAgain():Void {
		if (!drawable()) return;
		var textures = [for (i in 0...4) picture(i)], families = [for (i in 0...2) new TextureArrayFamily("pages" + i)], root = new Sprite(), images = [], failed = 0;
		for (i in 0...4) families[i % 2].addTexture(textures[i]);
		for (i in 0...40) {
			var image = new Image(textures[i % 4]);
			image.x = i % 8 * 8;
			image.y = (i >> 3) * 8;
			images.push(image);
			root.addChild(image);
		}
		draw(root);
		Assert.equals(1, painter.stats.drawCalls);
		for (method in ["bindBuffer", "bufferSubData", "bufferData"]) for (cold in [false, true]) for (call in 1...5) {
			// Other corners, layers and arrays for all of them
			for (i => image in images) {
				image.texture = textures[(i + failed + call) % 4];
				image.alpha = 0.6 + 0.1 * (call % 4);
			}
			if (cold) context.forgetGeometryStreams();
			var fault = RetainedAllocationFaults.install(method, call, false), caught:Dynamic = null;
			try draw(root) catch (error:Dynamic) caught = error;
			fault.restore();
			Assert.isTrue(fault.triggered ? caught == fault.error : caught == null);
			if (fault.triggered) failed++;
			draw(root);
			looksRight(root, '$method, $call, ${cold ? "for the first time" : "as it changes"}');
		}
		Assert.isTrue(failed >= 10, '$failed');
		Assert.equals(GL.NO_ERROR, GL.getError());
		root.dispose();
	}

	/** The buffers kept for that have a limit together. What is past it goes out whole, each time, and looks the same. */
	public function testMoreThanMayBeKept():Void {
		if (!drawable()) return;
		var textures = [picture(0), picture(1)], root = new Sprite();
		for (i in 0...100) {
			var image = new Image(textures[i % 2]);
			image.x = (i * 7) % (SIZE - 8);
			image.y = (i * 13) % (SIZE - 8);
			image.alpha = 0.5;
			root.addChild(image);
		}
		draw(root);
		var before = pixels();
		context.forgetGeometryStreams();
		context.streamedFloats = GLRenderContext.MAX_STREAMED_FLOATS;
		for (_ in 0...2) {
			draw(root);
			Assert.equals(100 * 4 * 36, vertices);
			Assert.equals(before, pixels());
		}
		// The corners may be kept, and what goes with them not any more
		context.forgetGeometryStreams();
		context.streamedFloats = GLRenderContext.MAX_STREAMED_FLOATS - 100 * 4 * 8 * 2;
		draw(root);
		draw(root);
		Assert.isTrue(vertices <= 100 * 4 * 4, '$vertices bytes');
		Assert.equals(before, pixels());
		context.forgetGeometryStreams();
		root.dispose();
	}

	/** A mesh of many quads in the usual order needs none of its own, as one of a single quad doesn't. */
	public function testTheUsualOrderIsntSent():Void {
		if (!drawable()) return;
		var texture = picture(0), root = new Sprite(), batch = new MeshBatch(), image = new Image(texture);
		for (i in 0...9) {
			image.x = i % 3 * 10;
			image.y = Std.int(i / 3) * 10;
			batch.addMesh(image);
		}
		root.addChild(new Image(texture));
		root.addChild(batch);
		root.addChild(new Image(texture));
		batch.x = 20;
		root.getChildAt(2).x = 50;
		draw(root);
		Assert.equals(1, painter.stats.drawCalls);
		Assert.equals(0, order);
		looksRight(root, "a batch between two pictures");
		image.dispose();

		// One that isn't in that order brings the order of all of them
		var triangle = shape(texture);
		root.addChild(triangle);
		draw(root);
		Assert.equals(1, painter.stats.drawCalls);
		Assert.equals((11 * 6 + 3) * 2, order);
		looksRight(root, "and a triangle");
		root.dispose();
	}

	/** What was gathered before a mesh in 3D that isn't made of quads keeps its order. */
	public function testAShapeIn3DAfterPictures():Void {
		if (!drawable()) return;
		var texture = picture(0), images = [new Image(texture), new Image(texture)], triangle = shape(texture), processor = new BatchProcessor();
		var projection = new Projection3D().configureRoot(new Sprite(), new Matrix());
		var drawn = (apart:Bool) -> {
			context.beginFrame(new Viewport(0, 0, SIZE, SIZE), new Matrix(), 0, 1, true, target.renderTarget);
			for (i in 0...2) processor.addMesh(images[i], new Matrix(1, 0, 0, 1, i * 20, 0), 1, context);
			if (apart) processor.finish(context);
			processor.addMeshProjected(triangle, new Matrix(1, 0, 0, 1, 0, 30), 1, projection, context);
			processor.finish(context);
			context.endFrame();
			return pixels();
		};
		var alone = drawn(true);
		var rows = [for (row in alone.split("\n")) row.split(" ")];
		for (at in [[4, 4], [24, 4], [10, 35]]) Assert.notEquals("000000", rows[at[1]][at[0]], 'something at $at');
		Assert.equals(alone, drawn(false));
	}

	function drawable():Bool {
		if (context == null) Assert.pass();
		return context != null;
	}

	function picture(seed:Int):Texture {
		var texture = PictureFixture.numbered(8, 8, null, seed + 1).texture();
		pictures.push(texture);
		return texture;
	}

	function shape(texture:Texture):Mesh {
		var corners = new VertexData(), order = new IndexData();
		corners.setNumVertices(3);
		order.setNumIndices(3);
		for (i in 0...3) {
			for (k in 0...8) corners.rawData[i * 8 + k] = [i * 10, i == 1 ? 20 : 0, i / 2, i == 1 ? 1 : 0, 1, 1, 1, 1][k];
			order.rawData[i] = i;
		}
		return new Mesh(corners, order, new Material(texture));
	}

	function draw(root:Sprite):Void {
		vertices = order = 0;
		painter.renderToTarget(root, context, target.renderTarget, SIZE, SIZE, new Matrix(), 1, 0, 1, true);
	}

	function pixels():String {
		var capture = context.captureRenderTarget(target.renderTarget);
		var text = [for (y in 0...SIZE) [for (x in 0...SIZE) StringTools.hex(capture.getPixel32(x, y) & 0xFFFFFF, 6)].join(" ")].join("\n");
		capture.dispose();
		return text;
	}

	/** It is what is drawn when everything is sent. */
	function looksRight(root:Sprite, when:String):Void {
		var seen = pixels();
		forgetWhatWasSent();
		draw(root);
		Assert.isTrue(seen == pixels(), when);
	}

	function forgetWhatWasSent():Void {
		for (handle in context.geometryStreams) {
			handle.stream.invalidate();
			if (handle.selectors != null) handle.selectors.stream.invalidate();
			if (handle.secondarySelectors != null) handle.secondarySelectors.stream.invalidate();
		}
	}
	#end
}
