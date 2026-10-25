package gx.rendering._internal;

/** Small, bounded capacities for built-in sampler-selection programs. */
@:dox(hide)
class SamplerProgramCapacity
{
	public static function resolve(requested:Int, limit:Int):Int
	{
		if (limit < 2) return limit < 1 ? 1 : limit;
		var required = requested < 2 ? 2 : (requested > limit ? limit : requested);
		var capacity = 2;
		while (capacity < required)
		{
			// The final bucket may be non-power-of-two. Never exceed the profile
			// limit, and avoid overflow before doubling even for an integer limit.
			if (capacity > (limit >> 1)) return limit;
			capacity <<= 1;
		}
		return capacity;
	}
}
