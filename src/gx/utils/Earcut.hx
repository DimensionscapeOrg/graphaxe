package gx.utils;

/**
 * Earcut polygon triangulation helper used by shape and canvas geometry builders.
 *
 * A port of [mapbox/earcut](https://github.com/mapbox/earcut); see THIRD-PARTY-NOTICES.md.
 */
class Earcut
{
	/**
	 * Triangulates a polygon into triangle indices.
	 *
	 * @param vertices Flattened coordinate array.
	 * @param holes Optional hole start indices in vertex units.
	 * @param dimensions Number of coordinates per vertex, typically `2`.
	 * @return Triangle indices referencing the original vertex order.
	 */
	public static function earcut(vertices:Array<Float>, ?holes:Array<Int>, dimensions:Int = 2):Array<Int>
	{
		var hasHoles = holes != null && holes.length > 0;
		var outerLen = hasHoles ? holes[0] * dimensions : vertices.length;
		var outerNode = linkedList(vertices, 0, outerLen, dimensions, true);
		var triangles:Array<Int> = [];

		if (outerNode == null || outerNode.next == outerNode.prev) return triangles;

		var minX = 0.0;
		var minY = 0.0;
		var invSize = 0.0;

		if (hasHoles)
		{
			outerNode = eliminateHoles(vertices, holes, outerNode, dimensions);
		}

		if (vertices.length > 80 * dimensions)
		{
			minX = Math.POSITIVE_INFINITY;
			minY = Math.POSITIVE_INFINITY;
			var maxX = Math.NEGATIVE_INFINITY;
			var maxY = Math.NEGATIVE_INFINITY;
			var bboxIndex = dimensions;

			while (bboxIndex < outerLen)
			{
				var x = vertices[bboxIndex];
				var y = vertices[bboxIndex + 1];
				if (x < minX) minX = x;
				if (y < minY) minY = y;
				if (x > maxX) maxX = x;
				if (y > maxY) maxY = y;
				bboxIndex += dimensions;
			}

			invSize = Math.max(maxX - minX, maxY - minY);
			invSize = invSize != 0.0 ? 32767.0 / invSize : 0.0;
		}

		earcutLinked(outerNode, triangles, dimensions, minX, minY, invSize, 0);
		return triangles;
	}

	private static function linkedList(data:Array<Float>, start:Int, end:Int, dim:Int, clockwise:Bool):EarcutNode
	{
		var last:EarcutNode = null;

		if (clockwise == (signedArea(data, start, end, dim) > 0.0))
		{
			var i = start;
			while (i < end)
			{
				last = insertNode(Std.int(i / dim), data[i], data[i + 1], last);
				i += dim;
			}
		}
		else
		{
			var i = end - dim;
			while (i >= start)
			{
				last = insertNode(Std.int(i / dim), data[i], data[i + 1], last);
				i -= dim;
			}
		}

		if (last != null && equals(last, last.next))
		{
			removeNode(last);
			last = last.next;
		}

		return last;
	}

	private static function filterPoints(start:EarcutNode, ?end:EarcutNode):EarcutNode
	{
		if (start == null) return start;
		if (end == null) end = start;

		var p = start;
		var again:Bool;
		do
		{
			again = false;

			if (!p.steiner && (equals(p, p.next) || area(p.prev, p, p.next) == 0.0))
			{
				removeNode(p);
				p = end = p.prev;
				if (p == p.next) break;
				again = true;
			}
			else
			{
				p = p.next;
			}
		}
		while (again || p != end);

		return end;
	}

	private static function earcutLinked(ear:EarcutNode, triangles:Array<Int>, dim:Int, minX:Float, minY:Float, invSize:Float, pass:Int):Void
	{
		if (ear == null) return;

		if (pass == 0 && invSize != 0.0) indexCurve(ear, minX, minY, invSize);

		var stop = ear;

		while (ear.prev != ear.next)
		{
			var prev = ear.prev;
			var next = ear.next;

			if (invSize != 0.0 ? isEarHashed(ear, minX, minY, invSize) : isEar(ear))
			{
				triangles.push(prev.i);
				triangles.push(ear.i);
				triangles.push(next.i);

				removeNode(ear);
				ear = next.next;
				stop = next.next;
				continue;
			}

			ear = next;

			if (ear == stop)
			{
				switch (pass)
				{
					case 0:
						earcutLinked(filterPoints(ear), triangles, dim, minX, minY, invSize, 1);
					case 1:
						ear = cureLocalIntersections(filterPoints(ear), triangles);
						earcutLinked(ear, triangles, dim, minX, minY, invSize, 2);
					case 2:
						splitEarcut(ear, triangles, dim, minX, minY, invSize);
					default:
				}

				break;
			}
		}
	}

