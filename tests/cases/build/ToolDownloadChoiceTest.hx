package cases.build;

import gx.tools.build.internal.ShaderToolProvisioner;
import gx.tools.build.internal.TextureToolProvisioner;
import sys.io.File;
import utest.Assert;
import utest.Test;

/** Which of a release's files is downloaded for each system, by the names the tools publish them under now and did before. */
class ToolDownloadChoiceTest extends Test
{
	private static final GLSLANG:Array<String> = [
		for (system in ["linux-x86_64", "macos-universal", "windows-aarch64", "windows-x86_64"]) for (kind in ["debug", "release"]) for (type in [".tar.gz", ".zip"])
			'glslang-main-$system-$kind$type'
	];

	public function testGlslang():Void
	{
		Assert.equals("glslang-main-windows-x86_64-release.zip", shaderTool("windows", "x64", GLSLANG));
		Assert.equals("glslang-main-windows-aarch64-release.zip", shaderTool("windows", "arm64", GLSLANG));
		Assert.equals("glslang-main-linux-x86_64-release.zip", shaderTool("linux", "x64", GLSLANG));
		Assert.isNull(shaderTool("linux", "arm64", GLSLANG));
		Assert.equals("glslang-main-macos-universal-release.zip", shaderTool("mac", "arm64", GLSLANG));
	}

	public function testGlslangUnderItsOldNames():Void
	{
		var old = ["glslang-master-linux-Debug.zip", "glslang-master-linux-Release.zip", "glslang-master-osx-Release.zip", "glslang-master-windows-Release.zip"];
		Assert.equals("glslang-master-windows-Release.zip", shaderTool("windows", "x64", old));
		Assert.equals("glslang-master-linux-Release.zip", shaderTool("linux", "x64", old));
		Assert.equals("glslang-master-osx-Release.zip", shaderTool("mac", "x64", old));
	}

	public function testCompressonator():Void
	{
		var now = ["compressonatorcli-4.6.0-win64.zip", "compressonatorcli_linux_x86_64_4.6.0.deb", "compressonatorcli_linux_x86_64_4.6.0.tar.gz", "CompressonatorCLI_x64_4.6.0.exe"];
		Assert.equals("compressonatorcli-4.6.0-win64.zip", textureTool(1, "windows", "x64", now));
		Assert.equals("compressonatorcli_linux_x86_64_4.6.0.tar.gz", textureTool(1, "linux", "x64", now));
		Assert.equals("compressonatorcli-4.5.52-Linux.tar.gz", textureTool(1, "linux", "x64", ["compressonatorcli-4.5.52-win64.zip", "compressonatorcli-4.5.52-Linux.tar.gz"]));
		Assert.isNull(textureTool(1, "mac", "arm64", now));
	}

	public function testAstcenc():Void
	{
		var now = [for (system in ["linux-arm64", "linux-x64", "macos-universal", "windows-arm64", "windows-x64"]) 'astcenc-5.7.1-$system.zip'];
		Assert.equals("astcenc-5.7.1-windows-x64.zip", textureTool(0, "windows", "x64", now));
		Assert.equals("astcenc-5.7.1-linux-arm64.zip", textureTool(0, "linux", "arm64", now));
		Assert.equals("astcenc-5.7.1-macos-universal.zip", textureTool(0, "mac", "arm64", now));
	}

	private static function shaderTool(platform:String, architecture:String, names:Array<String>):String
	{
		var tool = @:privateAccess ShaderToolProvisioner.toolSpecs()[0];
		return withManifest("GRAPHAXE_SHADER_TOOL_MANIFEST_DIR", "glslang", names, function(directory)
		{
			var asset = @:privateAccess ShaderToolProvisioner.selectAsset(tool, new ShaderToolHost(platform, architecture),
				ShaderToolProvisioner.loadManifest(directory, tool));
			return asset != null ? asset.name : null;
		});
	}

	private static function textureTool(index:Int, platform:String, architecture:String, names:Array<String>):String
	{
		var tool = @:privateAccess TextureToolProvisioner.toolSpecs()[index];
		return withManifest("GRAPHAXE_TEXTURE_TOOL_MANIFEST_DIR", tool.id, names, function(directory)
		{
			var asset = @:privateAccess TextureToolProvisioner.selectAsset(tool, new TextureToolHost(platform, architecture),
				TextureToolProvisioner.loadManifest(directory, tool));
			return asset != null ? asset.name : null;
		});
	}

	/** Runs `test` with a release that has files of these names. */
	private static function withManifest(variable:String, id:String, names:Array<String>, test:String->String):String
	{
		var directory = support.TemporaryFolder.make("tool-manifest");
		File.saveContent(directory + "/" + id + ".json", haxe.Json.stringify({
			tag_name: "test",
			assets: [for (name in names) {name: name, browser_download_url: "file:///" + name}]
		}));
		var previous = Sys.getEnv(variable);
		Sys.putEnv(variable, directory);
		var result = try test(directory) catch (error:haxe.Exception)
		{
			Assert.fail(error.message);
			null;
		}
		Sys.putEnv(variable, previous);
		support.TemporaryFolder.delete(directory);
		return result;
	}
}
