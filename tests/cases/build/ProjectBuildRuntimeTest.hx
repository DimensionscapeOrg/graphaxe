package cases.build;

import gx.build.ProjectBuildRuntime;
import gx.build.ProjectBuildRuntimeGenerated;
import lime.app.Application;
import utest.Assert;
import utest.Test;

class ProjectBuildRuntimeTest extends Test
{
	public function testTryApplyDelegatesToGeneratedRuntimeHelperWhenEnabled():Void
	{
		var app:Application = cast { id: "runtime-app" };
		ProjectBuildRuntimeGenerated.reset();

		ProjectBuildRuntime.tryApply(app, "demo.Main");

		Assert.equals(1, ProjectBuildRuntimeGenerated.callCount);
		Assert.isTrue(ProjectBuildRuntimeGenerated.lastApp == app);
		Assert.equals("demo.Main", ProjectBuildRuntimeGenerated.lastMainClassName);
	}
}
