#if crossbyte
package gx.telemetry._internal.link;

import crossbyte.rpc.RPCCommands;

/** Typed stubs the app calls to reach the profiler companion. */
@:dox(hide)
@:rpcContract(ProfilerUplinkContract)
class ProfilerUplinkCommands extends RPCCommands
{
	public function new() {}
}
#end
