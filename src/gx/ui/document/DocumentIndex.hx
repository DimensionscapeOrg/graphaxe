package gx.ui.document;

/** Appendable Fenwick index: height changes, prefix sums and viewport lookup are O(log n). */
class DocumentIndex {
	var values:Array<Float> = [];
	var tree:Array<Float> = [0];
	public var length(get, never):Int;
	inline function get_length():Int return values.length;
	public function new() {}
	public function clear():Void { values = []; tree = [0]; }
	/** Rebuild after a width change in O(n), without repeated point updates. */
	public function reset(heights:Array<Float>):Void {
		values = heights;
		tree = [0];
		for (v in heights) tree.push(v);
		for (i in 1...tree.length) {
			var parent = i + (i & -i);
			if (parent < tree.length) tree[parent] += tree[i];
		}
	}
	public function append(height:Float):Void {
		var i = values.length + 1;
		var first = i - (i & -i);
		var subtotal = prefix(i - 1) - prefix(first);
		values.push(height);
		tree.push(subtotal + height);
	}
	public function truncate(length:Int):Void {
		values.resize(length);
		tree.resize(length + 1);
	}
	/** Replace `count` heights at `index` with `inserted`, rebuilding in O(n). */
	public function splice(index:Int, count:Int, inserted:Array<Float>):Void
		reset(values.slice(0, index).concat(inserted).concat(values.slice(index + count)));
	public function height(index:Int):Float return values[index];
	public function update(index:Int, height:Float):Void {
		var delta = height - values[index];
		values[index] = height;
		var i = index + 1;
		while (i < tree.length) { tree[i] += delta; i += i & -i; }
	}
	/** Height of the first count fragments. */
	public function prefix(count:Int):Float {
		var sum = 0.0;
		while (count > 0) { sum += tree[count]; count -= count & -count; }
		return sum;
	}
	public function total():Float return prefix(length);
	/** Fragment containing y, clamped to the document. */
	public function at(y:Float):Int {
		var step = 1;
		while (step <= length >> 1) step <<= 1;
		var index = 0, sum = 0.0;
		while (step > 0) {
			var next = index + step;
			if (next <= length && sum + tree[next] <= y) { index = next; sum += tree[next]; }
			step >>= 1;
		}
		return Std.int(Math.max(0, Math.min(length - 1, index)));
	}
}
