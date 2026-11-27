package cases.build;

import gx.build.BuildCommand;
import gx.build.Define;
import gx.build.Project.AssetCatalogBuilder;
import gx.build.Project.GraphaxeRuntimeBuilder;
import gx.build.Project.MainLoopBuilder;
import gx.build.Project.TargetBuilder;
import gx.build.Project.WindowBuilder;
import gx.build.ProjectSpec.AssetBundleSpec;
import gx.build.ProjectSpec.AssetCatalogSpec;
import gx.build.ProjectSpec.AssetDecoderSource;
import gx.build.ProjectSpec.AssetDecoderSpec;
import gx.build.ProjectSpec.AssetRule;
import gx.build.ProjectSpec.GraphaxeRuntimeSpec;
import gx.build.ProjectSpec.HaxeFlag;
import gx.build.ProjectSpec.LibrarySpec;
import gx.build.ProjectSpec.NativeLibrarySpec;
import gx.build.ProjectSpec.TargetRule;
import gx.build.ProjectSpec.WindowSpec;
import gx.build.WindowOrientation;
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

class NestedBuilderTest extends Test
{
	public function testTargetBuilderCollectsValuesAndIgnoresNulls():Void
	{
		var target = new TargetRule();
		var builder = new TargetBuilder(target);
		var library = LibrarySpec.haxelib("format");
		var define = Define.telemetry();
		var flag = HaxeFlag.named("-D", "ci");
		var asset = AssetRule.copy("assets");
		var nativeLibrary = NativeLibrarySpec.named("SDL2");
		var hook = BuildCommand.prebuild("node");

		Assert.isTrue(builder.library(library) == builder);
		Assert.isTrue(builder.libraries([null, library]) == builder);
		Assert.isTrue(builder.define(define) == builder);
		Assert.isTrue(builder.defines([null, define]) == builder);
		Assert.isTrue(builder.haxeflag("-main", "Demo") == builder);
		Assert.isTrue(builder.flag(flag) == builder);
		Assert.isTrue(builder.flags([null, flag]) == builder);
		Assert.isTrue(builder.asset(asset) == builder);
		Assert.isTrue(builder.assets([null, asset]) == builder);
		Assert.isTrue(builder.nativeLibrary(nativeLibrary) == builder);
		Assert.isTrue(builder.nativeLibraries([null, nativeLibrary]) == builder);
		Assert.isTrue(builder.hook(hook) == builder);
		Assert.isTrue(builder.hooks([null, hook]) == builder);
		Assert.isTrue(builder.rawXml("  ") == builder);
		Assert.isTrue(builder.rawXml("<set name=\"foo\" value=\"bar\" />") == builder);

		Assert.equals(2, target.libraries.length);
		Assert.equals(2, target.defines.length);
		Assert.equals(3, target.haxeflags.length);
		Assert.equals("-main", target.haxeflags[0].name);
		Assert.equals(2, target.assets.length);
		Assert.equals(2, target.nativeLibraries.length);
		Assert.equals(2, target.hooks.length);
		Assert.notNull(target.raw);
		Assert.same(["<set name=\"foo\" value=\"bar\" />"], target.raw.xmlLines);
	}

	public function testAssetCatalogBuilderAppendsBundlesAndDecoders():Void
	{
		var catalog = new AssetCatalogSpec();
		var builder = new AssetCatalogBuilder(catalog);
		var extraBundle = AssetBundleSpec.named("extra", ["audio/**"]);
		var extraDecoder = AssetDecoderSpec.decode("data/*.xml", "demo.Layout", "demo.Layout.fromXml", AssetDecoderSource.XML);

		Assert.isTrue(builder.packageName("generated.assets") == builder);
		Assert.isTrue(builder.bundle("startup", ["textures/**"], ["textures/tmp/**"]) == builder);
		Assert.isTrue(builder.bundles([null, extraBundle]) == builder);
		Assert.isTrue(builder.decoder("data/*.json", "demo.Settings", "demo.Settings.fromJson") == builder);
		Assert.isTrue(builder.decoders([null, extraDecoder]) == builder);

		Assert.equals("generated.assets", catalog.packageName);
		Assert.equals(2, catalog.bundles.length);
		Assert.equals("startup", catalog.bundles[0].name);
		Assert.same(["textures/**"], catalog.bundles[0].include);
		Assert.same(["textures/tmp/**"], catalog.bundles[0].exclude);
		Assert.equals("extra", catalog.bundles[1].name);
		Assert.equals(2, catalog.decoders.length);
		Assert.equals(AssetDecoderSource.JSON, catalog.decoders[0].source);
		Assert.equals(AssetDecoderSource.XML, catalog.decoders[1].source);
	}

