package cases.geom;

import gx.errors.ArgumentError;
import gx.geom.Polygon;
import utest.Assert;
import utest.Test;

/**
 * Regression coverage for the gx.geom.Polygon.setVertex range guard.
 *
 * The guard was off-by-one versus getVertex and the documented throw: an index
 * equal to numVertices silently APPENDED a vertex instead of raising. The fix
 * uses `index < 0 || index >= numVertices`, matching getVertex.
 */
class PolygonSetVertexTest extends Test
{
	public function testSetVertexRejectsOutOfRange():Void
	{
		var poly = new Polygon([0.0, 0.0, 10.0, 0.0, 10.0, 10.0]); // 3 vertices
		Assert.equals(3, poly.numVertices);

		// In-range write still works.
		poly.setVertex(1, 5.0, 6.0);
		var p = poly.getVertex(1);
		Assert.floatEquals(5.0, p.x);
		Assert.floatEquals(6.0, p.y);

		// index == numVertices must throw and must NOT silently append.
		var threwHigh = false;
		try
		{
			poly.setVertex(3, 99.0, 99.0);
		}
		catch (e:ArgumentError)
		{
			threwHigh = true;
		}
		Assert.isTrue(threwHigh);
		Assert.equals(3, poly.numVertices); // no silent append

		// Negative index must throw too.
		var threwNeg = false;
		try
		{
			poly.setVertex(-1, 1.0, 1.0);
		}
		catch (e:ArgumentError)
		{
			threwNeg = true;
		}
		Assert.isTrue(threwNeg);
		Assert.equals(3, poly.numVertices);
	}
}
