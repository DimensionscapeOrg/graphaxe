package cases.rendering;

import gx.display.Image;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.rendering.BatchProcessor;
import gx.rendering.IndexData;
import gx.rendering.Material;
import gx.rendering.Projection3D;
import gx.rendering.VertexData;
import gx.display.Mesh;
import support.DrawLedger;
import support.PictureFixture;
import utest.Assert;
import utest.Test;

/** Pictures, and then something in 3D that isn't made of quads, in one draw: the pictures' corners are joined up as they are without it. */
class ProjectedMeshTest extends Test {
	public function testPicturesBeforeATriangleInSpace():Void {
		var texture = PictureFixture.numbered(8, 8).texture(), ledger = new DrawLedger(4, false), batch = new BatchProcessor();
		var data = new VertexData(3), indices = new IndexData(), space = new Sprite();
		for (i in 0...3) data.setPosition(i, i * 10, i % 2 * 10);
		indices.addTriangle(0, 1, 2);
		var triangle = new Mesh(data, indices, new Material(texture)), images = [for (_ in 0...2) new Image(texture)];
		for (i in 0...2) batch.addMesh(images[i], new Matrix(1, 0, 0, 1, i * 20, 0), 1, ledger);
		batch.addMeshProjected(triangle, new Matrix(), 1, new Projection3D().configureRoot(space, new Matrix()), ledger);
		batch.finish(ledger);
		var xs = [for (corner in ledger.corners) corner.numbers[0]];
		Assert.same([0.0, 8, 8, 0, 8, 0, 20, 28, 28, 20, 28, 20, 0, 10, 20], [for (x in xs) Math.round(x)]);
		for (one in images) one.dispose();
		triangle.dispose();
		space.dispose();
		texture.dispose();
	}
}
