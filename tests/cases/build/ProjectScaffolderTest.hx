package cases.build;

import gx.tools.build.internal.BuildError;
import gx.tools.build.internal.ProjectScaffolder;
import gx.tools.build.internal.ResolvedProject;
import sys.FileSystem;
import sys.io.File;
import utest.Assert;
import utest.Test;

/** What `graphaxe create` and `graphaxe init` write, and what they leave alone. */
class ProjectScaffolderTest extends Test
{
	private var directory:String;

	public function setup():Void
	{
		directory = support.TemporaryFolder.make("scaffold");
	}

	public function teardown():Void
	{
		support.TemporaryFolder.delete(directory);
	}

	public function testANewRepositoryIsFilledIn():Void
	{
		FileSystem.createDirectory(directory + "/.git");
		File.saveContent(directory + "/LICENSE", "mine");
		ProjectScaffolder.init(directory);
		Assert.isTrue(FileSystem.exists(directory + "/Graphaxe.hx"));
		Assert.isTrue(FileSystem.exists(directory + "/src/Main.hx"));
		Assert.equals("mine", File.getContent(directory + "/LICENSE"));
	}

	public function testNothingIsWrittenOverWithoutForce():Void
	{
		File.saveContent(directory + "/README.md", "mine");
		var message = "";
		try
		{
			ProjectScaffolder.init(directory);
		}
		catch (error:BuildError)
		{
			message = error.message;
		}
		Assert.stringContains("README.md", message);
		Assert.equals("mine", File.getContent(directory + "/README.md"));
		Assert.isFalse(FileSystem.exists(directory + "/Graphaxe.hx")); // all or nothing

		ProjectScaffolder.init(directory, true);
		Assert.notEquals("mine", File.getContent(directory + "/README.md"));
		Assert.isTrue(FileSystem.exists(directory + "/Graphaxe.hx"));
	}

	public function testWhatABuildMakesIsIgnoredByGit():Void
	{
		ProjectScaffolder.create(directory, "my-game");
		var ignored = File.getContent(directory + "/my-game/.gitignore").split("\n");
		for (path in [ResolvedProject.GENERATED_XML_PATH, ResolvedProject.GENERATED_SOURCE_PATH, ResolvedProject.CACHE_PATH, ResolvedProject.TEXTURE_BUILD_PATH, "bin/"])
		{
			Assert.contains("**/" + path.split("/")[0] + "/", ignored);
		}
	}
}
