#if crossbyte
package gx.telemetry._internal.link;

import crossbyte.rpc.RPCCommands;

/** Typed stubs the companion calls to reach a profiled app. */
@:dox(hide)
@:rpcContract(ProfilerDownlinkContract)
class ProfilerDownlinkCommands extends RPCCommands
{
	public function new() {}
}
#end
