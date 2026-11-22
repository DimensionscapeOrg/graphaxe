package cases.build;

import gx.tools.build.internal.ApplicationId;
import gx.tools.build.internal.BuildError;
import utest.Assert;
import utest.Test;

/**
 * A mobile build is published under the project's `packageName`. A project that sets none
 * has its main class there, which Android's manifest merge refuses deep in Gradle; the
 * build says so first, and how to set one.
 */
class ApplicationIdTest extends Test
{
	public function testAndroidNeedsDottedJavaStyleSegments():Void
	{
		Assert.isNull(ApplicationId.problem("com.example.game", "android"));
		Assert.isNull(ApplicationId.problem("org.graphaxe.samples.minimal", "android"));
		Assert.isNull(ApplicationId.problem("a.b_2", "Android"));
		Assert.notNull(ApplicationId.problem("Main", "android"));
		Assert.notNull(ApplicationId.problem("", "android"));
		Assert.notNull(ApplicationId.problem(null, "android"));
		Assert.notNull(ApplicationId.problem("com..game", "android"));
		Assert.notNull(ApplicationId.problem("com.2game", "android"));
		Assert.notNull(ApplicationId.problem("com.my-game", "android"));
	}

	public function testIosTakesHyphens():Void
	{
		Assert.isNull(ApplicationId.problem("com.example.my-game", "ios"));
		Assert.notNull(ApplicationId.problem("com.example.my game", "ios"));
	}

	public function testOtherTargetsTakeAnyName():Void
	{
		Assert.isNull(ApplicationId.problem("Main", "windows"));
		Assert.isNull(ApplicationId.problem("Main", "html5"));
		Assert.isNull(ApplicationId.problem("Main", null));
	}

	public function testRequireNamesTheFix():Void
	{
		try
		{
			ApplicationId.require("Main", "android");
			Assert.fail("expected a BuildError");
		}
		catch (error:BuildError)
		{
			Assert.isTrue(error.message.indexOf("packageName") >= 0);
			Assert.isTrue(error.message.indexOf("\"Main\"") >= 0);
		}
		ApplicationId.require("Main", "windows");
		Assert.pass();
	}
}
