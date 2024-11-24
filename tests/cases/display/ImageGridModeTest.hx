package cases.display;

import gx.display.GridMode;
import gx.display.Image;
import gx.math.Rectangle;
import gx.rendering.VertexData;
import gx.textures.Texture;
import gx.textures.TextureData;
import utest.Assert;
import utest.Test;

private typedef QuadSnapshot = {
	var x:Float;
	var y:Float;
	var width:Float;
	var height:Float;
	var u1:Float;
	var v1:Float;
	var u2:Float;
	var v2:Float;
}

class ImageGridModeTest extends Test
{
	public function testScale9TiledRepeatsCenterRowAndCropsLastTile():Void
	{
		var image = buildImage(10, 4);
		image.gridMode = GridMode.Scale9Tiled(new Rectangle(2.0, 1.0, 6.0, 2.0), false, true);
		image.height = 7.0;

		Assert.equals(60, image.numVertices);
		Assert.equals(90, image.numIndices);
		Assert.isTrue(image.usesCanonicalQuadIndices());

		var quads = snapshotQuads(image.vertexData);
		Assert.equals(15, quads.length);
		assertQuadBandCount(quads, 0.0, 1.0, 3);
		assertQuadBandCount(quads, 1.0, 2.0, 3);
		assertQuadBandCount(quads, 3.0, 2.0, 3);
		assertQuadBandCount(quads, 5.0, 1.0, 3);
		assertQuadBandCount(quads, 6.0, 1.0, 3);

		var partial = findQuad(quads, 2.0, 5.0, 6.0, 1.0);
		Assert.notNull(partial);
		Assert.floatEquals(0.25, partial.v2 - partial.v1);
	}

	public function testScale9TiledRepeatsCenterCellAcrossBothAxes():Void
	{
		var image = buildImage(10, 4);
		image.gridMode = GridMode.Scale9Tiled(new Rectangle(2.0, 1.0, 6.0, 2.0), true, true);
		image.width = 17.0;
		image.height = 7.0;

		Assert.equals(100, image.numVertices);
		Assert.equals(150, image.numIndices);

		var quads = snapshotQuads(image.vertexData);
		Assert.equals(25, quads.length);
		Assert.notNull(findQuad(quads, 14.0, 5.0, 1.0, 1.0));

		var partial = findQuad(quads, 14.0, 5.0, 1.0, 1.0);
		Assert.notNull(partial);
		Assert.floatEquals(0.1, partial.u2 - partial.u1);
		Assert.floatEquals(0.25, partial.v2 - partial.v1);
	}

	private static function buildImage(width:Int, height:Int):Image
	{
		return new Image(new Texture(new TextureData(width, height, null, false)));
	}

	private static function snapshotQuads(vertexData:VertexData):Array<QuadSnapshot>
	{
		var result:Array<QuadSnapshot> = [];
		var raw = vertexData.rawData;
		var stride = VertexData.ELEMENTS_PER_VERTEX;
		var quadCount = Std.int(vertexData.numVertices / 4);

		for (quadIndex in 0...quadCount)
		{
			var offset = quadIndex * 4 * stride;
			var x = raw[offset];
			var y = raw[offset + 1];
			var u1 = raw[offset + 2];
			var v1 = raw[offset + 3];
			var x2 = raw[offset + (stride * 2)];
			var y2 = raw[offset + (stride * 2) + 1];
			var u2 = raw[offset + (stride * 2) + 2];
			var v2 = raw[offset + (stride * 2) + 3];

			result.push({
				x: x,
				y: y,
				width: x2 - x,
				height: y2 - y,
				u1: u1,
				v1: v1,
				u2: u2,
				v2: v2
			});
		}

		return result;
	}

	private static function assertQuadBandCount(quads:Array<QuadSnapshot>, expectedY:Float, expectedHeight:Float, expectedCount:Int):Void
	{
		var count = 0;
		for (quad in quads)
		{
			if (nearlyEquals(quad.y, expectedY) && nearlyEquals(quad.height, expectedHeight))
			{
				count++;
			}
		}

		Assert.equals(expectedCount, count);
	}

	private static function findQuad(quads:Array<QuadSnapshot>, expectedX:Float, expectedY:Float, expectedWidth:Float, expectedHeight:Float):Null<QuadSnapshot>
	{
		for (quad in quads)
		{
			if (nearlyEquals(quad.x, expectedX)
				&& nearlyEquals(quad.y, expectedY)
				&& nearlyEquals(quad.width, expectedWidth)
				&& nearlyEquals(quad.height, expectedHeight))
			{
				return quad;
			}
		}

		return null;
	}

	private static inline function nearlyEquals(a:Float, b:Float):Bool
	{
		return Math.abs(a - b) <= 0.0001;
	}
}
