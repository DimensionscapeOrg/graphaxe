package cases.filters;

import gx.filters.BlurFilter;
import gx.filters.FragmentFilter;
import gx.filters.GlowFilter;
import utest.Assert;
import utest.Test;

/**
 * Regression coverage for the single-pass blur and glow shaders.
 *
 * Their GLSL used to bake the blur step, colour, alpha and strength into the source and the program key, so
 * animating a glow compiled a new GL program every frame and the program cache grew without limit. Their kernel
 * also applied the full 1D weights on both axes and summed to 1.773, brightening everything it touched.
 */
@:access(gx.filters.BlurFilter)
@:access(gx.filters.GlowFilter)
class FilterProgramTest extends Test
{
	public function testGlowProgramsDoNotDependOnAnimatedSettings():Void
	{
		var glow = new GlowFilter();
		var singleKey = glow.singlePass.getProgramKey();
		var singleSource = glow.singlePass.getFragmentShaderSource();
		var compositeKey = glow.compositePass.getProgramKey();
		var compositeSource = glow.compositePass.getFragmentShaderSource();

		glow.singlePass.alpha = 0.25;
		glow.singlePass.color = 0xFF0000;
		glow.singlePass.strength = 3.0;
		glow.singlePass.blurX = 9.0;
		glow.singlePass.blurY = 4.0;
		glow.singlePass.quality = 2.0;
		glow.singlePass.scaleFactor = 2.0;
		glow.compositePass.alpha = 0.25;
		glow.compositePass.color = 0xFF0000;
		glow.compositePass.strength = 3.0;
		glow.singlePass.inner = glow.compositePass.inner = true;
		glow.singlePass.knockout = glow.compositePass.knockout = true;

		Assert.equals(singleKey, glow.singlePass.getProgramKey());
		Assert.equals(singleSource, glow.singlePass.getFragmentShaderSource());
		Assert.equals(compositeKey, glow.compositePass.getProgramKey());
		Assert.equals(compositeSource, glow.compositePass.getFragmentShaderSource());
	}

	public function testBlurProgramDoesNotDependOnBlurSize():Void
	{
		var blur = new BlurFilter();
		var key = blur.singlePass.getProgramKey();
		var source = blur.singlePass.getFragmentShaderSource();

		blur.singlePass.blurX = 12.0;
		blur.singlePass.blurY = 3.0;
		blur.singlePass.quality = 2.0;
		blur.singlePass.scaleFactor = 2.0;

		Assert.equals(key, blur.singlePass.getProgramKey());
		Assert.equals(source, blur.singlePass.getFragmentShaderSource());
	}

	public function testSinglePassKernelsSumToOne():Void
	{
		Assert.floatEquals(1.0, kernelSum(new BlurFilter().singlePass), 0.0001);
		Assert.floatEquals(1.0, kernelSum(new GlowFilter().singlePass), 0.0001);
	}

	public function testBlurAxesShareProgramButKeepIndependentUniforms():Void
	{
		var blur = new BlurFilter();
		Assert.equals(blur.horizontalPass.getProgramKey(), blur.verticalPass.getProgramKey());
		Assert.equals(blur.horizontalPass.getVertexShaderSource(), blur.verticalPass.getVertexShaderSource());
		Assert.equals(blur.horizontalPass.getFragmentShaderSource(), blur.verticalPass.getFragmentShaderSource());
		blur.horizontalPass.setPassSize(64, 32); blur.verticalPass.setPassSize(64, 32);
		var horizontal = blur.horizontalPass.getUniforms()[0].values;
		var vertical = blur.verticalPass.getUniforms()[0].values;
		Assert.isTrue(horizontal[0] > 0 && horizontal[1] == 0);
		Assert.isTrue(vertical[0] == 0 && vertical[1] > 0);
		blur.dispose();
	}

	// Adds up the tap weights in main(): every statement there that ends in "* <number>;" is one tap.
	static function kernelSum(filter:FragmentFilter):Float
	{
		var source = filter.getFragmentShaderSource();
		var main = source.substr(source.indexOf("void main()"));
		var tap = ~/\* ([0-9]+\.[0-9]+);/;
		var sum = 0.0;
		while (tap.match(main))
		{
			sum += Std.parseFloat(tap.matched(1));
			main = tap.matchedRight();
		}
		return sum;
	}
}
