#if telemetry
package gx.telemetry._internal;

/** Heap size for the `heap` field of `render/frame` records, where the platform can report it. */
@:dox(hide)
class HeapStats
{
	/** @return The heap figures, or null where the platform has none. */
	public static function sample():Dynamic
	{
		#if cpp
		return {
			usageBytes: cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_USAGE),
			currentBytes: cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_CURRENT),
			reservedBytes: cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_RESERVED)
		};
		#elseif js
		// Chromium only; other browsers do not expose heap size to pages.
		var memory:Dynamic = js.Syntax.code("(typeof performance !== 'undefined' && performance.memory) ? performance.memory : null");
		if (memory == null) return null;
		return {
			jsUsedBytes: memory.usedJSHeapSize,
			jsTotalBytes: memory.totalJSHeapSize,
			jsLimitBytes: memory.jsHeapSizeLimit
		};
		#else
		return null;
		#end
	}
}
#end
