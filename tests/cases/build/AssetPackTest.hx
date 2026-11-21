package cases.build;

import gx.assets.BytesAssetSource;
import gx.assets._internal.AssetPackIndex;
import gx.assets._internal.FileAssetSource;
import gx.build.BuildCondition;
import gx.build.ProjectSpec.AppSpec;
import gx.build.ProjectSpec.AssetRule;
import gx.build.ProjectSpec.WindowSpec;
import gx.textures.Ktx2Reader;
import gx.tools.build.internal.AssetPackBuilder;
import gx.tools.build.internal.GeneratedAssetCatalogWriter;
import gx.tools.build.internal.LimeXmlExporter;
import gx.tools.build.internal.PathTools;
import gx.tools.build.internal.ResolvedProject;
import haxe.io.Bytes;
import support.Ktx2Fixture;
import sys.io.File;
import utest.Assert;
import utest.Test;

class AssetPackTest extends Test
{
	public function testDeterministicBuildAndLooseMode():Void
	{
		var project = fixture();
		AssetPackBuilder.prepare(project, "windows", project.buildActiveTokens("windows"));
		Assert.equals(0, project.assetPacks.length);
		Assert.isTrue(exportedPaths(project).contains("boot"));
		var looseRefs = File.getContent(GeneratedAssetCatalogWriter.write(project)[0]);

		prepare(project);
		Assert.equals(2, project.assetPacks.length);
		var paths = exportedPaths(project);
		Assert.contains("_graphaxe/packs/startup.gxpack", paths);
		Assert.contains("_graphaxe/packs/optional.gxpack", paths);
		Assert.contains("loose.txt", paths);
		Assert.isFalse(paths.contains("boot"));
		Assert.isFalse(paths.contains("art"));
		Assert.isFalse(paths.contains("_graphaxe/packs/inactive.gxpack"));
		var generated = GeneratedAssetCatalogWriter.write(project);
		Assert.equals(looseRefs, File.getContent(generated[0]));
		var catalog = File.getContent(generated[2]);
		Assert.isTrue(catalog.indexOf('packedPaths.set("art/ship.ktx2", "_graphaxe/packs/startup.gxpack")') >= 0);

		var pack = project.assetPacks[1];
		Assert.same(["art/ship.ktx2", "boot/empty.bin", "boot/message.txt"], pack.entries);
		var payload = File.getBytes(pack.sourcePath);
		Assert.equals(-1, payload.toHex().indexOf(Bytes.ofString("boot/message.txt").toHex()));
		// Reordering rules still produces the same shipping bytes.
		project.assets.reverse();
		prepare(project);
		Assert.equals(0, payload.compare(File.getBytes(project.assetPacks[1].sourcePath)));
	}

	public function testIndexRejectsTruncatedDuplicateAndOverlappingEntries():Void
	{
		var project = fixture();
		prepare(project);
		var bytes = File.getBytes(project.assetPacks[1].sourcePath);
		Assert.raises(function() new AssetPackIndex(new BytesAssetSource(bytes.sub(0, 6))));
		for (edit in [
			function(value:Bytes) value.set(0, 0),
			function(value:Bytes) value.setInt32(8, 2147483647),
			function(value:Bytes) value.setInt32(12, value.length - 1),
			function(value:Bytes) value.setInt32(28, -1),
			function(value:Bytes) value.setInt32(40, value.getInt32(24)),
			function(value:Bytes) value.blit(32, value, 16, 8),
			function(value:Bytes) value.setInt32(56, value.length + 16)
		])
		{
			var corrupt = bytes.sub(0, bytes.length);
			edit(corrupt);
			Assert.raises(function() new AssetPackIndex(new BytesAssetSource(corrupt)));
		}
	}

	public function testPackedKtx2SupportsBoundedFileReads():Void
	{
		var project = fixture();
		prepare(project);
		var pack = project.assetPacks[1];
		var source = new FileAssetSource(pack.sourcePath);
		var index = new AssetPackIndex(source);
		Assert.raises(function() index.open(source, "missing.ktx2"));
		var slice = index.open(source, "art/ship.ktx2");
		Assert.isTrue(slice.streaming);
		Assert.raises(function() slice.readAt(slice.length, Bytes.alloc(1), 0, 1));
		var ktx = new Ktx2Reader(slice);
		var row = Bytes.alloc(32);
		ktx.readRows(0, 2, 1, row);
		Assert.equals(65, row.get(1));
		slice.close();
		slice.close();
		Assert.raises(function() slice.readAt(0, row, 0, 1));
		Assert.raises(function() source.readAt(0, row, 0, 1));
	}

