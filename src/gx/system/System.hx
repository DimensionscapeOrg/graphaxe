package gx.system;

#if cpp
import cpp.vm.Gc;
#elseif hl
import hl.Gc;
#elseif neko
import neko.vm.Gc;
#elseif (js && html5)
import js.Browser;
#end
import gx.rendering.GraphicsProfile;
import gx.assets.PackedTextureVariantFamily;
import gx.runtime.GraphaxeRuntime;

/**
 * Runtime and capability inspection helpers.
 */
class System
{
	/** Sentinel value returned when a numeric capacity cannot be determined. */
	public static inline final UNKNOWN_CAPACITY:Int = -1;
	/** Sentinel value returned when memory usage cannot be determined. */
	public static inline final UNKNOWN_MEMORY_BYTES:Float = -1.0;

	/** Returns process/system memory usage in bytes when available. */
	public static inline function getMemoryBytes():Float
	{
		return getSystemMemoryBytes();
	}

	/**
	 * The process's own memory as the operating system counts it (private bytes on Windows, the resident set on Linux):
	 * native allocations such as drivers, audio and decoders included, unlike `getSystemMemoryBytes`, which is the
	 * Haxe heap on native targets.
	 * @return Bytes, or `UNKNOWN_MEMORY_BYTES` where the platform doesn't report it.
	 */
	public static function getProcessMemoryBytes():Float
	{
		var bytes = gx.system._internal.ProcessMemory.privateBytes();
		return bytes >= 0 ? bytes : UNKNOWN_MEMORY_BYTES;
	}

	/**
	 * How the operating system weighs the calling thread against other programs' threads when every processor is busy.
	 * The thread that runs the frames starts at `HIGHEST` on Windows desktop builds (see `ThreadPriority`).
	 * @return The priority, or `NORMAL` where the platform has none Graphaxe can set.
	 */
	public static function getThreadPriority():ThreadPriority
	{
		return gx.system._internal.ThreadPriorityNative.get();
	}

	/**
	 * Sets how the operating system weighs the calling thread against other programs' threads (Windows desktop only).
	 * @param priority The priority to set.
	 * @return Whether the platform took it: false where it has none Graphaxe can set.
	 */
	public static function setThreadPriority(priority:ThreadPriority):Bool
	{
		return gx.system._internal.ThreadPriorityNative.set(priority);
	}

	/** Presents an immediate host alert when possible, falling back to trace output. */
	public static function alert(message:String, title:String = "Graphaxe"):Void
	{
		#if macro
		return;
		#else
		var resolvedMessage = message != null ? message : "";
		var resolvedTitle = title != null ? title : "Graphaxe";
		try
		{
			var currentApp = lime.app.Application.current;
			if (currentApp != null && currentApp.window != null)
			{
				currentApp.window.alert(resolvedMessage, resolvedTitle);
				return;
			}

			#if (js && html5)
			js.Browser.alert(resolvedTitle + "\n\n" + resolvedMessage);
			return;
			#end
		}
		catch (_:Dynamic) {}

		trace(resolvedTitle + ": " + resolvedMessage);
		#end
	}

	/** Reports a failure independently of the renderer. Windows C++ uses a bounded,
	 * wrapped native dialog with scrollable/copyable details. Other hosts receive a
	 * bounded summary; callers should log the complete details before presenting it. */
	public static function reportError(summary:String, details:String, title:String = "Graphaxe Runtime Error"):Void
	{
		var resolvedSummary = summary != null ? summary : "Unknown Graphaxe runtime error.";
		var resolvedDetails = details != null ? details : resolvedSummary;
		var resolvedTitle = title != null ? title : "Graphaxe Runtime Error";
		if (resolvedSummary.length > 350) resolvedSummary = resolvedSummary.substr(0, 347) + "...";
		#if (cpp && windows && !macro)
		try {
			if (gx.system._internal.NativeErrorDialog.show(resolvedTitle, resolvedSummary, resolvedDetails)) return;
		} catch (_:Dynamic) {}
		#end
		// Never pass an unbounded exception/stack to an auto-sizing simple message box.
		var wrapped = new StringBuf(), column = 0;
		for (i in 0...resolvedSummary.length) {
			var character = resolvedSummary.charAt(i);
			if (character == "\n") column = 0;
			else if (column >= 72) { wrapped.add("\n"); column = 0; }
			wrapped.add(character); column++;
		}
		alert(wrapped.toString() + "\n\nSee the application log for full details.", resolvedTitle);
	}

