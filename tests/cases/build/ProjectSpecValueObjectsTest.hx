package cases.build;

import gx.build.BuildCommand;
import gx.build.BuildCommand.BuildEnvironmentVariable;
import gx.build.BuildCommand.BuildHookPhase;
import gx.build.BuildCondition;
import gx.build.BuildCondition.BuildToken;
import gx.build.ProjectSpec;
import gx.build.ProjectSpec.AppSpec;
import gx.build.ProjectSpec.AssetAtlasMode;
import gx.build.ProjectSpec.AssetBundleSpec;
import gx.build.ProjectSpec.AssetCatalogSpec;
import gx.build.ProjectSpec.AssetCatalogMode;
import gx.build.ProjectSpec.AssetDecoderSource;
import gx.build.ProjectSpec.AssetDecoderSpec;
import gx.build.ProjectSpec.AssetPackaging;
import gx.build.ProjectSpec.AssetRule;
import gx.build.ProjectSpec.AssetTextureMode;
import gx.build.ProjectSpec.AssetTextureSpec;
import gx.build.ProjectSpec.GraphaxeMainLoopSpec;
import gx.build.ProjectSpec.GraphaxeRuntimeSpec;
import gx.build.ProjectSpec.HaxeFlag;
import gx.build.ProjectSpec.LibrarySpec;
import gx.build.ProjectSpec.NativeLibrarySpec;
import gx.build.ProjectSpec.PackedTextureProfile;
import gx.build.ProjectSpec.RawLimePassthrough;
import gx.build.ProjectSpec.TargetRule;
import gx.build.ProjectSpec.WindowSpec;
import gx.rendering.AntialiasMode;
import gx.rendering.GraphicsProfile;
import gx.runtime.FrameMetricsMode;
import gx.runtime.MainLoopMode;
import gx.runtime.MainLoopProfile;
import gx.runtime.VSyncMode;
import gx.utils.ScaleMode;
import gx.utils.StageAlign;
import utest.Assert;
import utest.Test;

class ProjectSpecValueObjectsTest extends Test
{
	public function testBuildCommandHelpersCloneArgsAndCondition():Void
	{
		var args = ["--watch"];
		var condition = BuildCondition.when(BuildToken.DEBUG);
		var prebuild = BuildCommand.prebuild("node", args, "tools", condition);
		var postbuild = BuildCommand.postbuild("node", args, null, condition);

		args.push("--prod");
		condition.ifTokens.push(BuildToken.HTML5);

		Assert.equals("node", prebuild.command);
		Assert.same(["--watch"], prebuild.args);
		Assert.equals("tools", prebuild.cwd);
		Assert.equals(BuildHookPhase.PREBUILD, prebuild.phase);
		Assert.same([BuildToken.DEBUG], prebuild.condition.ifTokens);

		Assert.equals("node", postbuild.command);
		Assert.same(["--watch"], postbuild.args);
		Assert.isNull(postbuild.cwd);
		Assert.equals(BuildHookPhase.POSTBUILD, postbuild.phase);
		Assert.same([BuildToken.DEBUG], postbuild.condition.ifTokens);
	}

	public function testProjectSpecHelperFactoriesCopyInputsAndExposeDefaults():Void
	{
		var libraryCondition = BuildCondition.when(BuildToken.CPP);
		var flagCondition = BuildCondition.when(BuildToken.HTML5);
		var assetCondition = BuildCondition.when(BuildToken.WINDOWS);
		var nativeCondition = BuildCondition.when(BuildToken.NEKO);
		var includes = ["textures/**"];
		var excludes = ["textures/tmp/**"];

		var library = LibrarySpec.haxelib("format", "vendor/format", "1.0.0", libraryCondition);
		var flag = HaxeFlag.named("-D", "ci", flagCondition);
		var asset = AssetRule.texture("assets/ui", AssetTextureMode.RAW, "ui", PackedTextureProfile.DESKTOP, assetCondition);
		asset.manifest();
		var bundle = AssetBundleSpec.named("startup", includes, excludes);
		var decoder = AssetDecoderSpec.decode("data/*.json", "demo.Settings", "demo.Settings.fromJson", AssetDecoderSource.BYTES);
		var nativeLibrary = NativeLibrarySpec.named("SDL2", "lime", "native/SDL2", nativeCondition);

		libraryCondition.ifTokens.push(BuildToken.DEBUG);
		flagCondition.ifTokens.push(BuildToken.WINDOWS);
		assetCondition.ifTokens.push(BuildToken.DEBUG);
		nativeCondition.ifTokens.push(BuildToken.DEBUG);
		includes.push("bonus/**");
		excludes.push("scratch/**");

		Assert.equals("format", library.name);
		Assert.equals("vendor/format", library.path);
		Assert.equals("1.0.0", library.version);
		Assert.same([BuildToken.CPP], library.condition.ifTokens);

		Assert.equals("-D", flag.name);
		Assert.equals("ci", flag.value);
		Assert.same([BuildToken.HTML5], flag.condition.ifTokens);

		Assert.equals("assets/ui", asset.source);
		Assert.equals("ui", asset.rename);
		Assert.equals(AssetCatalogMode.MANIFEST, asset.catalogMode);
		Assert.equals(AssetPackaging.COPY, asset.packaging);
		Assert.equals(AssetAtlasMode.AUTO, asset.atlas);
		Assert.notNull(asset.texturePack);
		Assert.equals(AssetTextureMode.RAW, asset.texturePack.mode);
		Assert.equals(PackedTextureProfile.DESKTOP, asset.texturePack.profile);
		Assert.isTrue(asset.texturePack.keepRawFallback);
		Assert.same([BuildToken.WINDOWS], asset.condition.ifTokens);

		Assert.equals("startup", bundle.name);
		Assert.same(["textures/**"], bundle.include);
		Assert.same(["textures/tmp/**"], bundle.exclude);

		Assert.equals("data/*.json", decoder.pattern);
		Assert.equals(AssetDecoderSource.BYTES, decoder.source);
		Assert.equals("demo.Settings", decoder.typeName);
		Assert.equals("demo.Settings.fromJson", decoder.methodPath);

		Assert.equals("SDL2", nativeLibrary.name);
		Assert.equals("lime", nativeLibrary.haxelib);
		Assert.equals("native/SDL2", nativeLibrary.path);
		Assert.same([BuildToken.NEKO], nativeLibrary.condition.ifTokens);
	}

