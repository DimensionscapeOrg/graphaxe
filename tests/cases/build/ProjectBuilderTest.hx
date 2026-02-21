package cases.build;

import gx.build.BuildCondition;
import gx.build.BuildCondition.BuildToken;
import gx.build.Define;
import gx.build.Project;
import gx.build.ProjectSpec.AssetDecoderSource;
import gx.build.ProjectSpec.AssetRule;
import gx.runtime.MainLoopMode;
import gx.utils.ScaleMode;
import gx.utils.StageAlign;
import utest.Assert;
import utest.Test;

private class DummyMain {}

class ProjectBuilderTest extends Test
{
	public function testBuilderPopulatesNestedProjectSpec():Void
	{
		var spec = Project.fromMain(DummyMain)
			.identity("graphaxe-sample", "Graphaxe Sample")
			.output("dist")
			.packageName("com.graphaxe.sample")
			.version("1.2.3")
			.company("Graphaxe")
			.icon("assets/icon.png")
			.source("src")
			.source("src")
			.sources(["src", "shared"])
			.define(Define.telemetry())
			.haxeflag("-D", "foo")
			.asset(AssetRule.copy("assets").manifest())
			.assetCatalog(function(catalog)
			{
				catalog.packageName("generated.assets");
				catalog.bundle("startup", ["textures/**"], ["textures/tmp/**"]);
				catalog.decoder("data/settings.json", "demo.Settings", "demo.Settings.fromJson", AssetDecoderSource.JSON);
			})
			.window(function(window)
			{
				window.size(800, 600);
				window.hidden();
				window.allowHighDPI(false);
			})
			.graphaxe(function(runtime)
			{
				runtime.size(320, 180);
				runtime.scaleMode(ScaleMode.SHOW_ALL);
				runtime.stageAlign(StageAlign.CENTER);
				runtime.mainLoop(function(loop)
				{
					loop.mode(MainLoopMode.FIXED_STEP);
					loop.targetFrameRate(120);
				});
			})
			.rawXml("<set name=\"foo\" value=\"bar\" />")
			.done();

		Assert.equals(Type.getClassName(DummyMain), spec.app.mainClass);
		Assert.equals("graphaxe-sample", spec.app.file);
		Assert.equals("Graphaxe Sample", spec.app.title);
		Assert.equals("dist", spec.app.path);
		Assert.equals("com.graphaxe.sample", spec.app.packageName);
		Assert.equals("1.2.3", spec.app.version);
		Assert.equals("Graphaxe", spec.app.company);
		Assert.equals("assets/icon.png", spec.app.icon);
		Assert.same(["src", "shared"], spec.sources);
		Assert.equals(1, spec.defines.length);
		Assert.equals(BuildToken.TELEMETRY, spec.defines[0].name);
		Assert.equals(1, spec.haxeflags.length);
		Assert.equals("-D", spec.haxeflags[0].name);
		Assert.equals("foo", spec.haxeflags[0].value);
		Assert.equals(1, spec.assets.length);
		Assert.equals("assets", spec.assets[0].source);
		Assert.equals("manifest", spec.assets[0].catalogMode);
		Assert.notNull(spec.assetCatalog);
		Assert.equals("generated.assets", spec.assetCatalog.packageName);
		Assert.equals(1, spec.assetCatalog.bundles.length);
		Assert.equals("startup", spec.assetCatalog.bundles[0].name);
		Assert.same(["textures/**"], spec.assetCatalog.bundles[0].include);
		Assert.same(["textures/tmp/**"], spec.assetCatalog.bundles[0].exclude);
		Assert.equals(1, spec.assetCatalog.decoders.length);
		Assert.equals("data/settings.json", spec.assetCatalog.decoders[0].pattern);
		Assert.equals(800, spec.window.width);
		Assert.equals(600, spec.window.height);
		Assert.isTrue(spec.window.hidden);
		Assert.isFalse(spec.window.allowHighDPI);
		Assert.notNull(spec.graphaxe);
		Assert.equals(320, spec.graphaxe.stageWidth);
		Assert.equals(180, spec.graphaxe.stageHeight);
		Assert.equals(ScaleMode.SHOW_ALL, spec.graphaxe.scaleMode);
		Assert.equals(StageAlign.CENTER, spec.graphaxe.stageAlign);
		Assert.notNull(spec.graphaxe.mainLoop);
		Assert.equals(MainLoopMode.FIXED_STEP, spec.graphaxe.mainLoop.mode);
		Assert.floatEquals(120, spec.graphaxe.mainLoop.targetFrameRate);
		Assert.notNull(spec.raw);
		Assert.same(["<set name=\"foo\" value=\"bar\" />"], spec.raw.xmlLines);
	}

	public function testWhenClonesConditionBeforeStoringTargetRule():Void
	{
		var condition = BuildCondition.when(BuildToken.DEBUG);
		var spec = Project.create()
			.when(condition, function(target)
			{
				target.define(Define.multiwindow());
			})
			.done();

		condition.ifTokens.push(BuildToken.HTML5);

		Assert.equals(1, spec.targets.length);
		Assert.same([BuildToken.DEBUG], spec.targets[0].condition.ifTokens);
		Assert.equals(1, spec.targets[0].defines.length);
		Assert.equals(BuildToken.MULTIWINDOW, spec.targets[0].defines[0].name);
	}
}