	private static function isEar(ear:EarcutNode):Bool
	{
		var a = ear.prev;
		var b = ear;
		var c = ear.next;

		if (area(a, b, c) >= 0.0) return false;

		var ax = a.x;
		var ay = a.y;
		var bx = b.x;
		var by = b.y;
		var cx = c.x;
		var cy = c.y;

		var x0 = Math.min(ax, Math.min(bx, cx));
		var y0 = Math.min(ay, Math.min(by, cy));
		var x1 = Math.max(ax, Math.max(bx, cx));
		var y1 = Math.max(ay, Math.max(by, cy));

		var p = c.next;
		while (p != a)
		{
			if (p.x >= x0 && p.x <= x1 && p.y >= y0 && p.y <= y1
				&& pointInTriangleExceptFirst(ax, ay, bx, by, cx, cy, p.x, p.y)
				&& area(p.prev, p, p.next) >= 0.0)
			{
				return false;
			}

			p = p.next;
		}

		return true;
	}

	private static function isEarHashed(ear:EarcutNode, minX:Float, minY:Float, invSize:Float):Bool
	{
		var a = ear.prev;
		var b = ear;
		var c = ear.next;

		if (area(a, b, c) >= 0.0) return false;

		var ax = a.x;
		var ay = a.y;
		var bx = b.x;
		var by = b.y;
		var cx = c.x;
		var cy = c.y;

		var x0 = Math.min(ax, Math.min(bx, cx));
		var y0 = Math.min(ay, Math.min(by, cy));
		var x1 = Math.max(ax, Math.max(bx, cx));
		var y1 = Math.max(ay, Math.max(by, cy));

		var minZ = zOrder(x0, y0, minX, minY, invSize);
		var maxZ = zOrder(x1, y1, minX, minY, invSize);

		var p = ear.prevZ;
		var n = ear.nextZ;

		while (p != null && p.z >= minZ && n != null && n.z <= maxZ)
		{
			if (p.x >= x0 && p.x <= x1 && p.y >= y0 && p.y <= y1 && p != a && p != c
				&& pointInTriangleExceptFirst(ax, ay, bx, by, cx, cy, p.x, p.y)
				&& area(p.prev, p, p.next) >= 0.0)
			{
				return false;
			}
			p = p.prevZ;

			if (n.x >= x0 && n.x <= x1 && n.y >= y0 && n.y <= y1 && n != a && n != c
				&& pointInTriangleExceptFirst(ax, ay, bx, by, cx, cy, n.x, n.y)
				&& area(n.prev, n, n.next) >= 0.0)
			{
				return false;
			}
			n = n.nextZ;
		}

		while (p != null && p.z >= minZ)
		{
			if (p.x >= x0 && p.x <= x1 && p.y >= y0 && p.y <= y1 && p != a && p != c
				&& pointInTriangleExceptFirst(ax, ay, bx, by, cx, cy, p.x, p.y)
				&& area(p.prev, p, p.next) >= 0.0)
			{
				return false;
			}

			p = p.prevZ;
		}

		while (n != null && n.z <= maxZ)
		{
			if (n.x >= x0 && n.x <= x1 && n.y >= y0 && n.y <= y1 && n != a && n != c
				&& pointInTriangleExceptFirst(ax, ay, bx, by, cx, cy, n.x, n.y)
				&& area(n.prev, n, n.next) >= 0.0)
			{
				return false;
			}

			n = n.nextZ;
		}

		return true;
	}

	private static function cureLocalIntersections(start:EarcutNode, triangles:Array<Int>):EarcutNode
	{
		var p = start;
		do
		{
			var a = p.prev;
			var b = p.next.next;

			if (!equals(a, b) && intersects(a, p, p.next, b) && locallyInside(a, b) && locallyInside(b, a))
			{
				triangles.push(a.i);
				triangles.push(p.i);
				triangles.push(b.i);

				removeNode(p);
				removeNode(p.next);
				p = start = b;
			}

			p = p.next;
		}
		while (p != start);

		return filterPoints(p);
	}

