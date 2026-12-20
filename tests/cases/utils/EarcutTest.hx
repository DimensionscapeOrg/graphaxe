package cases.utils;

import gx.utils.Earcut;
import utest.Assert;
import utest.Test;

/**
 * Whatever the triangles are, they have to fill the polygon: together they are as large as it, they turn the same way,
 * and the middle of each is in it. So these tests check that, for polygons that take each path through the algorithm.
 */
class EarcutTest extends Test
{
	private var seed:Int = 1;

	public function testConvexAndConcaveOutlinesAreFilled():Void
	{
		assertFilled([0, 0, 4, 0, 4, 3], null, 1);
		assertFilled([0, 0, 0, 3, 4, 0], null, 1);
		assertFilled([0, 0, 4, 0, 4, 1, 2, 1, 2, 3, 0, 3], null, 4);
		// An arrow head, a spiral and a comb: ears are few, and most corners have something in them
		assertFilled([0, 0, 10, 5, 0, 10, 3, 5], null, 2);
		assertFilled([0, 0, 9, 0, 9, 9, 2, 9, 2, 4, 5, 4, 5, 6, 4, 6, 4, 7, 7, 7, 7, 2, 0, 2], null, 10);
		var comb:Array<Float> = [0, 0];
		for (tooth in 0...12)
		{
			comb = comb.concat([tooth * 2.0, 10, tooth * 2.0 + 1, tooth % 3 + 1]);
		}
		assertFilled(comb.concat([24, 10, 24, 0]), null);
	}

	public function testEitherWindingIsFilledAlike():Void
	{
		var outline = star(30, 40, 100);
		assertFilled(outline, null, 28);
		assertFilled(reversed(outline), null, 28);
	}

	public function testPointsThatAddNothingAreLeftOut():Void
	{
		// On an edge, twice, and the first again at the end
		assertFilled([0, 0, 2, 0, 4, 0, 4, 3, 0, 3], null);
		assertFilled([0, 0, 4, 0, 4, 0, 4, 3, 0, 3], null, 2);
		assertFilled([0, 0, 4, 0, 4, 3, 0, 3, 0, 0], null, 2);
	}

	public function testNothingToFillGivesNoTriangles():Void
	{
		Assert.same([], Earcut.earcut([]));
		Assert.same([], Earcut.earcut([1, 1]));
		Assert.same([], Earcut.earcut([1, 1, 2, 2]));
		Assert.same([], Earcut.earcut([0, 0, 1, 1, 2, 2, 3, 3]));
	}

	public function testHolesStayOpen():Void
	{
		var square:Array<Float> = [0, 0, 20, 0, 20, 20, 0, 20];
		var hole:Array<Float> = [3, 3, 7, 3, 7, 7, 3, 7];
		assertFilled(square.concat(hole), [4], 8);
		assertFilled(square.concat(reversed(hole)), [4], 8);
		assertFilled(reversed(square).concat(hole), [4], 8);
		// Several: over one another, side by side, and in another order than from left to right
		assertFilled(square.concat([12, 3, 16, 3, 14, 7]).concat(hole).concat([3, 12, 7, 12, 5, 16]), [4, 7, 11]);
		assertFilled(square.concat([3, 12, 7, 12, 7, 16, 3, 16]).concat(hole), [4, 8]);
		// In a notch of the outline, where the nearest corner to the left isn't one that can be reached
		assertFilled([0, 0, 20, 0, 20, 20, 0, 20, 0, 12, 8, 11, 0, 10, 14, 13, 14, 14, 16, 13], [7]);
	}

	public function testHolesThatTouchTheOutlineOrEachOtherStayOpen():Void
	{
		var square:Array<Float> = [0, 0, 20, 0, 20, 20, 0, 20];
		assertFilled(square.concat([0, 0, 6, 2, 2, 6]), [4]);
		assertFilled(square.concat([0, 5, 5, 5, 5, 10]), [4]);
		assertFilled(square.concat([5, 5, 10, 5, 10, 10]).concat([5, 5, 10, 12, 5, 12]), [4, 7]);
	}

	public function testManyPointsAreFilledFromWhicheverTheOutlineBegins():Void
	{
		// Over 80 points are looked up by where they are in the box around them all, so the first may be at its edge too
		var outline = star(120, 20, 100);
		var count = Std.int(outline.length / 2);
		for (start in 0...count)
		{
			assertFilled(outline.slice(start * 2).concat(outline.slice(0, start * 2)), null, count - 2);
		}
	}

	public function testManyPointsAreFilledWhereTheFirstIsFarOutAndTheRestReachTowardsIt():Void
	{
		for (side in [-1.0, 1.0])
		{
			for (upright in [false, true])
			{
				// A tip, and across from it a comb whose teeth point at it, inside of what the tip and its neighbours span
				var points:Array<Float> = [100 * side, 0, 0, -50 * side];
				for (tooth in 1...100)
				{
					points = points.concat([(tooth % 2 == 0 ? 60 - 1.2 * Math.abs(tooth - 50) : 0) * side, (tooth - 50) * side]);
				}
				points = points.concat([0, 50 * side]);
				if (upright) points = [for (index in 0...points.length) points[index ^ 1]];
				assertFilled(points, null);
			}
		}
	}

