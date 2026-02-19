package cases.build;

import gx.assets.AssetManifest;
import gx.build.ProjectSpec.AppSpec;
import gx.build.ProjectSpec.AssetRule;
import gx.tools.build.internal.GeneratedAssetCatalogWriter;
import gx.tools.build.internal.ManifestPipelineBuilder;
import gx.tools.build.internal.PathTools;
import gx.tools.build.internal.ResolvedProject;
import sys.FileSystem;
import sys.io.File;
import utest.Assert;
import utest.Test;

class ManifestPipelineBuilderTest extends Test
{
	public function testStagesManifestRootAndGeneratesSingleCatalogEntry():Void
	{
		var cwd = createTempDirectory("manifest-root");
		var sourceRoot = PathTools.join(cwd, "assets/data");
		PathTools.ensureDirectory(PathTools.join(sourceRoot, "maps"));
		PathTools.ensureDirectory(PathTools.join(sourceRoot, "tmp"));
		File.saveContent(PathTools.join(sourceRoot, "config.json"), "{\"demo\":true}");
		File.saveContent(PathTools.join(sourceRoot, "maps/scene.png"), "png");
		File.saveContent(PathTools.join(sourceRoot, "tmp/skip.bin"), "skip");

		var asset = AssetRule.copy("assets/data", "runtime/data").manifest();
		asset.exclude = ["tmp/**"];

		var resolved = new ResolvedProject();
		resolved.cwd = cwd;
		resolved.app = new AppSpec();
		resolved.app.packageName = "demo";
		resolved.assets.push(asset);

		var outputs = ManifestPipelineBuilder.prepare(resolved);
		Assert.equals(1, outputs.length);

		var stagedRoot = resolved.processedAssetSources.get(asset);
		Assert.isTrue(stagedRoot != null && FileSystem.exists(stagedRoot));
		var manifestPath = PathTools.join(stagedRoot, ManifestPipelineBuilder.MANIFEST_RUNTIME_PATH);
		Assert.isTrue(FileSystem.exists(manifestPath));
		Assert.isFalse(FileSystem.exists(PathTools.join(stagedRoot, "tmp/skip.bin")));

		var manifest = AssetManifest.parse(File.getContent(manifestPath));
		Assert.equals("runtime/data", manifest.logicalRoot);
		Assert.equals("runtime/data", manifest.runtimeRoot);
		Assert.same(["config.json", "maps/scene.png"], manifestEntryPaths(manifest.entries));
		Assert.same(["config.json", "maps"], manifestNodePaths(manifest.children("")));
		Assert.isNull(manifest.entry("tmp/skip.bin"));
		Assert.equals("runtime/data/maps/scene.png", manifest.resolve("maps/scene.png"));

		var generated = GeneratedAssetCatalogWriter.write(resolved);
		var assetsSource = File.getContent(generated[0]);
		var catalogSource = File.getContent(generated[2]);

		Assert.isTrue(assetsSource.indexOf("ManifestRef") >= 0);
		Assert.isTrue(assetsSource.indexOf(":ManifestRef;") >= 0);
		Assert.isTrue(catalogSource.indexOf("\"manifest\"") >= 0);
		Assert.isTrue(catalogSource.indexOf("graphaxe-manifest.json") >= 0);
		Assert.equals(-1, catalogSource.indexOf("runtime/data/config.json"));
		Assert.equals(-1, catalogSource.indexOf("runtime/data/maps/scene.png"));

		deletePath(cwd);
	}

	private static function manifestEntryPaths(entries:Array<gx.assets.AssetManifestEntry>):Array<String>
	{
		var results:Array<String> = [];
		for (entry in entries)
		{
			results.push(entry.logicalPath);
		}
		results.sort(Reflect.compare);
		return results;
	}

	private static function manifestNodePaths(nodes:Array<gx.assets.AssetManifestNode>):Array<String>
	{
		var results:Array<String> = [];
		for (node in nodes)
		{
			results.push(node.path);
		}
		results.sort(Reflect.compare);
		return results;
	}

	private static function createTempDirectory(label:String):String
	{
		var root = PathTools.join(Sys.getCwd(), ".tmp/tests/manifest-pipeline/" + label + "-" + StringTools.replace(Std.string(Date.now().getTime()), ".", "_"));
		deletePath(root);
		PathTools.ensureDirectory(root);
		return root;
	}

	private static function deletePath(path:String):Void
	{
		if (!FileSystem.exists(path)) return;
		if (FileSystem.isDirectory(path))
		{
			for (entry in FileSystem.readDirectory(path))
			{
				deletePath(PathTools.join(path, entry));
			}
			FileSystem.deleteDirectory(path);
		}
		else FileSystem.deleteFile(path);
	}
}
