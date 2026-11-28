#if telemetry
package gx.telemetry._internal;

/**
 * Heap size for the `heap` field of `render/frame` records, where the platform can report it, with the process's own
 * memory (`processBytes`: the OS figure, native allocations included) and the GPU texture ledger
 * (`gpuTextureBytes`, `gpuRenderTargetBytes`) beside it, so the profiler shows what the heap doesn't.
 */
@:dox(hide)
class HeapStats
{
	/** @return The heap figures, or null where the platform has none. */
	public static function sample(?runtime:gx.runtime.GraphaxeRuntime):Dynamic
	{
		#if cpp
		var heap:Dynamic = {
			usageBytes: cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_USAGE),
			currentBytes: cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_CURRENT),
			reservedBytes: cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_RESERVED)
		};
		var process = gx.system._internal.ProcessMemory.privateBytes();
		if (process >= 0) heap.processBytes = process;
		return withTextures(heap, runtime);
		#elseif js
		// Chromium only; other browsers do not expose heap size to pages.
		var memory:Dynamic = js.Syntax.code("(typeof performance !== 'undefined' && performance.memory) ? performance.memory : null");
		return withTextures(memory == null ? {} : {
			jsUsedBytes: memory.usedJSHeapSize,
			jsTotalBytes: memory.totalJSHeapSize,
			jsLimitBytes: memory.jsHeapSizeLimit
		}, runtime);
		#else
		return null;
		#end
	}

	private static function withTextures(heap:Dynamic, runtime:gx.runtime.GraphaxeRuntime):Dynamic
	{
		var textures = runtime != null ? runtime.getTextureMemoryStats() : null;
		if (textures != null)
		{
			heap.gpuTextureBytes = textures.totalBytes;
			heap.gpuRenderTargetBytes = textures.renderTargetBytes;
		}
		return heap;
	}
}
#end
