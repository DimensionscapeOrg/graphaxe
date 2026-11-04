package cases.build;

import gx.tools.build.internal.WindowsTestLaunch;
import utest.Assert;
import utest.Test;

/**
 * `graphaxe test windows` builds with Lime and starts the executable by its full path:
 * Lime starts it by its bare name through cmd, which fails wherever
 * `NoDefaultCurrentDirectoryInExePath` is set.
 */
class WindowsTestLaunchTest extends Test
{
	public function testNativeWindowsBuildsLaunchByFullPath():Void
	{
		Assert.isTrue(WindowsTestLaunch.applies("windows", [], "Windows"));
		Assert.isTrue(WindowsTestLaunch.applies("Windows", ["-debug", "-D", "telemetry"], "Windows"));
		// Flags after -args belong to the app, not to Lime.
		Assert.isTrue(WindowsTestLaunch.applies("windows", ["-args", "-hl"], "Windows"));
	}

	public function testOtherTargetsAndHostsKeepLimeTest():Void
	{
		Assert.isFalse(WindowsTestLaunch.applies("html5", [], "Windows"));
		Assert.isFalse(WindowsTestLaunch.applies("windows", [], "Mac"));
		Assert.isFalse(WindowsTestLaunch.applies("windows", ["-hl"], "Windows"));
		Assert.isFalse(WindowsTestLaunch.applies("windows", ["-neko"], "Windows"));
		Assert.isFalse(WindowsTestLaunch.applies(null, [], "Windows"));
		// Overrides that move the executable.
		Assert.isFalse(WindowsTestLaunch.applies("windows", ["--app-path=out"], "Windows"));
		Assert.isFalse(WindowsTestLaunch.applies("windows", ["--app-file=game"], "Windows"));
		Assert.isFalse(WindowsTestLaunch.applies("windows", ["--windows.output-directory=win"], "Windows"));
	}

	public function testAppArgumentsFollowArgsMarker():Void
	{
		Assert.same([], WindowsTestLaunch.appArguments(["-debug"]));
		Assert.same(["--level", "2"], WindowsTestLaunch.appArguments(["-debug", "-args", "--level", "2"]));
		Assert.same(["x"], WindowsTestLaunch.appArguments(["--", "x"]));
	}
}
