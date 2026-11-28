package gx.system._internal;

/**
	The process's own memory as the operating system counts it: everything it has committed, native allocations
	(drivers, audio, decoders) included, where the GC's figures cover only the Haxe heap.
**/
#if (cpp && windows)
@:cppFileCode('
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#include <windows.h>
#include <psapi.h>
')
#end
class ProcessMemory
{
	/**
		The blocks of private memory that hold at least `least` bytes, each one's size: what tells what the rest of
		{@link privateBytes} is made of. Null where the platform doesn't say. It takes milliseconds.
	**/
	public static function largeBlocks(least:Float):Null<Array<Float>>
	{
		#if (cpp && windows)
		var blocks:Array<Float> = [];
		untyped __cpp__('MEMORY_BASIC_INFORMATION region; char* at = 0; void* block = 0; double size = 0;
			while (VirtualQuery(at, &region, sizeof(region))) {
				if (region.AllocationBase != block) { if (size >= {1}) {0}->push(size); block = region.AllocationBase; size = 0; }
				if (region.State == MEM_COMMIT && region.Type == MEM_PRIVATE) size += (double)region.RegionSize;
				char* next = (char*)region.BaseAddress + region.RegionSize;
				if (next <= at) break;
				at = next;
			}
			if (size >= {1}) {0}->push(size)', blocks, least);
		return blocks;
		#else
		return null;
		#end
	}

	/** Private (committed, unshared) bytes, or -1 where the platform doesn't say. **/
	public static function privateBytes():Float
	{
		#if (cpp && windows)
		var bytes:Float = -1;
		untyped __cpp__('PROCESS_MEMORY_COUNTERS_EX counters; counters.cb = sizeof(counters);
			if (K32GetProcessMemoryInfo(GetCurrentProcess(), (PROCESS_MEMORY_COUNTERS*)&counters, sizeof(counters))) {0} = (double)counters.PrivateUsage', bytes);
		return bytes;
		#elseif (cpp && linux)
		// Resident set: the closest figure /proc offers without walking the mappings
		try
		{
			for (line in sys.io.File.getContent("/proc/self/status").split("\n"))
			{
				if (StringTools.startsWith(line, "VmRSS:"))
				{
					var kb = Std.parseFloat(StringTools.trim(line.substr(6)).split(" ")[0]);
					return Math.isNaN(kb) ? -1 : kb * 1024;
				}
			}
		}
		catch (_:Dynamic) {}
		return -1;
		#else
		return -1;
		#end
	}
}
