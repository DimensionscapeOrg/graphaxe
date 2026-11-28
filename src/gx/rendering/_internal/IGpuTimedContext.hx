#if telemetry
package gx.rendering._internal;

/** A context that can say how long the graphics card took over a frame, for the profiler. */
@:dox(hide)
interface IGpuTimedContext
{
	/** Frames are timed from the next thing drawn on, or no longer. */
	function timeGpu(wanted:Bool):Void;

	/** Everything in `frame` has been drawn. */
	function endGpuFrame(frame:Int):Void;

	/** @return The frames whose times are known since this was last called, each with its microseconds: some way behind. */
	function takeGpuTimes():Array<Array<Int>>;
}
#end