	private static function splitEarcut(start:EarcutNode, triangles:Array<Int>, dim:Int, minX:Float, minY:Float, invSize:Float):Void
	{
		var a = start;
		do
		{
			var b = a.next.next;
			while (b != a.prev)
			{
				if (a.i != b.i && isValidDiagonal(a, b))
				{
					var c = splitPolygon(a, b);
					a = filterPoints(a, a.next);
					c = filterPoints(c, c.next);
					earcutLinked(a, triangles, dim, minX, minY, invSize, 0);
					earcutLinked(c, triangles, dim, minX, minY, invSize, 0);
					return;
				}

				b = b.next;
			}

			a = a.next;
		}
		while (a != start);
	}

	private static function eliminateHoles(data:Array<Float>, holeIndices:Array<Int>, outerNode:EarcutNode, dim:Int):EarcutNode
	{
		var queue:Array<EarcutNode> = [];
		var holeCount = holeIndices.length;
		var i = 0;

		while (i < holeCount)
		{
			var start = holeIndices[i] * dim;
			var end = i < holeCount - 1 ? holeIndices[i + 1] * dim : data.length;
			var list = linkedList(data, start, end, dim, false);

			if (list == list.next) list.steiner = true;
			queue.push(getLeftmost(list));
			i++;
		}

		queue.sort(compareXYSlope);

		for (hole in queue)
		{
			outerNode = eliminateHole(hole, outerNode);
		}

		return outerNode;
	}

	private static function compareXYSlope(a:EarcutNode, b:EarcutNode):Int
	{
		if (a.x < b.x) return -1;
		if (a.x > b.x) return 1;
		if (a.y < b.y) return -1;
		if (a.y > b.y) return 1;

		var aSlope = (a.next.y - a.y) / (a.next.x - a.x);
		var bSlope = (b.next.y - b.y) / (b.next.x - b.x);
		if (aSlope < bSlope) return -1;
		if (aSlope > bSlope) return 1;
		return 0;
	}

	private static function eliminateHole(hole:EarcutNode, outerNode:EarcutNode):EarcutNode
	{
		var bridge = findHoleBridge(hole, outerNode);
		if (bridge == null) return outerNode;

		var bridgeReverse = splitPolygon(bridge, hole);
		filterPoints(bridgeReverse, bridgeReverse.next);
		return filterPoints(bridge, bridge.next);
	}

	private static function findHoleBridge(hole:EarcutNode, outerNode:EarcutNode):EarcutNode
	{
		var p = outerNode;
		var hx = hole.x;
		var hy = hole.y;
		var qx = Math.NEGATIVE_INFINITY;
		var m:EarcutNode = null;

		if (equals(hole, p)) return p;

		do
		{
			if (equals(hole, p.next))
			{
				return p.next;
			}
			else if (hy <= p.y && hy >= p.next.y && p.next.y != p.y)
			{
				var x = p.x + (hy - p.y) * (p.next.x - p.x) / (p.next.y - p.y);
				if (x <= hx && x > qx)
				{
					qx = x;
					m = p.x < p.next.x ? p : p.next;
					if (x == hx) return m;
				}
			}

			p = p.next;
		}
		while (p != outerNode);

		if (m == null) return null;

		var stop = m;
		var mx = m.x;
		var my = m.y;
		var tanMin = Math.POSITIVE_INFINITY;
		p = m;

		do
		{
			if (hx >= p.x && p.x >= mx && hx != p.x
				&& pointInTriangle(hy < my ? hx : qx, hy, mx, my, hy < my ? qx : hx, hy, p.x, p.y))
			{
				var tan = Math.abs(hy - p.y) / (hx - p.x);
				if (locallyInside(p, hole)
					&& (tan < tanMin || (tan == tanMin && (p.x > m.x || (p.x == m.x && sectorContainsSector(m, p))))))
				{
					m = p;
					tanMin = tan;
				}
			}

			p = p.next;
		}
		while (p != stop);

		return m;
	}

	private static function sectorContainsSector(m:EarcutNode, p:EarcutNode):Bool
	{
		return area(m.prev, m, p.prev) < 0.0 && area(p.next, m, m.next) < 0.0;
	}

