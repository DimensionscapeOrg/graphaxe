package cases.build;

import gx.build.Project;
import gx.build.ProjectSpec.AssetRule;
import gx.tools.build.internal.PathTools;
import gx.tools.build.internal.ProjectProviderDiscovery.DiscoveredProjectProvider;
import gx.tools.build.internal.ProjectProviderDiscovery.ProjectProviderKind;
import gx.tools.build.internal.ProjectResolver;
import sys.FileSystem;
import utest.Assert;
import utest.Test;

/**
 * Asset roots are checked when the build prepares assets, after the prebuild hooks, so a hook can create a root
 * (generated or cooked content) on a fresh checkout.
 */
class AssetSourceValidationTest extends Test
{
	public function testMissingAssetRootResolvesAndFailsOnlyAtValidation():Void
	{
		var cwd = createTempDirectory("missing-root");
		PathTools.ensureDirectory(PathTools.join(cwd, "src"));
		var spec = Project.named("demo.Main").source("src").asset(AssetRule.copy("generated")).done();
		var resolved = ProjectResolver.resolve(cwd, provider(cwd), spec);
		Assert.notNull(resolved);
		Assert.raises(() -> ProjectResolver.validateAssetSources(resolved));

		// What a prebuild hook would do
		PathTools.ensureDirectory(PathTools.join(cwd, "generated"));
		ProjectResolver.validateAssetSources(resolved);
		Assert.pass();
	}

	public function testExternalAssetRootsAreNotChecked():Void
	{
		var cwd = createTempDirectory("external-root");
		PathTools.ensureDirectory(PathTools.join(cwd, "src"));
		var spec = Project.named("demo.Main").source("src").asset(AssetRule.external("downloaded")).done();
		var resolved = ProjectResolver.resolve(cwd, provider(cwd), spec);
		ProjectResolver.validateAssetSources(resolved);
		Assert.pass();
	}

	private static function provider(cwd:String):DiscoveredProjectProvider
	{
		return new DiscoveredProjectProvider(ProjectProviderKind.INLINE_ENTRY, "demo.Main", null, PathTools.join(cwd, "src"));
	}

	private static function createTempDirectory(label:String):String
	{
		var root = PathTools.join(Sys.getCwd(), ".tmp/tests/asset-source-validation/" + label + "-" + StringTools.replace(Std.string(Date.now().getTime()), ".", "_"));
		deletePath(root);
		PathTools.ensureDirectory(root);
		return root;
	}

	private static function deletePath(path:String):Void
	{
		if (!FileSystem.exists(path)) return;
		if (FileSystem.isDirectory(path))
		{
			for (entry in FileSystem.readDirectory(path)) deletePath(PathTools.join(path, entry));
			FileSystem.deleteDirectory(path);
		}
		else FileSystem.deleteFile(path);
	}
}
