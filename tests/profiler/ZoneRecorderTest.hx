package profiler;

import gx.telemetry._internal.ZoneRecorder;
import gx.telemetry._internal.link.ProfilerWire;
import utest.Assert;
import utest.Test;

class ZoneRecorderTest extends Test
{
	function setup():Void
	{
		ZoneRecorder.setActive(false);
		ZoneRecorder.setActive(true);
		// Use up the activation grace so every test starts in steady state.
		ZoneRecorder.takeFramePayload();
		ZoneRecorder.takeFramePayload();
	}

	function teardown():Void
	{
		ZoneRecorder.setActive(false);
	}

	function testRegisterReturnsStableIds():Void
	{
		var a = ZoneRecorder.register("test.register.a");
		var b = ZoneRecorder.register("test.register.b");
		Assert.isTrue(a > 0);
		Assert.notEquals(a, b);
		Assert.equals(a, ZoneRecorder.register("test.register.a"));
		Assert.equals(0, ZoneRecorder.register(""));
		Assert.equals(0, ZoneRecorder.register(null));
	}

	function testBeginEndRecordsOneZone():Void
	{
		var id = ZoneRecorder.register("test.single");
		ZoneRecorder.begin(id);
		ZoneRecorder.end(id);
		var zones = zonesOf(ZoneRecorder.takeFramePayload());
		Assert.equals(1, zones.length);
		Assert.equals(id, zones[0][0]);
		Assert.equals(0, zones[0][1]);
		Assert.isTrue(zones[0][3] >= 0);
	}

	function testNestedZonesHaveDepth():Void
	{
		var outer = ZoneRecorder.register("test.outer");
		var inner = ZoneRecorder.register("test.inner");
		ZoneRecorder.begin(outer);
		ZoneRecorder.begin(inner);
		ZoneRecorder.end(inner);
		ZoneRecorder.end(outer);
		var payload = ZoneRecorder.takeFramePayload();
		var zones = zonesOf(payload);
		Assert.equals(2, zones.length);
		Assert.equals(inner, zones[0][0]);
		Assert.equals(1, zones[0][1]);
		Assert.equals(outer, zones[1][0]);
		Assert.equals(0, zones[1][1]);
		Assert.equals(0, payload.mismatches);
	}

	function testWrongEndClosesInnerZonesAndCountsMismatch():Void
	{
		var outer = ZoneRecorder.register("test.mismatch.outer");
		var inner = ZoneRecorder.register("test.mismatch.inner");
		ZoneRecorder.begin(outer);
		ZoneRecorder.begin(inner);
		ZoneRecorder.end(outer);
		var payload = ZoneRecorder.takeFramePayload();
		Assert.equals(2, zonesOf(payload).length);
		Assert.equals(1, payload.mismatches);
	}

	function testEndWithUnknownIdOnlyCountsMismatch():Void
	{
		var open = ZoneRecorder.register("test.unknown.open");
		var other = ZoneRecorder.register("test.unknown.other");
		ZoneRecorder.begin(open);
		ZoneRecorder.end(other);
		ZoneRecorder.end(open);
		var payload = ZoneRecorder.takeFramePayload();
		Assert.equals(1, zonesOf(payload).length);
		Assert.equals(1, payload.mismatches);
	}

	function testEmptyStackEndIsForgivenOnlyDuringActivationGrace():Void
	{
		var id = ZoneRecorder.register("test.activation");
		ZoneRecorder.setActive(false);
		ZoneRecorder.setActive(true);
		ZoneRecorder.end(id);
		Assert.equals(0, ZoneRecorder.takeFramePayload().mismatches);
		ZoneRecorder.end(id);
		Assert.equals(0, ZoneRecorder.takeFramePayload().mismatches);
		ZoneRecorder.end(id);
		Assert.equals(1, ZoneRecorder.takeFramePayload().mismatches);
	}

	function testZonesBeyondFrameLimitAreDropped():Void
	{
		var id = ZoneRecorder.register("test.flood");
		for (_ in 0...(ProfilerWire.MAX_ZONES_PER_FRAME + 10))
		{
			ZoneRecorder.begin(id);
			ZoneRecorder.end(id);
		}
		var payload = ZoneRecorder.takeFramePayload();
		Assert.equals(ProfilerWire.MAX_ZONES_PER_FRAME, zonesOf(payload).length);
		Assert.equals(10, payload.dropped);
	}

	function testDepthLimit():Void
	{
		var id = ZoneRecorder.register("test.deep");
		var total = ZoneRecorder.MAX_DEPTH + 5;
		for (_ in 0...total) ZoneRecorder.begin(id);
		for (_ in 0...total) ZoneRecorder.end(id);
		var payload = ZoneRecorder.takeFramePayload();
		Assert.equals(ZoneRecorder.MAX_DEPTH, zonesOf(payload).length);
		Assert.equals(5, payload.dropped);
		Assert.equals(0, payload.mismatches);
	}

	function testNamesAreSentOnceThenAgainAfterResend():Void
	{
		var id = ZoneRecorder.register("test.names.once");
		ZoneRecorder.takeFramePayload();
		Assert.isFalse(hasName(ZoneRecorder.takeFramePayload(), id));
		ZoneRecorder.resendNames();
		Assert.isTrue(hasName(ZoneRecorder.takeFramePayload(), id));
	}

	function testNamesAreRefreshedPeriodically():Void
	{
		var id = ZoneRecorder.register("test.names.refresh");
		var seen = 0;
		for (_ in 0...(ZoneRecorder.NAME_REFRESH_PAYLOADS * 2 + 1))
		{
			if (hasName(ZoneRecorder.takeFramePayload(), id)) seen++;
		}
		Assert.isTrue(seen >= 2);
	}

	function testCountersResetAfterTake():Void
	{
		var id = ZoneRecorder.register("test.reset");
		ZoneRecorder.begin(id);
		ZoneRecorder.end(id);
		ZoneRecorder.takeFramePayload();
		var payload = ZoneRecorder.takeFramePayload();
		Assert.equals(0, zonesOf(payload).length);
		Assert.equals(0, payload.dropped);
	}

	function testNothingRecordedWhileInactive():Void
	{
		var id = ZoneRecorder.register("test.inactive");
		ZoneRecorder.setActive(false);
		gx.telemetry.Profile.begin(id);
		gx.telemetry.Profile.end(id);
		ZoneRecorder.setActive(true);
		Assert.equals(0, zonesOf(ZoneRecorder.takeFramePayload()).length);
	}

	function testMarkRecordsZeroDuration():Void
	{
		var id = ZoneRecorder.register("test.mark");
		ZoneRecorder.mark(id);
		var zones = zonesOf(ZoneRecorder.takeFramePayload());
		Assert.equals(1, zones.length);
		Assert.equals(0, zones[0][3]);
	}

	static function zonesOf(payload:Dynamic):Array<Array<Int>>
	{
		return cast payload.zones;
	}

	static function hasName(payload:Dynamic, id:Int):Bool
	{
		var names:Array<Array<Dynamic>> = cast payload.names;
		for (entry in names) if (entry[0] == id) return true;
		return false;
	}
}
