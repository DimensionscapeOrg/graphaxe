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
		.identity("graphaxe-minimal", "Graphaxe Minimal")
		.packageName("org.graphaxe.samples.minimal")
		.window(function(window)
		{
			window.size(1280, 720);
			window.resizable();
			window.allowHighDPI();
			window.background(0x0A1119);
		})
		.graphaxe(function(runtime)
		{
			runtime.size(1280, 720);
			runtime.scaleMode(ScaleMode.SHOW_ALL);
			runtime.stageAlign(StageAlign.TOP_LEFT);
		})
		.assetCatalog(function(catalog)
		{
			catalog.packageName("minimal.assets");
		})
		.done();
}
