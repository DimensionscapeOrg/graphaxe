package cases.build;

import gx.build.BuildCondition;
import gx.build.BuildCondition.BuildToken;
import utest.Assert;
import utest.Test;

class BuildConditionTest extends Test
{
	public function testCombineDeduplicatesTokensAndPreservesOrder():Void
	{
		var left = BuildCondition.both(
			[BuildToken.WINDOWS, BuildToken.DEBUG, BuildToken.WINDOWS],
			[BuildToken.HTML5]
		);
		var right = BuildCondition.both(
			[BuildToken.DEBUG, BuildToken.CPP, BuildToken.HTML5],
			[BuildToken.HTML5, BuildToken.NEKO]
		);

		var combined = BuildCondition.combine(left, right);

		Assert.same([BuildToken.WINDOWS, BuildToken.DEBUG, BuildToken.CPP, BuildToken.HTML5], combined.ifTokens);
		Assert.same([BuildToken.HTML5, BuildToken.NEKO], combined.unlessTokens);
	}

	public function testCloneCreatesIndependentTokenArrays():Void
	{
		var original = BuildCondition.both([BuildToken.DEBUG], [BuildToken.HTML5]);
		var clone = BuildCondition.clone(original);

		original.ifTokens.push(BuildToken.WINDOWS);
		original.unlessTokens.push(BuildToken.CPP);

		Assert.same([BuildToken.DEBUG], clone.ifTokens);
		Assert.same([BuildToken.HTML5], clone.unlessTokens);
	}

	public function testIsActiveRequiresAllIfTokensAndRejectsUnlessTokens():Void
	{
		var condition = BuildCondition.both([BuildToken.WINDOWS, BuildToken.DEBUG], [BuildToken.HTML5]);
		var activeTokens:Map<String, Bool> = [
			BuildToken.WINDOWS => true,
			BuildToken.DEBUG => true
		];

		Assert.isTrue(BuildCondition.isActive(condition, activeTokens));

		activeTokens.set(BuildToken.HTML5, true);
		Assert.isFalse(BuildCondition.isActive(condition, activeTokens));

		activeTokens.remove(BuildToken.HTML5);
		activeTokens.remove(BuildToken.DEBUG);
		Assert.isFalse(BuildCondition.isActive(condition, activeTokens));
	}

	public function testAttributeFormattingReturnsNullForEmptyConditions():Void
	{
		var condition = BuildCondition.both(
			[BuildToken.WINDOWS, BuildToken.WINDOWS, BuildToken.DEBUG],
			[BuildToken.HTML5, BuildToken.HTML5]
		);

		Assert.equals("windows debug", BuildCondition.toIfAttribute(condition));
		Assert.equals("html5", BuildCondition.toUnlessAttribute(condition));
		Assert.isNull(BuildCondition.toIfAttribute(BuildCondition.both([], [])));
		Assert.isNull(BuildCondition.toUnlessAttribute(null));
	}

	public function testAnyUnlessTokenIsEnoughForLimeToo():Void
	{
		var tokens = [BuildToken.HTML5, BuildToken.ANDROID, BuildToken.IOS];
		Assert.equals("html5 || android || ios", BuildCondition.toUnlessAttribute(BuildCondition.unlessAny(tokens)));
		var combined = BuildCondition.combine(BuildCondition.unless(BuildToken.HTML5), BuildCondition.unless(BuildToken.ANDROID));
		Assert.equals("html5 || android", BuildCondition.toUnlessAttribute(combined));
		Assert.equals("windows debug", BuildCondition.toIfAttribute(BuildCondition.whenAll([BuildToken.WINDOWS, BuildToken.DEBUG])));
	}
}