	public function testProjectSpecDefaultsAreInitialized():Void
	{
		var spec = new ProjectSpec();
		var app = new AppSpec();
		var window = new WindowSpec();
		var runtime = new GraphaxeRuntimeSpec();
		var mainLoop = new GraphaxeMainLoopSpec();
		var texture = AssetTextureSpec.simple();
		var catalog = new AssetCatalogSpec();
		var raw = new RawLimePassthrough();
		var target = new TargetRule();
		var environment = new BuildEnvironmentVariable();

		Assert.notNull(spec.app);
		Assert.notNull(spec.window);
		Assert.equals(0, spec.sources.length);
		Assert.equals(0, spec.libraries.length);
		Assert.equals(0, spec.assets.length);
		Assert.equals(0, spec.targets.length);
		Assert.isNull(spec.graphaxe);
		Assert.isNull(spec.raw);

		Assert.equals("bin", app.path);
		Assert.equals(1280, window.width);
		Assert.equals(720, window.height);
		Assert.equals(0x101820, window.background);
		Assert.isTrue(window.resizable);
		Assert.isTrue(window.allowHighDPI);

		Assert.equals(0x101820, runtime.clearColor);
		Assert.floatEquals(1.0, runtime.clearAlpha);
		Assert.equals(AntialiasMode.OFF, runtime.antialiasMode);
		Assert.equals(ScaleMode.NO_SCALE, runtime.scaleMode);
		Assert.equals(StageAlign.TOP_LEFT, runtime.stageAlign);
		Assert.equals(GraphicsProfile.AUTO, runtime.graphicsProfile);
		Assert.isTrue(runtime.allowGraphicsProfileFallback);
		Assert.isNull(runtime.mainLoop);

		Assert.equals(MainLoopMode.HOST_DRIVEN, mainLoop.mode);
		Assert.equals(MainLoopProfile.BALANCED, mainLoop.profile);
		Assert.floatEquals(0.0, mainLoop.targetFrameRate);
		Assert.equals(VSyncMode.OFF, mainLoop.vsyncMode);
		Assert.equals(FrameMetricsMode.RENDER, mainLoop.frameMetricsMode);

		Assert.equals(AssetTextureMode.PACKED, texture.mode);
		Assert.equals(PackedTextureProfile.SMART, texture.profile);
		Assert.isTrue(texture.keepRawFallback);

		Assert.equals(0, catalog.bundles.length);
		Assert.equals(0, catalog.decoders.length);
		Assert.equals(0, raw.xmlLines.length);
		Assert.equals(0, target.libraries.length);
		Assert.equals(0, target.defines.length);
		Assert.equals(0, target.hooks.length);
		Assert.equals("", environment.name);
		Assert.equals("", environment.value);

		Assert.equals("prebuild", BuildHookPhase.PREBUILD);
		Assert.equals("postbuild", BuildHookPhase.POSTBUILD);
		Assert.equals("embed", AssetPackaging.EMBED);
		Assert.equals("copy", AssetPackaging.COPY);
		Assert.equals("external", AssetPackaging.EXTERNAL);
		Assert.equals("typed", AssetCatalogMode.TYPED);
		Assert.equals("manifest", AssetCatalogMode.MANIFEST);
		Assert.equals("auto", AssetAtlasMode.AUTO);
		Assert.equals("force", AssetAtlasMode.FORCE);
		Assert.equals("ignore", AssetAtlasMode.IGNORE);
		Assert.equals("packed", AssetTextureMode.PACKED);
		Assert.equals("raw", AssetTextureMode.RAW);
		Assert.equals("smart", PackedTextureProfile.SMART);
		Assert.equals("mobile", PackedTextureProfile.MOBILE);
		Assert.equals("desktop", PackedTextureProfile.DESKTOP);
		Assert.equals("mobile_and_desktop", PackedTextureProfile.MOBILE_AND_DESKTOP);
		Assert.equals("json", AssetDecoderSource.JSON);
		Assert.equals("text", AssetDecoderSource.TEXT);
		Assert.equals("xml", AssetDecoderSource.XML);
		Assert.equals("bytes", AssetDecoderSource.BYTES);
	}
}
