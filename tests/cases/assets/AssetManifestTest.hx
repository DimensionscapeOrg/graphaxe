package cases.assets;

import gx.assets.AssetKind;
import gx.assets.AssetManifest;
import utest.Assert;
import utest.Test;

class AssetManifestTest extends Test
{
	public function testManifestValueObjectDiscoversEntriesAndNodes():Void
	{
		var manifest = AssetManifest.fromDynamic({
			logicalRoot: "ff7-fields/background-layers",
			runtimeRoot: "ff7-fields/background-layers",
			entries: [
				{
					logicalPath: "md1stin/md1stin.png",
					runtimePath: "ff7-fields/background-layers/md1stin/md1stin.png",
					kind: "texture"
				},
				{
					logicalPath: "md1stin/md1stin.json",
					runtimePath: "ff7-fields/background-layers/md1stin/md1stin.json",
					kind: "json"
				},
				{
					logicalPath: "mds5_5/mds5_5.png",
					runtimePath: "ff7-fields/background-layers/mds5_5/mds5_5.png",
					kind: "texture"
				}
			],
			nodes: [
				{path: "", name: "", children: ["md1stin", "mds5_5"]},
				{path: "md1stin", name: "md1stin", children: ["md1stin/md1stin.json", "md1stin/md1stin.png"]},
				{path: "md1stin/md1stin.json", name: "md1stin.json", entryPath: "md1stin/md1stin.json", children: []},
				{path: "md1stin/md1stin.png", name: "md1stin.png", entryPath: "md1stin/md1stin.png", children: []},
				{path: "mds5_5", name: "mds5_5", children: ["mds5_5/mds5_5.png"]},
				{path: "mds5_5/mds5_5.png", name: "mds5_5.png", entryPath: "mds5_5/mds5_5.png", children: []}
			]
		});

		Assert.equals("ff7-fields/background-layers", manifest.logicalRoot);
		Assert.equals("ff7-fields/background-layers", manifest.runtimeRoot);
		Assert.same(["md1stin", "mds5_5"], nodePaths(manifest.children("")));
		Assert.same(["md1stin/md1stin.json", "md1stin/md1stin.png"], entryPaths(manifest.entriesAt("md1stin", true)));
		Assert.equals("ff7-fields/background-layers/mds5_5/mds5_5.png", manifest.resolve("mds5_5/mds5_5.png"));
		Assert.equals(AssetKind.JSON, manifest.entry("md1stin/md1stin.json").kind);
	}
	private static function entryPaths(entries:Array<gx.assets.AssetManifestEntry>):Array<String>
	{
		var results:Array<String> = [];
		for (entry in entries)
		{
			results.push(entry.logicalPath);
		}
		return results;
	}

	private static function nodePaths(nodes:Array<gx.assets.AssetManifestNode>):Array<String>
	{
		var results:Array<String> = [];
		for (node in nodes)
		{
			results.push(node.path);
		}
		return results;
	}
}