	private static function indexCurve(start:EarcutNode, minX:Float, minY:Float, invSize:Float):Void
	{
		var p = start;
		do
		{
			if (p.z == 0) p.z = zOrder(p.x, p.y, minX, minY, invSize);
			p.prevZ = p.prev;
			p.nextZ = p.next;
			p = p.next;
		}
		while (p != start);

		p.prevZ.nextZ = null;
		p.prevZ = null;
		sortLinked(p);
	}

	private static function sortLinked(list:EarcutNode):EarcutNode
	{
		var inSize = 1;

		while (true)
		{
			var p = list;
			var tail:EarcutNode = null;
			var numMerges = 0;
			list = null;

			while (p != null)
			{
				numMerges++;
				var q = p;
				var pSize = 0;

				for (_ in 0...inSize)
				{
					pSize++;
					q = q.nextZ;
					if (q == null) break;
				}

				var qSize = inSize;
				while (pSize > 0 || (qSize > 0 && q != null))
				{
					var e:EarcutNode;
					if (pSize > 0 && (qSize == 0 || q == null || p.z <= q.z))
					{
						e = p;
						p = p.nextZ;
						pSize--;
					}
					else
					{
						e = q;
						q = q.nextZ;
						qSize--;
					}

					if (tail != null) tail.nextZ = e;
					else list = e;

					e.prevZ = tail;
					tail = e;
				}

				p = q;
			}

			tail.nextZ = null;
			if (numMerges <= 1) return list;
			inSize <<= 1;
		}

		return list;
	}

	private static function zOrder(x:Float, y:Float, minX:Float, minY:Float, invSize:Float):Int
	{
		var ix:Int = Std.int((x - minX) * invSize);
		var iy:Int = Std.int((y - minY) * invSize);

		ix = (ix | (ix << 8)) & 0x00FF00FF;
		ix = (ix | (ix << 4)) & 0x0F0F0F0F;
		ix = (ix | (ix << 2)) & 0x33333333;
		ix = (ix | (ix << 1)) & 0x55555555;

		iy = (iy | (iy << 8)) & 0x00FF00FF;
		iy = (iy | (iy << 4)) & 0x0F0F0F0F;
		iy = (iy | (iy << 2)) & 0x33333333;
		iy = (iy | (iy << 1)) & 0x55555555;

		return ix | (iy << 1);
	}

	private static function getLeftmost(start:EarcutNode):EarcutNode
	{
		var p = start;
		var leftmost = start;

		do
		{
			if (p.x < leftmost.x || (p.x == leftmost.x && p.y < leftmost.y))
			{
				leftmost = p;
			}

			p = p.next;
		}
		while (p != start);

		return leftmost;
	}

	private static function pointInTriangle(ax:Float, ay:Float, bx:Float, by:Float, cx:Float, cy:Float, px:Float, py:Float):Bool
	{
		return (cx - px) * (ay - py) >= (ax - px) * (cy - py)
			&& (ax - px) * (by - py) >= (bx - px) * (ay - py)
			&& (bx - px) * (cy - py) >= (cx - px) * (by - py);
	}

	private static function pointInTriangleExceptFirst(ax:Float, ay:Float, bx:Float, by:Float, cx:Float, cy:Float, px:Float, py:Float):Bool
	{
		return !(ax == px && ay == py) && pointInTriangle(ax, ay, bx, by, cx, cy, px, py);
	}

	private static function isValidDiagonal(a:EarcutNode, b:EarcutNode):Bool
	{
		return a.next.i != b.i
			&& a.prev.i != b.i
			&& !intersectsPolygon(a, b)
			&& ((locallyInside(a, b) && locallyInside(b, a) && middleInside(a, b)
				&& (area(a.prev, a, b.prev) != 0.0 || area(a, b.prev, b) != 0.0))
				|| (equals(a, b) && area(a.prev, a, a.next) > 0.0 && area(b.prev, b, b.next) > 0.0));
	}

	private static function area(p:EarcutNode, q:EarcutNode, r:EarcutNode):Float
	{
		return (q.y - p.y) * (r.x - q.x) - (q.x - p.x) * (r.y - q.y);
	}

	private static function equals(p1:EarcutNode, p2:EarcutNode):Bool
	{
		return p1.x == p2.x && p1.y == p2.y;
	}