	/** Returns process/system memory usage in bytes when available. */
	public static function getSystemMemoryBytes():Float
	{
		#if cpp
		return Gc.memInfo64(Gc.MEM_INFO_USAGE);
		#elseif hl
		return Gc.stats().currentMemory;
		#elseif neko
		return Gc.stats().heap;
		#elseif (js && html5)
		var performance:Dynamic = Browser.window != null ? Browser.window.performance : null;
		if (performance == null) return UNKNOWN_MEMORY_BYTES;

		var memory:Dynamic = Reflect.field(performance, "memory");
		if (memory == null) return UNKNOWN_MEMORY_BYTES;

		var usedHeap:Dynamic = Reflect.field(memory, "usedJSHeapSize");
		return usedHeap == null ? UNKNOWN_MEMORY_BYTES : cast usedHeap;
		#else
		return UNKNOWN_MEMORY_BYTES;
		#end
	}

	/** Alias for `getVideoMemoryBytes()`. */
	public static inline function getGraphicsMemoryBytes(?runtime:GraphaxeRuntime):Float
	{
		return getVideoMemoryBytes(runtime);
	}

	/**
	 * This process's GPU memory in the GPU's own memory, as the operating system counts it (bytes), or
	 * `UNKNOWN_MEMORY_BYTES` where the platform doesn't report it. Read at most four times a second.
	 */
	public static function getDedicatedVideoMemoryBytes():Float
	{
		return gx.system._internal.GpuMemory.refresh() ? gx.system._internal.GpuMemory.dedicatedBytes : UNKNOWN_MEMORY_BYTES;
	}

	/** This process's GPU memory held in shared system memory (an integrated GPU's), as the OS counts it (bytes). */
	public static function getSharedVideoMemoryBytes():Float
	{
		return gx.system._internal.GpuMemory.refresh() ? gx.system._internal.GpuMemory.sharedBytes : UNKNOWN_MEMORY_BYTES;
	}

	/** How much of the GPU's own memory the OS lets this process use now (bytes): past it, the driver starts evicting. */
	public static function getVideoMemoryBudgetBytes():Float
	{
		return gx.system._internal.GpuMemory.refresh() ? gx.system._internal.GpuMemory.budgetBytes : UNKNOWN_MEMORY_BYTES;
	}

	/** Returns GPU memory usage for the active runtime: the OS's figure where it reports one, else the texture ledger's. */
	public static inline function getVideoMemoryBytes(?runtime:GraphaxeRuntime):Float
	{
		var activeRuntime = runtime != null ? runtime : GraphaxeRuntime.current;
		return activeRuntime != null ? activeRuntime.getVideoMemoryBytes() : UNKNOWN_MEMORY_BYTES;
	}

	/** Alias for `getVideoMemoryBytes()`. */
	public static inline function getUsedVideoMemoryBytes(?runtime:GraphaxeRuntime):Float
	{
		return getVideoMemoryBytes(runtime);
	}

	/** Alias for `getVideoMemoryBytes()`. */
	public static inline function getVramBytes(?runtime:GraphaxeRuntime):Float
	{
		return getVideoMemoryBytes(runtime);
	}

	/** Returns the maximum supported texture size. */
	public static inline function getMaxTextureSize(?runtime:GraphaxeRuntime):Int
	{
		var activeRuntime = runtime != null ? runtime : GraphaxeRuntime.current;
		return activeRuntime != null ? activeRuntime.getMaxTextureSize() : UNKNOWN_CAPACITY;
	}

	/** Returns the maximum number of texture slots available for batching. */
	public static inline function getMaxBatchTextureSlots(?runtime:GraphaxeRuntime):Int
	{
		var activeRuntime = runtime != null ? runtime : GraphaxeRuntime.current;
		return activeRuntime != null ? activeRuntime.getMaxBatchTextureSlots() : UNKNOWN_CAPACITY;
	}

