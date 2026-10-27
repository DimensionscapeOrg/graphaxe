package cases.rendering;

import gx.filters.BlurFilter;
import gx.filters.DropShadowFilter;
import gx.filters.FilterChain;
import gx.filters.FilterSettings;
import gx.filters.FragmentFilter;
import gx.filters.GlowFilter;
import gx.filters.SMAAFilter;
import gx.rendering.UiShaderVariant;
import utest.Assert;
import utest.Test;

class UiShaderVariantTest extends Test
{
	public function testDistanceFieldDescriptionsAreValidatedAndDistinct():Void
	{
		var a = UiShaderVariant.distanceField(MULTI_SAMPLER, 3);
		Assert.equals(a.key, UiShaderVariant.distanceField(MULTI_SAMPLER, 3).key);
		Assert.notEquals(a.key, UiShaderVariant.distanceField(MULTI_SAMPLER, 4).key);
		Assert.notEquals(a.key, UiShaderVariant.distanceField(MULTI_SAMPLER, 3, "outline").key);
		Assert.notEquals(a.key, UiShaderVariant.distanceField(MULTI_SAMPLER, 3, "basic", true).key);
		Assert.notEquals(a.key, UiShaderVariant.distanceField(MULTI_SAMPLER, 3, "basic", false, true).key);
		Assert.isTrue(UiShaderVariant.distanceField(SINGLE, 1, "shadow").sourceSampling);
		for (args in [{mode:gx.rendering.TextureBatchMode.SINGLE, count:2}, {mode:gx.rendering.TextureBatchMode.MULTI_SAMPLER, count:1},
			{mode:gx.rendering.TextureBatchMode.MULTI_ARRAY_SAMPLER, count:2}, {mode:(cast 99:gx.rendering.TextureBatchMode), count:1}])
			Assert.raises(function() UiShaderVariant.distanceField(args.mode, args.count), gx.errors.ArgumentError);
		Assert.raises(function() UiShaderVariant.distanceField(SINGLE, 1, "unknown"), gx.errors.ArgumentError);
		Assert.raises(function() UiShaderVariant.filterPass(null), gx.errors.ArgumentError);
		Assert.raises(function() UiShaderVariant.filterProgram("", "vertex", "fragment"), gx.errors.ArgumentError);
	}

	public function testCompoundSnapshotsDescribeActualPassesWithoutResources():Void
	{
		var saved = FilterSettings.useMultiPass;
		var blur = new BlurFilter(), glow = new GlowFilter(), shadow = new DropShadowFilter(), smaa = new SMAAFilter();
		var chain = new FilterChain([blur, glow]);
		FilterSettings.useMultiPass = true;
		Assert.equals(1, blur.getShaderVariants().length);
		Assert.equals(2, glow.getShaderVariants().length);
		Assert.equals(2, shadow.getShaderVariants().length);
		Assert.equals(3, chain.getShaderVariants().length);
		Assert.equals(3, smaa.getShaderVariants().length);
		var snapshot = shadow.getShaderVariants()[1];
		Assert.equals(2, snapshot.samplers);
		Assert.isTrue(snapshot.fragmentSource.indexOf("u_layer1Texture") >= 0);
		Assert.equals(0, shadow.getTextureInputs().length);
		var blurSnapshot = blur.getShaderVariants()[0];
		blur.blurX = 50;
		Assert.equals(blurSnapshot.key, blur.getShaderVariants()[0].key);
		Assert.equals(blurSnapshot.fragmentSource, blur.getShaderVariants()[0].fragmentSource);
		FilterSettings.useMultiPass = false;
		Assert.equals(1, blur.getShaderVariants().length);
		Assert.notEquals(blurSnapshot.key, blur.getShaderVariants()[0].key);
		Assert.equals(1, glow.getShaderVariants().length);
		Assert.equals(2, shadow.getShaderVariants().length);
		FilterSettings.useMultiPass = saved;
		chain.dispose(); shadow.dispose(); smaa.dispose();
	}
}
