#if (telemetry && crossbyte)
package gx.telemetry._internal.link;

import crossbyte.rpc.RPCHandler;

/** Answers the profiler companion's calls inside the profiled app. Capture options only, by design. */
@:dox(hide)
class ProfilerDownlinkHandler extends RPCHandler implements ProfilerDownlinkContract
{
	private var link:ProfilerLink;

	public function new(link:ProfilerLink)
	{
		this.link = link;
	}

	public function setCaptureOptions(detailEveryFrame:Bool, cpuSampling:Bool, allocationTracking:Bool):Void
	{
		link.setCaptureOptions(detailEveryFrame, cpuSampling, allocationTracking);
	}
}
#end
