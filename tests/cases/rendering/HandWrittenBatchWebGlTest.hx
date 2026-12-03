package cases.rendering;

import gx._internal.lime.rendering.GLRenderContext;
import gx.display.DisplayObject;
import gx.display.Mesh;
import gx.display.MeshBatch;
import gx.display.Quad;
import gx.display.Sprite;
import gx.rendering.IndexData;
import gx.rendering.Material;
import gx.rendering.Painter;
import gx.rendering.VertexData;
import lime.graphics.opengl.GL;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** A MeshBatch whose vertices and indices are written from outside is drawn as a Mesh of the same is. */
@:access(lime.graphics.opengl.GL)
class HandWrittenBatchWebGlTest extends Test {
	static final USUAL = [0, 1, 2, 0, 2, 3];
	/** Cut in two the other way. */
	static final OTHER = [0, 1, 3, 1, 2, 3];

	public function testTheOrderOfItsIndicesIsSeen():Void {
		var batch = new MeshBatch();
		write(batch, 3, OTHER);
		Assert.isFalse(batch.usesCanonicalQuadIndices());
		write(batch, 3, USUAL);
		Assert.isTrue(batch.usesCanonicalQuadIndices());
		write(batch, 1, OTHER);
		Assert.isFalse(batch.usesCanonicalQuadIndices());
		// What is added doesn't change what is there
		batch.addMesh(new Quad(4, 4));
		Assert.isFalse(batch.usesCanonicalQuadIndices());
		batch.clear();
		batch.addMesh(new Quad(4, 4));
		Assert.isTrue(batch.usesCanonicalQuadIndices());
		// Nothing was said of these, but nothing else has been in it either
		var filled = new MeshBatch();
		fill(filled, 2, OTHER);
		Assert.isFalse(filled.usesCanonicalQuadIndices());
		filled.clear();
		fill(filled, 2, USUAL);
		Assert.isTrue(filled.usesCanonicalQuadIndices());
		filled.clear();
		fill(filled, 2, OTHER);
		Assert.isFalse(filled.usesCanonicalQuadIndices());
		// Added to first, and written over after
		var added = new MeshBatch();
		added.addMesh(new Quad(4, 4));
		Assert.isTrue(added.usesCanonicalQuadIndices());
		write(added, 1, OTHER);
		added.addMesh(new Quad(4, 4));
		Assert.isFalse(added.usesCanonicalQuadIndices());
	}

	#if (js && html5)
	static inline final SIZE = 64;

	public function testDrawnAsAMeshIs():Void {
		var previous = GL.context, canvas = js.Browser.document.createCanvasElement();
		canvas.width = canvas.height = SIZE;
		var native:Dynamic = canvas.getContext("webgl2");
		if (native == null) {
			Assert.pass();
			return;
		}
		GL.context = cast native;
		var context = new GLRenderContext(), painter = new Painter();
		for (quads in 1...4) for (order in [USUAL, OTHER]) for (after in [false, true]) for (batchable in [true, false]) {
			var mesh = new Mesh(new VertexData(0), new IndexData(), new Material()), batch = new MeshBatch();
			batch.batchable = batchable;
			var seen = [for (object in [mesh, (batch : Mesh)]) {
				write(object, quads, order);
				var scene = new Sprite();
				// So that it is gathered with something
				if (after) scene.addChild(new Quad(2, 2, 0xFF0000));
				scene.addChild(object);
				PictureFixture.drawn(painter, context, scene, SIZE, SIZE);
			}];
			Assert.isTrue(seen[0].indexOf("336699") > 0);
			Assert.isTrue(seen[0] == seen[1], '$quads quads as $order, ${after ? "after another" : "alone"}, batchable $batchable');
		}
		context.dispose();
		GL.context = previous;
	}
	#end

	static function write(mesh:Mesh, quads:Int, order:Array<Int>):Void {
		fill(mesh, quads, order);
		mesh.setVertexDataChanged();
		mesh.setIndexDataChanged();
	}

	static function fill(mesh:Mesh, quads:Int, order:Array<Int>):Void {
		var vertices = mesh.vertexData, indices = mesh.indexData;
		vertices.setNumVertices(quads * 4);
		indices.setNumIndices(quads * 6);
		for (quad in 0...quads) {
			var first = quad * 4, corners = [[0, 0], [12, 0], [3, 3], [0, 12]];
			for (i in 0...4) {
				// Bent in, so that where it is cut in two shows
				vertices.setPosition(first + i, 4 + quad * 16 + corners[i][0], 4 + corners[i][1]);
				vertices.setColor(first + i, 0x336699);
				vertices.setAlpha(first + i, 1);
			}
			for (i in 0...6) indices.setIndex(quad * 6 + i, first + order[i]);
		}
	}
}