	public function testWindowAndRuntimeBuildersMutateNestedSpecs():Void
	{
		var window = new WindowSpec();
		var windowBuilder = new WindowBuilder(window);
		var runtime = new GraphaxeRuntimeSpec();
		var runtimeBuilder = new GraphaxeRuntimeBuilder(runtime);

		Assert.isTrue(windowBuilder.size(800, 600) == windowBuilder);
		Assert.isTrue(windowBuilder.position(10, 20) == windowBuilder);
		Assert.isTrue(windowBuilder.background(0x123456) == windowBuilder);
		Assert.isTrue(windowBuilder.fps(144) == windowBuilder);
		Assert.isTrue(windowBuilder.resizable(false) == windowBuilder);
		Assert.isTrue(windowBuilder.allowHighDPI(false) == windowBuilder);
		Assert.isTrue(windowBuilder.depthBuffer(false) == windowBuilder);
		Assert.isTrue(windowBuilder.stencilBuffer(false) == windowBuilder);
		Assert.isTrue(windowBuilder.vsync(true) == windowBuilder);
		Assert.isTrue(windowBuilder.fullscreen(true) == windowBuilder);
		Assert.isTrue(windowBuilder.hidden(true) == windowBuilder);
		Assert.isTrue(windowBuilder.maximized(true) == windowBuilder);
		Assert.isTrue(windowBuilder.minimized(true) == windowBuilder);
		Assert.isTrue(windowBuilder.borderless(true) == windowBuilder);
		Assert.isTrue(windowBuilder.alwaysOnTop(true) == windowBuilder);
		Assert.isTrue(windowBuilder.orientation(WindowOrientation.LANDSCAPE) == windowBuilder);
		Assert.isTrue(windowBuilder.hardware(false) == windowBuilder);
		Assert.isTrue(windowBuilder.antialiasing(8) == windowBuilder);
		Assert.isTrue(windowBuilder.colorDepth(30) == windowBuilder);

		Assert.equals(800, window.width);
		Assert.equals(600, window.height);
		Assert.equals(10, window.x);
		Assert.equals(20, window.y);
		Assert.equals(0x123456, window.background);
		Assert.equals(144, window.fps);
		Assert.isFalse(window.resizable);
		Assert.isFalse(window.allowHighDPI);
		Assert.isFalse(window.depthBuffer);
		Assert.isFalse(window.stencilBuffer);
		Assert.isTrue(window.vsync);
		Assert.isTrue(window.fullscreen);
		Assert.isTrue(window.hidden);
		Assert.isTrue(window.maximized);
		Assert.isTrue(window.minimized);
		Assert.isTrue(window.borderless);
		Assert.isTrue(window.alwaysOnTop);
		Assert.equals("landscape", (window.orientation : String));
		Assert.isFalse(window.hardware);
		Assert.equals(8, window.antialiasing);
		Assert.equals(30, window.colorDepth);

		Assert.isTrue(runtimeBuilder.size(320, 180) == runtimeBuilder);
		Assert.isTrue(runtimeBuilder.clearColor(0x102030) == runtimeBuilder);
		Assert.isTrue(runtimeBuilder.clearAlpha(0.5) == runtimeBuilder);
		Assert.isTrue(runtimeBuilder.contentScaleFactor(2.0) == runtimeBuilder);
		Assert.isTrue(runtimeBuilder.autoClear(false) == runtimeBuilder);
		Assert.isTrue(runtimeBuilder.antialiasing(4) == runtimeBuilder);
		Assert.isTrue(runtimeBuilder.antialiasMode(AntialiasMode.MSAA(4)) == runtimeBuilder);
		Assert.isTrue(runtimeBuilder.scaleMode(ScaleMode.SHOW_ALL) == runtimeBuilder);
		Assert.isTrue(runtimeBuilder.stageAlign(StageAlign.CENTER) == runtimeBuilder);
		Assert.isTrue(runtimeBuilder.graphicsProfile(GraphicsProfile.STANDARD) == runtimeBuilder);
		Assert.isTrue(runtimeBuilder.allowGraphicsProfileFallback(false) == runtimeBuilder);
		Assert.isTrue(runtimeBuilder.mainLoop(function(loop:MainLoopBuilder):Void
		{
			Assert.isTrue(loop.mode(MainLoopMode.FIXED_STEP) == loop);
			Assert.isTrue(loop.profile(MainLoopProfile.PRECISION) == loop);
			Assert.isTrue(loop.targetFrameRate(120) == loop);
			Assert.isTrue(loop.vsyncMode(VSyncMode.ADAPTIVE) == loop);
			Assert.isTrue(loop.frameMetricsMode(FrameMetricsMode.FULL) == loop);
		}) == runtimeBuilder);

		Assert.equals(320, runtime.stageWidth);
		Assert.equals(180, runtime.stageHeight);
		Assert.equals(0x102030, runtime.clearColor);
		Assert.floatEquals(0.5, runtime.clearAlpha);
		Assert.floatEquals(2.0, runtime.contentScaleFactor);
		Assert.isFalse(runtime.autoClear);
		Assert.equals(4, runtime.antialiasing);
		Assert.isTrue(switch (runtime.antialiasMode)
		{
			case MSAA(samples): samples == 4;
			default: false;
		});
		Assert.equals(ScaleMode.SHOW_ALL, runtime.scaleMode);
		Assert.equals(StageAlign.CENTER, runtime.stageAlign);
		Assert.equals(GraphicsProfile.STANDARD, runtime.graphicsProfile);
		Assert.isFalse(runtime.allowGraphicsProfileFallback);
		Assert.notNull(runtime.mainLoop);
		Assert.equals(MainLoopMode.FIXED_STEP, runtime.mainLoop.mode);
		Assert.equals(MainLoopProfile.PRECISION, runtime.mainLoop.profile);
		Assert.floatEquals(120, runtime.mainLoop.targetFrameRate);
		Assert.equals(VSyncMode.ADAPTIVE, runtime.mainLoop.vsyncMode);
		Assert.equals(FrameMetricsMode.FULL, runtime.mainLoop.frameMetricsMode);
	}
}