	public function testPackValidationPreventsUnsupportedTargetsAndCollisions():Void
	{
		var project = fixture();
		Assert.raises(function() AssetPackBuilder.prepare(project, "html5", project.buildActiveTokens("html5", ["asset_packs"])));
		project.assets.push(AssetRule.copy("boot/message.txt").pack("duplicate"));
		Assert.raises(function() prepare(project));
		project.assets.pop();
		project.assets.push(AssetRule.copy("boot/message.txt"));
		Assert.raises(function() prepare(project));
		project.assets.pop();
		project.assets.push(AssetRule.copy("loose.txt").pack("../escape"));
		Assert.raises(function() prepare(project));
	}

	public function testDesktopAndDebugConditionsSurviveIntoThePackExports():Void
	{
		var project = fixture();
		project.assets[0].condition = BuildCondition.whenAll(["desktop", "debug"]);
		var excluded = AssetRule.copy("loose.txt", "excluded.txt", BuildCondition.unless("desktop")).pack("startup");
		project.assets.push(excluded);
		var flags = @:privateAccess gx.tools.build.ToolMain.extractCliDefines(["-Dasset_packs", "-debug"]);
		var tokens = project.buildActiveTokens("windows", flags);
		AssetPackBuilder.prepare(project, "windows", tokens);
		var packs = project.assetPacks.filter(function(pack) return pack.entries.contains("boot/message.txt"));
		Assert.equals(1, packs.length);
		Assert.isFalse(Lambda.exists(project.assetPacks, function(pack) return pack.entries.contains("excluded.txt")));
		var xml = Xml.parse(LimeXmlExporter.export(project, false)).firstElement();
		var declarations = [for (node in xml.elementsNamed("assets")) if (node.get("rename") == packs[0].runtimePath) node];
		Assert.equals(1, declarations.length);
		Assert.equals("desktop debug", declarations[0].get("if"));
		Assert.isFalse(exportedPaths(project).contains("boot"));
	}

	private static function fixture():ResolvedProject
	{
		var project = new ResolvedProject();
		project.cwd = PathTools.join(Sys.getCwd(), ".tmp/tests/asset-pack-" + Std.string(Sys.time()) + "-" + Std.random(100000));
		project.app = new AppSpec();
		project.window = new WindowSpec();
		for (directory in ["boot", "art"]) PathTools.ensureDirectory(PathTools.join(project.cwd, directory));
		File.saveContent(PathTools.join(project.cwd, "boot/message.txt"), "hello from the archive");
		File.saveContent(PathTools.join(project.cwd, "boot/empty.bin"), "");
		File.saveContent(PathTools.join(project.cwd, "boot/excluded.txt"), "skip");
		File.saveBytes(PathTools.join(project.cwd, "art/ship.ktx2"), Ktx2Fixture.rgba());
		File.saveContent(PathTools.join(project.cwd, "optional.txt"), "optional");
		File.saveContent(PathTools.join(project.cwd, "loose.txt"), "loose");
		var boot = AssetRule.copy("boot").pack("startup");
		boot.exclude = ["excluded.txt"];
		project.assets = [boot, AssetRule.texture("art").pack("startup"), AssetRule.copy("optional.txt").pack("optional"),
			AssetRule.copy("loose.txt"), AssetRule.copy("loose.txt", "inactive.txt", BuildCondition.when("mac")).pack("inactive")];
		return project;
	}

	private static function prepare(project:ResolvedProject):Void
	{
		AssetPackBuilder.prepare(project, "windows", project.buildActiveTokens("windows", ["asset_packs"]));
	}

	private static function exportedPaths(project:ResolvedProject):Array<String>
	{
		return [for (node in Xml.parse(LimeXmlExporter.export(project, false)).firstElement().elementsNamed("assets")) node.get("rename")];
	}

}
