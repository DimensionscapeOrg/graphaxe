package;

import gx.build.BuildCondition;
import gx.build.BuildCondition.BuildToken;
import gx.build.Define;
import gx.build.Project;
import gx.build.ProjectSpec;
import gx.build.ProjectSpec.AssetRule;
import gx.build.ProjectSpec.AssetTextureMode;
import gx.build.ProjectSpec.PackedTextureProfile;
import gx.rendering.GraphicsProfile;
import gx.runtime.FrameMetricsMode;
import gx.runtime.MainLoopMode;
import gx.runtime.MainLoopProfile;
import gx.runtime.VSyncMode;
import gx.utils.ScaleMode;
import gx.utils.StageAlign;

class Graphaxe {
	public static final project:ProjectSpec = Project.named("Main")
		.source("src")
		.identity("graphaxe-showcase", "Graphaxe Showcase")
		.packageName("org.graphaxe.samples.showcase")
		.version("2.0.0")
		.window(function(window) {
			window.size(1600, 960);
			window.resizable();
			window.allowHighDPI();
			window.background(0x050C16);
		})
		.graphaxe(function(runtime) {
			runtime.size(1600, 960);
			runtime.scaleMode(ScaleMode.NO_SCALE);
			runtime.stageAlign(StageAlign.TOP_LEFT);
			runtime.graphicsProfile(GraphicsProfile.STANDARD);
			// runtime.allowGraphicsProfileFallback();
			runtime.mainLoop(function(loop) {
				loop.mode(MainLoopMode.PRESENTATION_DRIVEN);
				loop.profile(MainLoopProfile.BALANCED);
				loop.targetFrameRate(60.0);
				loop.vsyncMode(VSyncMode.AUTO);
				loop.frameMetricsMode(FrameMetricsMode.FULL);
			});
		})
		.define(Define.advancedStats())
		.define(Define.textureCompression())
		// .define(Define.telemetry())
		.define(Define.multiwindow(BuildCondition.unless(BuildToken.HTML5)))
		.asset(AssetRule.texture("shell", AssetTextureMode.PACKED, null, PackedTextureProfile.MOBILE_AND_DESKTOP))
		.asset(AssetRule.texture("ui", AssetTextureMode.PACKED, null, PackedTextureProfile.MOBILE_AND_DESKTOP))
		.asset(AssetRule.texture("swarm", AssetTextureMode.PACKED, null, PackedTextureProfile.MOBILE_AND_DESKTOP))
		.asset(AssetRule.texture("world", AssetTextureMode.PACKED, null, PackedTextureProfile.MOBILE_AND_DESKTOP))
		.asset(AssetRule.texture("fx", AssetTextureMode.PACKED, null, PackedTextureProfile.MOBILE_AND_DESKTOP))
		.asset(AssetRule.texture("baseline_raw", AssetTextureMode.RAW))
		.asset(AssetRule.copy("media"))
		.asset(AssetRule.copy("sound"))
		.asset(AssetRule.copy("licenses"))
		.assetCatalog(function(catalog) {
			catalog.packageName("showcase.assets");
			catalog.bundle("shell", ["shell/**", "sound/ui/**", "licenses/generated_assets_cc0.txt"]);
			catalog.bundle("swarm", ["baseline_raw/swarm/**", "sound/ui/**", "licenses/generated_assets_cc0.txt"]);
			catalog.bundle("world", ["world/**", "sound/ui/**"]);
			catalog.bundle("fx", ["fx/**", "sound/ui/**"]);
			catalog.bundle("media", [
				"media/**",
				"sound/music/**",
				"sound/ui/**",
				"licenses/sintel_cc_by_3.txt",
				"licenses/spacy_loop_cc0.txt",
				"licenses/hero_immortal_cc_by_sa_3.txt"
			]);
			catalog.bundle("ui", ["ui/**", "sound/ui/**", "licenses/**"]);
		})
		.done();
}
