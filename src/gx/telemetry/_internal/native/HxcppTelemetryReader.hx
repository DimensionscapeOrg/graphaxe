#if (cpp && telemetry && telemetry_cpu)
package gx.telemetry._internal.native;

#if !HXCPP_TELEMETRY
#error "telemetry_cpu needs -D HXCPP_TELEMETRY (graphaxe --profiler-cpu adds it)"
#end
#if !crossbyte
#error "telemetry_cpu needs the crossbyte haxelib (graphaxe --profiler-cpu adds it)"
#end

/**
 * Copies one hxcpp telemetry stash (`src/hx/Telemetry.cpp`) into Haxe arrays.
 *
 * Rules from hxcpp: `__hxcpp_hxt_dump_telemetry` frees the frame it returned last time, so call `stashAndRead`
 * exactly once per frame, on the main thread, and copy everything out before the next call. Dumping twice
 * without a stash in between reads freed memory.
 */
@:dox(hide)
@:keep
@:cppFileCode('
#include <hx/Telemetry.h>
#include <string.h>

static void gxCopyInts(std::vector<int>* source, ::Array< int > target)
{
	if (source == 0 || source->empty()) return;
	int count = (int)source->size();
	target->resize(count);
	memcpy(target->getBase(), source->data(), count * sizeof(int));
}
')
class HxcppTelemetryReader
{
	public var names:Array<String> = [];
	public var samples:Array<Int> = [];
	public var stacks:Array<Int> = [];
	public var allocations:Array<Int> = [];
	public var gcTimeUs:Int = 0;
	public var gcOverheadUs:Int = 0;

	public function new() {}

	/** Restarts telemetry on the calling thread (names start again at 1). Returns its thread id. */
	public static function start(profiler:Bool, allocations:Bool):Int
	{
		return untyped __global__.__hxcpp_hxt_start_telemetry(profiler, allocations);
	}

	/** Pauses or resumes allocation tracking on the calling thread. Calls must alternate. */
	public static function setAllocationsPaused(paused:Bool):Void
	{
		untyped __global__.__hxcpp_hxt_ignore_allocs(paused ? 1 : -1);
	}

	/** Stashes the calling thread's data and copies it out. Exactly once per frame, main thread only. */
	public function stashAndRead(threadId:Int):Bool
	{
		untyped __global__.__hxcpp_hxt_stash_telemetry();
		return readDump(threadId);
	}

	@:functionCode('
		TelemetryFrame* frame = __hxcpp_hxt_dump_telemetry(threadId);
		this->names = ::Array_obj< ::String >::__new(0, 0);
		this->samples = ::Array_obj< int >::__new(0, 0);
		this->stacks = ::Array_obj< int >::__new(0, 0);
		this->allocations = ::Array_obj< int >::__new(0, 0);
		this->gcTimeUs = 0;
		this->gcOverheadUs = 0;
		if (frame == 0) return false;
		this->gcTimeUs = frame->gctime;
		this->gcOverheadUs = frame->gcoverhead;
		if (frame->names != 0)
		{
			int count = (int)frame->names->size();
			for (int i = 0; i < count; i++) this->names->push(::String::create(frame->names->at(i)));
		}
		gxCopyInts(frame->samples, this->samples);
		gxCopyInts(frame->stacks, this->stacks);
		gxCopyInts(frame->allocation_data, this->allocations);
		return true;
	')
	private function readDump(threadId:Int):Bool
	{
		return false;
	}
}
#end
