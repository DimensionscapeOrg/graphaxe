package;

import gx.build.Project;
import gx.build.ProjectSpec;
import gx.utils.ScaleMode;
import gx.utils.StageAlign;

class Graphaxe
{
	public static final project:ProjectSpec = Project
		.named("Main")
		.source("src")
		.identity("gradcheck", "Gradient Check")
		.packageName("org.graphaxe.samples.canvasfills")
		.window(function(window)
		{
			window.size(900, 520);
			window.resizable();
			window.allowHighDPI();
			window.background(0x191510);
		})
		.graphaxe(function(runtime)
		{
			runtime.size(900, 520);
			runtime.scaleMode(ScaleMode.NO_SCALE);
			runtime.stageAlign(StageAlign.TOP_LEFT);
		})
		.assetCatalog(function(catalog)
		{
			catalog.packageName("minimal.assets");
		})
		.done();
}
