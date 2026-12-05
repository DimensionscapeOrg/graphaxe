package cases.rendering;

import gx.rendering.RenderStats;
import utest.Assert;
import utest.Test;

/** The numbers of several passes together are their sum, and begin again at nothing. */
class RenderStatsTest extends Test {
	public function testTheyAddUp():Void {
		var one = made(1), two = made(100);
		one.addFrom(two);
		Assert.same([101, 202, 303, 404, 505, 606], numbers(one));
		Assert.same([100, 200, 300, 400, 500, 600], numbers(two));
		one.reset();
		Assert.same([0, 0, 0, 0, 0, 0], numbers(one));
	}

	static function made(by:Int):RenderStats {
		var stats = new RenderStats();
		stats.drawCalls = by;
		stats.quads = by * 2;
		stats.drawnObjects = by * 3;
		stats.skippedObjects = by * 4;
		stats.textureUploads = by * 5;
		stats.rendererMetrics.meshBatchDrawCalls = by * 6;
		return stats;
	}

	static function numbers(stats:RenderStats):Array<Int>
		return [stats.drawCalls, stats.quads, stats.drawnObjects, stats.skippedObjects, stats.textureUploads, stats.rendererMetrics.meshBatchDrawCalls];
}
