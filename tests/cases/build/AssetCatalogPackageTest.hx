package cases.build;

import gx.build.ProjectSpec.AppSpec;
import gx.build.ProjectSpec.AssetCatalogSpec;
import gx.tools.build.internal.ResolvedProject;
import utest.Assert;
import utest.Test;

/**
 * Regression coverage for the generated asset catalog's default package.
 *
 * Without a configured package it was `<app package>.assets`, and the app package falls back to the main class
 * name. A project named `Main` got `Main.assets`, which Haxe reads as a field of the `Main` class, so the
 * generated runtime helper failed to compile.
 */
class AssetCatalogPackageTest extends Test
{
	public function testDefaultPackageIsAValidHaxePackage():Void
	{
		Assert.equals("main.assets", resolved("Main").getAssetCatalogPackage());
		Assert.equals("com.example.myGame.assets", resolved("com.Example.MyGame").getAssetCatalogPackage());
		// A package that was already valid keeps its exact spelling, so existing imports still resolve.
		Assert.equals("com.example.myGame.assets", resolved("com.example.myGame").getAssetCatalogPackage());
		Assert.equals("_3d.my_game.assets", resolved("3d.my-game").getAssetCatalogPackage());
		Assert.equals("class_.assets", resolved("Class").getAssetCatalogPackage());
		Assert.equals("app.assets", resolved("").getAssetCatalogPackage());
	}

	public function testConfiguredPackageIsKept():Void
	{
		var project = resolved("Main");
		project.assetCatalog = new AssetCatalogSpec();
		project.assetCatalog.packageName = "sample.assets";
		Assert.equals("sample.assets", project.getAssetCatalogPackage());
	}

	static function resolved(packageName:String):ResolvedProject
	{
		var project = new ResolvedProject();
		project.app = new AppSpec();
		project.app.packageName = packageName;
		return project;
	}
}