	public function testManyPointsWithHolesAreFilled():Void
	{
		for (_ in 0...10)
		{
			var outline = star(100, 60, 100);
			var points = outline.concat(moved(star(20, 5, 12), -25, 0)).concat(moved(star(30, 5, 12), 25, 5)).concat(moved(star(9, 5, 12), 0, -28));
			assertFilled(points, [100, 120, 150], 100 + 59 + 6 - 2);
		}
	}

	public function testOutlinesThatCrossThemselvesAreSplit():Void
	{
		// Two triangles that meet where the lines cross
		var bowtie = Earcut.earcut([0, 0, 4, 4, 4, 0, 0, 4]);
		Assert.isTrue(bowtie.length > 0 && bowtie.length % 3 == 0);
		for (index in bowtie) Assert.isTrue(index >= 0 && index < 4);
	}

	public function testOtherNumbersOfAPointArePassedOver():Void
	{
		var flat:Array<Float> = [0, 0, 20, 0, 20, 20, 0, 20, 3, 3, 7, 3, 7, 7, 3, 7];
		var deep:Array<Float> = [];
		for (point in 0...8) deep = deep.concat([flat[point * 2], flat[point * 2 + 1], point * 100.0]);
		Assert.same(Earcut.earcut(flat, [4]), Earcut.earcut(deep, [4], 3));
	}

	/** An outline round 0, 0 whose points are from `near` to `far` away, never the same twice. */
	private function star(count:Int, near:Float, far:Float):Array<Float>
	{
		var points:Array<Float> = [];
		for (index in 0...count)
		{
			var angle = index / count * 2 * Math.PI, distance = near + (far - near) * random();
			points.push(Math.cos(angle) * distance);
			points.push(Math.sin(angle) * distance);
		}
		return points;
	}

	private function random():Float
	{
		seed = (seed * 1103 + 12345) % 65521;
		return seed / 65521;
	}

	private static function moved(points:Array<Float>, x:Float, y:Float):Array<Float>
	{
		return [for (index in 0...points.length) points[index] + (index % 2 == 0 ? x : y)];
	}

	private static function reversed(points:Array<Float>):Array<Float>
	{
		var result:Array<Float> = [];
		var index = points.length - 2;
		while (index >= 0)
		{
			result.push(points[index]);
			result.push(points[index + 1]);
			index -= 2;
		}
		return result;
	}

	private function assertFilled(points:Array<Float>, holes:Array<Int>, ?numTriangles:Int, ?pos:haxe.PosInfos):Void
	{
		var triangles = Earcut.earcut(points, holes);
		var rings = (holes == null ? [0] : [0].concat(holes)).concat([Std.int(points.length / 2)]);
		var area = Math.abs(ringArea(points, rings[0], rings[1]));
		for (ring in 1...rings.length - 1) area -= Math.abs(ringArea(points, rings[ring], rings[ring + 1]));

		var filled = 0.0, turned = 0, outside = 0, index = 0;
		while (index < triangles.length)
		{
			var a = triangles[index] * 2, b = triangles[index + 1] * 2, c = triangles[index + 2] * 2;
			var size = ((points[b] - points[a]) * (points[c + 1] - points[a + 1]) - (points[c] - points[a]) * (points[b + 1] - points[a + 1])) / 2;
			if (size < 0) turned++;
			filled += Math.abs(size);
			if (Math.abs(size) > 1e-6
				&& !isInside(points, rings, (points[a] + points[b] + points[c]) / 3, (points[a + 1] + points[b + 1] + points[c + 1]) / 3)) outside++;
			index += 3;
		}
		Assert.floatEquals(area, filled, area * 1e-9, pos);
		Assert.equals(0, outside, pos);
		Assert.isTrue(turned == 0 || turned * 3 == triangles.length, pos);
		if (numTriangles != null) Assert.equals(numTriangles * 3, triangles.length, pos);
	}

	private static function ringArea(points:Array<Float>, from:Int, to:Int):Float
	{
		var sum = 0.0;
		for (index in from...to)
		{
			var next = index + 1 < to ? index + 1 : from;
			sum += points[index * 2] * points[next * 2 + 1] - points[next * 2] * points[index * 2 + 1];
		}
		return sum / 2;
	}

	private static function isInside(points:Array<Float>, rings:Array<Int>, x:Float, y:Float):Bool
	{
		var inside = false;
		for (ring in 0...rings.length - 1)
		{
			for (index in rings[ring]...rings[ring + 1])
			{
				var next = index + 1 < rings[ring + 1] ? index + 1 : rings[ring];
				var ax = points[index * 2], ay = points[index * 2 + 1], bx = points[next * 2], by = points[next * 2 + 1];
				if ((ay > y) != (by > y) && x < (bx - ax) * (y - ay) / (by - ay) + ax) inside = !inside;
			}
		}
		return inside;
	}
}
