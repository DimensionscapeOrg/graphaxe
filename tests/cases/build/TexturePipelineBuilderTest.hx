package cases.build;

import haxe.Json;
import sys.FileSystem;
import sys.io.File;
import gx.build.ProjectSpec.AssetRule;
import gx.build.ProjectSpec.AssetTextureMode;
import gx.tools.build.internal.BuildError;
import gx.tools.build.internal.PathTools;
import gx.tools.build.internal.ResolvedProject;
import gx.tools.build.internal.TexturePipelineBuilder;
import utest.Assert;
import utest.Test;

class TexturePipelineBuilderTest extends Test
{
	public function testRejectsPackedGeneratedCutTree():Void
	{
		var cwd = createTempDirectory("cut-tree");
		var cutRoot = PathTools.join(cwd, "assets/generated/cuts/demo");
		PathTools.ensureDirectory(cutRoot);
		File.saveContent(PathTools.join(cutRoot, "manifest.json"), Json.stringify({
			atlas: "demo",
			frames: [{
				file: "frame_0.png",
				sourceRect: {x: 0, y: 0, width: 1, height: 1},
				frameRect: {x: 0, y: 0, width: 1, height: 1}
			}],
			animations: { idle: ["frame_0.png"] }
		}, null, "  "));

		assertBuildError(function():Void
		{
			TexturePipelineBuilder.prepare(buildResolved(cwd, AssetRule.texture("assets/generated/cuts/demo", AssetTextureMode.PACKED)));
		}, "split-frame cut tree");

		deletePath(cwd);
	}

	public function testRejectsPackedGraphaxeGeneratedOutput():Void
	{
		var cwd = createTempDirectory("generated-root");
		var generatedRoot = PathTools.join(cwd, "graphaxe-build/texture-build/demo");
		PathTools.ensureDirectory(generatedRoot);
		File.saveContent(PathTools.join(generatedRoot, "texture.png"), "stub");

		assertBuildError(function():Void
		{
			TexturePipelineBuilder.prepare(buildResolved(cwd, AssetRule.texture("graphaxe-build/texture-build/demo", AssetTextureMode.PACKED)));
		}, "GraphAxe-generated output");

		deletePath(cwd);
	}

	public function testAllowsRawGeneratedCutTree():Void
	{
		var cwd = createTempDirectory("raw-cut-tree");
		var cutRoot = PathTools.join(cwd, "assets/generated/cuts/demo");
		PathTools.ensureDirectory(cutRoot);
		File.saveContent(PathTools.join(cutRoot, "manifest.json"), Json.stringify({
			atlas: "demo",
			frames: [],
			animations: {}
		}, null, "  "));

		var outputs = TexturePipelineBuilder.prepare(buildResolved(cwd, AssetRule.texture("assets/generated/cuts/demo", AssetTextureMode.RAW)));
		Assert.equals(0, outputs.length);

		deletePath(cwd);
	}

	private static function buildResolved(cwd:String, asset:AssetRule):ResolvedProject
	{
		var resolved = new ResolvedProject();
		resolved.cwd = cwd;
		resolved.assets.push(asset);
		return resolved;
	}

	private static function createTempDirectory(label:String):String
	{
		var root = PathTools.join(Sys.getCwd(), ".tmp/tests/texture-pipeline/" + label + "-" + StringTools.replace(Std.string(Date.now().getTime()), ".", "_"));
		deletePath(root);
		PathTools.ensureDirectory(root);
		return root;
	}

	private static function assertBuildError(callback:Void->Void, expectedSnippet:String):Void
	{
		var error:BuildError = null;

		try
		{
			callback();
		}
		catch (caught:BuildError)
		{
			error = caught;
		}

		Assert.notNull(error);
		Assert.isTrue(error.message.indexOf(expectedSnippet) >= 0);
		Assert.isTrue(error.message.indexOf("AssetTextureMode.RAW") >= 0);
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
