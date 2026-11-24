package;

import gx.build.Project;
import gx.build.ProjectSpec;
import gx.build.ProjectSpec.AssetRule;
import gx.utils.ScaleMode;
import gx.utils.StageAlign;

class Graphaxe
{
	public static final project:ProjectSpec = Project
		.named("Main")
		.source("src")
		.identity("graphaxe-atlas-pages", "Graphaxe Atlas Pages")
		.packageName("org.graphaxe.samples.atlaspages")
		.window(function(window)
		{
			window.size(1280, 720);
			window.resizable();
			window.allowHighDPI();
			window.background(0x2B3A2B);
		})
		.graphaxe(function(runtime)
		{
			runtime.size(1280, 720);
			runtime.clearColor(0x2B3A2B);
			runtime.scaleMode(ScaleMode.SHOW_ALL);
			runtime.stageAlign(StageAlign.TOP_LEFT);
		})
		// The same folder of pictures four times over, to compare. A game would have it once.
		.asset(AssetRule.copy("art", "loose"))
		.asset(AssetRule.copy("art", "compacted").compacted())
		.asset(AssetRule.copy("art", "pages").atlased())
		.asset(AssetRule.copy("art", "sheets").atlased({perFolder: true}))
		.assetCatalog(function(catalog)
		{
			catalog.packageName("atlaspages.assets");
			for (way in ["loose", "compacted", "pages", "sheets"]) catalog.bundle(way, [way + "/**"]);
		})
		.done();
}