	private static function intersects(p1:EarcutNode, q1:EarcutNode, p2:EarcutNode, q2:EarcutNode):Bool
	{
		var o1 = sign(area(p1, q1, p2));
		var o2 = sign(area(p1, q1, q2));
		var o3 = sign(area(p2, q2, p1));
		var o4 = sign(area(p2, q2, q1));

		if (o1 != o2 && o3 != o4) return true;
		if (o1 == 0 && onSegment(p1, p2, q1)) return true;
		if (o2 == 0 && onSegment(p1, q2, q1)) return true;
		if (o3 == 0 && onSegment(p2, p1, q2)) return true;
		if (o4 == 0 && onSegment(p2, q1, q2)) return true;

		return false;
	}

	private static function onSegment(p:EarcutNode, q:EarcutNode, r:EarcutNode):Bool
	{
		return q.x <= Math.max(p.x, r.x) && q.x >= Math.min(p.x, r.x)
			&& q.y <= Math.max(p.y, r.y) && q.y >= Math.min(p.y, r.y);
	}

	private static function sign(value:Float):Int
	{
		return value > 0.0 ? 1 : value < 0.0 ? -1 : 0;
	}

	private static function intersectsPolygon(a:EarcutNode, b:EarcutNode):Bool
	{
		var p = a;
		do
		{
			if (p.i != a.i && p.next.i != a.i && p.i != b.i && p.next.i != b.i && intersects(p, p.next, a, b))
			{
				return true;
			}
			p = p.next;
		}
		while (p != a);

		return false;
	}

	private static function locallyInside(a:EarcutNode, b:EarcutNode):Bool
	{
		return area(a.prev, a, a.next) < 0.0
			? area(a, b, a.next) >= 0.0 && area(a, a.prev, b) >= 0.0
			: area(a, b, a.prev) < 0.0 || area(a, a.next, b) < 0.0;
	}

	private static function middleInside(a:EarcutNode, b:EarcutNode):Bool
	{
		var p = a;
		var inside = false;
		var px = (a.x + b.x) * 0.5;
		var py = (a.y + b.y) * 0.5;

		do
		{
			if ((p.y > py) != (p.next.y > py) && p.next.y != p.y
				&& px < (p.next.x - p.x) * (py - p.y) / (p.next.y - p.y) + p.x)
			{
				inside = !inside;
			}

			p = p.next;
		}
		while (p != a);

		return inside;
	}

	private static function splitPolygon(a:EarcutNode, b:EarcutNode):EarcutNode
	{
		var a2 = new EarcutNode(a.i, a.x, a.y);
		var b2 = new EarcutNode(b.i, b.x, b.y);
		var an = a.next;
		var bp = b.prev;

		a.next = b;
		b.prev = a;

		a2.next = an;
		an.prev = a2;

		b2.next = a2;
		a2.prev = b2;

		bp.next = b2;
		b2.prev = bp;

		return b2;
	}

	private static function insertNode(i:Int, x:Float, y:Float, last:EarcutNode):EarcutNode
	{
		var p = new EarcutNode(i, x, y);

		if (last == null)
		{
			p.prev = p;
			p.next = p;
		}
		else
		{
			p.next = last.next;
			p.prev = last;
			last.next.prev = p;
			last.next = p;
		}

		return p;
	}

	private static function removeNode(p:EarcutNode):Void
	{
		p.next.prev = p.prev;
		p.prev.next = p.next;

		if (p.prevZ != null) p.prevZ.nextZ = p.nextZ;
		if (p.nextZ != null) p.nextZ.prevZ = p.prevZ;
	}

	private static function signedArea(data:Array<Float>, start:Int, end:Int, dim:Int):Float
	{
		var sum = 0.0;
		var i = start;
		var j = end - dim;

		while (i < end)
		{
			sum += (data[j] - data[i]) * (data[i + 1] + data[j + 1]);
			j = i;
			i += dim;
		}

		return sum;
	}
}

@:dox(hide)
private class EarcutNode
{
	public var i:Int;
	public var x:Float;
	public var y:Float;
	public var prev:EarcutNode = null;
	public var next:EarcutNode = null;
	public var z:Int = 0;
	public var prevZ:EarcutNode = null;
	public var nextZ:EarcutNode = null;
	public var steiner:Bool = false;

	public function new(i:Int, x:Float, y:Float)
	{
		this.i = i;
		this.x = x;
		this.y = y;
	}
}
