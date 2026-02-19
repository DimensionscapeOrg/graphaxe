package cases.build;

import gx.build.BuildCondition;
import gx.build.BuildCondition.BuildToken;
import gx.build.Define;
import utest.Assert;
import utest.Test;

class DefineTest extends Test
{
	public function testNamedClonesItsCondition():Void
	{
		var condition = BuildCondition.when(BuildToken.DEBUG);
		var define = Define.named("feature_x", "enabled", condition);

		condition.ifTokens.push(BuildToken.WINDOWS);

		Assert.equals("feature_x", define.name);
		Assert.equals("enabled", define.value);
		Assert.same([BuildToken.DEBUG], define.condition.ifTokens);
	}

	public function testHelperConstructorsUseExpectedTokenNames():Void
	{
		Assert.equals(BuildToken.TELEMETRY, Define.telemetry().name);
		Assert.equals(BuildToken.TEXTURE_COMPRESSION, Define.textureCompression().name);
		Assert.equals(BuildToken.MULTIWINDOW, Define.multiwindow().name);
		Assert.equals(BuildToken.ADVANCED_STATS, Define.advancedStats().name);

		var openfl = Define.openfl("9.5.0");
		Assert.equals(BuildToken.OPENFL, openfl.name);
		Assert.equals("9.5.0", openfl.value);
	}
}
