package cases.build;

import gx.build.BuildCondition;
import gx.build.Define;
import gx.tools.build.internal.ResolvedProject;
import utest.Assert;
import utest.Test;

/**
 * Regression coverage for ResolvedProject.buildActiveTokens.
 *
 * The old add-only token fixpoint never retracted a token, so a define gated
 * `unless B` evaluated before B was activated stayed wrongly active, making
 * the resolved token set depend on define declaration order. The fix recomputes
 * the full set to a true fixpoint, so `unless` is honored regardless of order.
 */
class ActiveTokenResolutionTest extends Test
{
	public function testUnlessIsOrderIndependent():Void
	{
		var a = Define.named("GX_TEST_A", null, BuildCondition.both([], ["GX_TEST_B"]));
		var b = Define.named("GX_TEST_B");

		// A before B: the declaration order that broke the old add-only fixpoint.
		var rp1 = new ResolvedProject();
		rp1.defines = [a, b];
		var t1 = rp1.buildActiveTokens();
		Assert.isFalse(t1.exists("GX_TEST_A"));
		Assert.isTrue(t1.exists("GX_TEST_B"));

		// B before A: must resolve to the same set.
		var rp2 = new ResolvedProject();
		rp2.defines = [b, a];
		var t2 = rp2.buildActiveTokens();
		Assert.isFalse(t2.exists("GX_TEST_A"));
		Assert.isTrue(t2.exists("GX_TEST_B"));
	}

	public function testUnlessAgainstAbsentTokenStaysActive():Void
	{
		var a = Define.named("GX_TEST_A", null, BuildCondition.both([], ["GX_TEST_MISSING"]));
		var rp = new ResolvedProject();
		rp.defines = [a];
		var t = rp.buildActiveTokens();
		Assert.isTrue(t.exists("GX_TEST_A"));
	}
}
