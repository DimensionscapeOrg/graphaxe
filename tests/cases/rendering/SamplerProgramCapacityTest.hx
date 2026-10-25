package cases.rendering;

import gx.rendering._internal.SamplerProgramCapacity;
import utest.Assert;
import utest.Test;

class SamplerProgramCapacityTest extends Test
{
	public function testSmallBucketsAndTerminalLimits():Void
	{
		Assert.same([2, 4, 4, 8, 8, 8, 8], [for (count in 2...9) SamplerProgramCapacity.resolve(count, 16)]);
		Assert.same([2, 4, 4, 6, 6], [for (count in 2...7) SamplerProgramCapacity.resolve(count, 6)]);
		Assert.equals(3, SamplerProgramCapacity.resolve(3, 3));
		Assert.equals(1, SamplerProgramCapacity.resolve(8, 1));
		Assert.equals(1, SamplerProgramCapacity.resolve(8, 0));
		Assert.equals(2, SamplerProgramCapacity.resolve(-1, 16));
		Assert.equals(16, SamplerProgramCapacity.resolve(99, 16));
		Assert.equals(0x7FFFFFFF, SamplerProgramCapacity.resolve(0x7FFFFFFF, 0x7FFFFFFF));
	}

	public function testEverySupportedCountFitsAnIdempotentBoundedCapacity():Void
	{
		for (limit in 1...257)
		{
			var previous = 0;
			for (count in 1...limit + 1)
			{
				var capacity = SamplerProgramCapacity.resolve(count, limit);
				Assert.isTrue(capacity >= count && capacity <= limit);
				Assert.isTrue(capacity >= previous);
				Assert.equals(capacity, SamplerProgramCapacity.resolve(capacity, limit));
				previous = capacity;
			}
		}
	}
}
