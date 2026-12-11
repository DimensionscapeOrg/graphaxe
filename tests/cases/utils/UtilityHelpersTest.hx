package cases.utils;

import gx.utils.Align;
import gx.utils.HighResolutionTime;
import gx.utils.ScaleMode;
import gx.utils.StageAlign;
import gx.utils.TimeTools;
import utest.Assert;
import utest.Test;

class UtilityHelpersTest extends Test
{
	public function testAlignScaleModeAndStageAlignValidatorsAcceptOnlyKnownValues():Void
	{
		Assert.isTrue(Align.isValid(Align.LEFT));
		Assert.isTrue(Align.isValidHorizontal(Align.CENTER));
		Assert.isTrue(Align.isValidVertical(Align.BOTTOM));
		Assert.isFalse(Align.isValid(cast "middle"));
		Assert.isFalse(Align.isValidHorizontal(Align.TOP));
		Assert.isFalse(Align.isValidVertical(Align.RIGHT));

		Assert.isTrue(ScaleMode.isValid(ScaleMode.SHOW_ALL));
		Assert.isFalse(ScaleMode.isValid(cast "zoom"));

		for (align in [StageAlign.TOP_LEFT, StageAlign.TOP, StageAlign.TOP_RIGHT, StageAlign.LEFT, StageAlign.CENTER, StageAlign.RIGHT, StageAlign.BOTTOM_LEFT, StageAlign.BOTTOM, StageAlign.BOTTOM_RIGHT])
			Assert.isTrue(StageAlign.isValid(align), align);
		Assert.isFalse(StageAlign.isValid(cast "middle"));
	}

	public function testTimeToolsConversionsAndElapsedHelpersAreConsistent():Void
	{
		Assert.floatEquals(1500, TimeTools.secondsToMilliseconds(1.5));
		Assert.floatEquals(1.5, TimeTools.millisecondsToSeconds(1500));
		Assert.floatEquals(1500000, TimeTools.secondsToMicroseconds(1.5));
		Assert.floatEquals(1.5, TimeTools.microsecondsToSeconds(1500000));
		Assert.floatEquals(1500000, TimeTools.millisecondsToMicroseconds(1500));
		Assert.floatEquals(1500, TimeTools.microsecondsToMilliseconds(1500000));

		Assert.floatEquals(1250, TimeTools.elapsedMilliseconds(12.25, 13.5));
		Assert.floatEquals(1250000, TimeTools.elapsedMicroseconds(12.25, 13.5));
		Assert.floatEquals(1500, HighResolutionTime.secondsToMilliseconds(1.5));
	}
}
