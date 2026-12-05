package support;

/** Numbers by lot that are the same on every target and every run. */
class Lot {
	var seed:Int;

	public function new(seed:Int = 1) this.seed = seed & 0x7FFFFFFF;

	/** A whole number from 0, below `n`. **/
	public function below(n:Int):Int {
		// Kept under 2^31 by hand: JavaScript multiplies as floats, and C++ would wrap
		var low = seed & 0xFFFF, high = seed >>> 16;
		seed = (((high * 20077 + low * 16838) & 0x7FFF) * 65536 + low * 20077 + 12345) & 0x7FFFFFFF;
		return (seed >> 8) % n;
	}

	/** From 0 to 1, in thousandths. **/
	public inline function part():Float return below(1001) / 1000;

	public inline function chance(oneIn:Int):Bool return below(oneIn) == 0;

	public inline function pick<T>(from:Array<T>):T return from[below(from.length)];
}
