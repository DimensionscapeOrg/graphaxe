package profiler;

import gx.tools.profiler.ingest.RecordFilter;
import utest.Assert;
import utest.Test;

class RecordFilterTest extends Test
{
	static inline final START = '{"v":1,"stream":"runtime","kind":"session_start","runtimeId":"runtime-1","seq":1,"payload":{"runtimeId":"runtime-1","startedAtMs":1000}}';
	static inline final START_AGAIN = '{"v":1,"stream":"runtime","kind":"session_start","runtimeId":"runtime-1","seq":9,"payload":{"runtimeId":"runtime-1","startedAtMs":1000}}';
	static inline final START_NEW = '{"v":1,"stream":"runtime","kind":"session_start","runtimeId":"runtime-1","seq":1,"payload":{"runtimeId":"runtime-1","startedAtMs":2000}}';
	static inline final CAPS = '{"v":1,"stream":"runtime","kind":"capabilities","runtimeId":"runtime-1","seq":2,"payload":{}}';
	static inline final FRAME = '{"v":1,"stream":"render","kind":"frame","runtimeId":"runtime-1","seq":3,"frame":1,"payload":{}}';

	function testFirstSessionStartPasses():Void
	{
		var filter = new RecordFilter();
		Assert.equals(START + "\n" + CAPS + "\n" + FRAME + "\n", filter.filter(START + "\n" + CAPS + "\n" + FRAME + "\n"));
	}

	function testReplayedBootstrapIsDropped():Void
	{
		var filter = new RecordFilter();
		filter.filter(START + "\n" + CAPS + "\n");
		Assert.equals(FRAME + "\n", filter.filter(START_AGAIN + "\n" + CAPS + "\n" + FRAME + "\n"));
	}

	function testNewSessionPassesWithItsCapabilities():Void
	{
		var filter = new RecordFilter();
		filter.filter(START + "\n" + CAPS + "\n");
		Assert.equals(START_NEW + "\n" + CAPS + "\n", filter.filter(START_NEW + "\n" + CAPS + "\n"));
	}

	function testMalformedRuntimeLineIsDropped():Void
	{
		var filter = new RecordFilter();
		Assert.equals(FRAME + "\n", filter.filter('{"stream":"runtime", broken\n' + FRAME));
	}

	function testOtherLinesPassUnchangedAndEmptyLinesGo():Void
	{
		var filter = new RecordFilter();
		Assert.equals(FRAME + "\n" + FRAME + "\n", filter.filter(FRAME + "\n\n" + FRAME));
		Assert.equals("", filter.filter(""));
	}

	function testResetForgetsSessions():Void
	{
		var filter = new RecordFilter();
		filter.filter(START + "\n" + CAPS + "\n");
		filter.reset();
		Assert.equals(START_AGAIN + "\n" + CAPS + "\n", filter.filter(START_AGAIN + "\n" + CAPS + "\n"));
	}
}