	/** Alias for `getMaxBatchTextureSlots()`. */
	public static inline function getEffectiveTextureSlots(?runtime:GraphaxeRuntime):Int
	{
		return getMaxBatchTextureSlots(runtime);
	}

	/** Returns the profile-imposed texture slot cap. */
	public static inline function getProfileTextureSlotCap(?runtime:GraphaxeRuntime):Int
	{
		var activeRuntime = runtime != null ? runtime : GraphaxeRuntime.current;
		return activeRuntime != null ? activeRuntime.getProfileTextureSlotCap() : UNKNOWN_CAPACITY;
	}

	/** Alias for `getProfileTextureSlotCap()`. */
	public static inline function getProfileTextureSlots(?runtime:GraphaxeRuntime):Int
	{
		return getProfileTextureSlotCap(runtime);
	}

	/** Returns the raw texture slot count reported by the backend. */
	public static inline function getReportedTextureSlots(?runtime:GraphaxeRuntime):Int
	{
		var activeRuntime = runtime != null ? runtime : GraphaxeRuntime.current;
		return activeRuntime != null ? activeRuntime.getReportedTextureSlots() : UNKNOWN_CAPACITY;
	}

	/** Alias for `getReportedTextureSlots()`. */
	public static inline function getHardwareTextureSlots(?runtime:GraphaxeRuntime):Int
	{
		return getReportedTextureSlots(runtime);
	}

	/** Returns the backend-detected graphics profile. */
	public static inline function getDetectedGraphicsProfile(?runtime:GraphaxeRuntime):GraphicsProfile
	{
		var activeRuntime = runtime != null ? runtime : GraphaxeRuntime.current;
		return activeRuntime != null ? activeRuntime.getDetectedGraphicsProfile() : GraphicsProfile.BASELINE_CONSTRAINED;
	}

	/** Returns the resolved graphics profile used by the runtime. */
	public static inline function getResolvedGraphicsProfile(?runtime:GraphaxeRuntime):GraphicsProfile
	{
		var activeRuntime = runtime != null ? runtime : GraphaxeRuntime.current;
		return activeRuntime != null ? activeRuntime.getResolvedGraphicsProfile() : GraphicsProfile.BASELINE_CONSTRAINED;
	}

	/** Alias for `getResolvedGraphicsProfile()`. */
	public static inline function getGraphicsProfile(?runtime:GraphaxeRuntime):GraphicsProfile
	{
		return getResolvedGraphicsProfile(runtime);
	}

	/** Returns a human-readable graphics profile summary. */
	public static inline function getGraphicsProfileSummary(?runtime:GraphaxeRuntime):String
	{
		var activeRuntime = runtime != null ? runtime : GraphaxeRuntime.current;
		return activeRuntime != null ? activeRuntime.getGraphicsProfileSummary() : "profile unavailable";
	}

	/** Returns whether texture arrays are supported. */
	public static inline function supportsTextureArrays(?runtime:GraphaxeRuntime):Bool
	{
		var activeRuntime = runtime != null ? runtime : GraphaxeRuntime.current;
		return activeRuntime != null && activeRuntime.supportsTextureArrays();
	}

	/** Returns whether a packed texture family is supported. */
	public static inline function supportsPackedTextureFamily(family:PackedTextureVariantFamily, ?runtime:GraphaxeRuntime):Bool
	{
		var activeRuntime = runtime != null ? runtime : GraphaxeRuntime.current;
		return activeRuntime != null ? activeRuntime.supportsPackedTextureFamily(family) : family == null || family == PackedTextureVariantFamily.RAW;
	}

	/** Returns a textual explanation for texture-array support status. */
	public static inline function getTextureArraySupportReason(?runtime:GraphaxeRuntime):String
	{
		var activeRuntime = runtime != null ? runtime : GraphaxeRuntime.current;
		return activeRuntime != null ? activeRuntime.getTextureArraySupportReason() : "runtime unavailable";
	}

	/** Returns whether particle instancing is supported. */
	public static inline function supportsParticleInstancing(?runtime:GraphaxeRuntime):Bool
	{
		var activeRuntime = runtime != null ? runtime : GraphaxeRuntime.current;
		return activeRuntime != null && activeRuntime.supportsParticleInstancing();
	}
}
