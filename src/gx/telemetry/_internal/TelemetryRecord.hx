#if telemetry
package gx.telemetry._internal;

/**
 * Stable telemetry envelope used by profiler transports.
 */
@:dox(hide)
class TelemetryRecord
{
	public static inline final VERSION:Int = 1;

	public var v(default, null):Int;
	public var stream(default, null):String;
	public var kind(default, null):String;
	public var tsUs(default, null):Float;
	public var runtimeId(default, null):String;
	public var seq(default, null):Int;
	public var frame(default, null):Null<Int>;
	public var payload(default, null):Dynamic;

	public function new(stream:String, kind:String, tsUs:Float, runtimeId:String, seq:Int, payload:Dynamic, ?frame:Int)
	{
		v = VERSION;
		this.stream = stream;
		this.kind = kind;
		this.tsUs = tsUs;
		this.runtimeId = runtimeId;
		this.seq = seq;
		this.payload = payload;
		this.frame = frame;
	}

	public function toDynamic():Dynamic
	{
		return {
			v: v,
			stream: stream,
			kind: kind,
			tsUs: tsUs,
			runtimeId: runtimeId,
			seq: seq,
			frame: frame,
			payload: payload
		};
	}
}
#end
