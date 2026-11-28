#if telemetry
package gx._internal.lime.rendering;

import lime.graphics.opengl.GL;
import lime.graphics.opengl.GLQuery;

/**
 * How long the graphics card takes over each frame, for the profiler. It answers a frame or more late, and only where the
 * driver can time its work: OpenGL 3.3, and WebGL 2 and OpenGL ES with their timer query extension.
 */
@:dox(hide)
class GpuTimer
{
	private static inline final TIME_ELAPSED:Int = 0x88BF;
	private static inline final QUERY_RESULT:Int = 0x8866;
	private static inline final QUERY_RESULT_AVAILABLE:Int = 0x8867;
	/** Past this many unanswered, frames go untimed. */
	private static inline final MOST_WAITING:Int = 6;
	/** A longer time than this, in microseconds, is the driver's mistake: the card changed its clock meanwhile. */
	private static inline final LONGEST:Float = 1000000.0;
	private static final EXTENSIONS:Array<String> = ["EXT_disjoint_timer_query_webgl2", "GL_EXT_disjoint_timer_query", "EXT_disjoint_timer_query",
		"GL_ARB_timer_query", "ARB_timer_query"];

	/** Whether anybody is asking. */
	public var wanted(default, set):Bool = false;

	private var supported:Null<Bool> = null;
	private var open:GLQuery = null;
	private var waiting:Array<GLQuery> = [];
	private var waitingFrames:Array<Int> = [];
	private var spare:Array<GLQuery> = [];

	public function new() {}

	/** The card is about to be given something to draw. */
	public function begin():Void
	{
		if (!wanted || open != null || waiting.length >= MOST_WAITING || !isSupported()) return;
		open = spare.length > 0 ? spare.pop() : GL.createQuery();
		if (open != null) GL.beginQuery(TIME_ELAPSED, open);
	}

	/** Everything in `frame` has been given. */
	public function end(frame:Int):Void
	{
		if (open == null) return;
		GL.endQuery(TIME_ELAPSED);
		waiting.push(open);
		waitingFrames.push(frame);
		open = null;
	}

	/** @return The frames whose times are known since this was last called, each with its microseconds. */
	public function take():Array<Array<Int>>
	{
		var times:Array<Array<Int>> = [];
		while (waiting.length > 0)
		{
			var available:Dynamic = GL.getQueryParameter(waiting[0], QUERY_RESULT_AVAILABLE);
			if (available != true) break;
			var query = waiting.shift(), frame = waitingFrames.shift();
			var nanoseconds:Float = GL.getQueryParameter(query, QUERY_RESULT);
			spare.push(query);
			if (nanoseconds >= 0.0 && nanoseconds / 1000.0 < LONGEST) times.push([frame, Std.int(nanoseconds / 1000.0)]);
		}
		return times;
	}

	private function set_wanted(value:Bool):Bool
	{
		// A frame begun for nobody is ended now, where it would run on until somebody asked again
		if (!value && open != null)
		{
			GL.endQuery(TIME_ELAPSED);
			spare.push(open);
			open = null;
		}
		return wanted = value;
	}

	/** The context was lost, and all that was asked of it with it. */
	public function forget():Void
	{
		supported = null;
		open = null;
		waiting.resize(0);
		waitingFrames.resize(0);
		spare.resize(0);
	}

	private function isSupported():Bool
	{
		if (supported != null) return supported;
		supported = false;
		var extensions = GL.getSupportedExtensions();
		if (extensions != null)
		{
			for (extension in EXTENSIONS)
			{
				if (extensions.indexOf(extension) < 0) continue;
				GL.getExtension(extension);
				supported = true;
				break;
			}
		}
		return supported;
	}
}
#end
