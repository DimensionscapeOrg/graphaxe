#if crossbyte
package gx.telemetry._internal.link;

/** Calls the profiler companion makes on the profiled app. */
interface ProfilerDownlinkContract
{
	function setCaptureOptions(detailEveryFrame:Bool, cpuSampling:Bool, allocationTracking:Bool):Void;
}
#end
