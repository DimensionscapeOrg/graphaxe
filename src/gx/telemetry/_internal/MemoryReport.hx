#if telemetry
package gx.telemetry._internal;

import gx.rendering._internal.ITextureInventoryContext;
import gx.runtime.GraphaxeRuntime;

/**
 * What the program's memory is made of, for the `memory/report` record: the figure the operating system gives, split
 * between what Graphaxe knows of. It takes milliseconds to work out, so it is sent once in many frames.
 */
@:dox(hide)
class MemoryReport
{
	/** The frames between two reports. */
	public static inline final INTERVAL_FRAMES:Int = 300;
	/** The first frame there is one after: by then a program has usually loaded what it starts with. */
	public static inline final FIRST_FRAME:Int = 30;

	private static inline final MOST_TEXTURES:Int = 24;
	private static inline final MOST_BLOCKS:Int = 40;
	private static inline final LARGE_BLOCK:Float = 1048576.0;

	/** @return Whether `frame` is one to send a report with. */
	public static inline function isDue(frame:Int):Bool
	{
		return frame == FIRST_FRAME || frame % INTERVAL_FRAMES == 0;
	}

	/**
	 * @return `total`, the whole program's bytes where the system says; `kinds`, what is in them, each with its `name`,
	 * `bytes`, how many it is of where that says something, and what larger one it is `inside`; `graphics`, the same on the
	 * graphics card; the largest `textures`; and the largest `blocks` of memory that aren't of the Haxe heap.
	 */
	public static function build(runtime:GraphaxeRuntime):Dynamic
	{
		var kinds:Array<Dynamic> = [];
		var graphics:Array<Dynamic> = [];
		var report:Dynamic = {kinds: kinds, graphics: graphics};
		var known = 0.0;

		#if cpp
		var reserved:Float = cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_RESERVED);
		kinds.push({name: "Haxe heap", bytes: reserved});
		kinds.push({name: "in use", bytes: (cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_USAGE) : Float), inside: "Haxe heap"});
		kinds.push({name: "in large blocks, such as pictures", bytes: (cpp.vm.Gc.memInfo64(cpp.vm.Gc.MEM_INFO_LARGE) : Float), inside: "Haxe heap"});
		known += reserved;
		#elseif js
		var memory:Dynamic = js.Syntax.code("(typeof performance !== 'undefined' && performance.memory) ? performance.memory : null");
		if (memory != null)
		{
			kinds.push({name: "JavaScript heap", bytes: memory.totalJSHeapSize});
			kinds.push({name: "in use", bytes: memory.usedJSHeapSize, inside: "JavaScript heap"});
		}
		#end

		var fonts = gx.text.Font.__loadedFiles();
		if (fonts.length > 0)
		{
			var bytes = 0.0;
			for (font in fonts) bytes += font.bytes;
			fonts.sort((a, b) -> a.bytes > b.bytes ? -1 : a.bytes < b.bytes ? 1 : 0);
			kinds.push({name: "Font files", bytes: bytes, count: fonts.length, largest: [for (font in fonts.slice(0, 8)) ([font.name, font.bytes] : Array<Dynamic>)]});
			known += bytes;
		}

		var context:Dynamic = runtime != null ? @:privateAccess runtime.context : null;
		if (Std.isOfType(context, ITextureInventoryContext))
		{
			var textures = (cast context : ITextureInventoryContext).listTextures();
			var kept = 0.0, keptCount = 0, onCard = 0.0;
			for (texture in textures)
			{
				onCard += texture.bytes;
				if (texture.keptBytes <= 0.0) continue;
				kept += texture.keptBytes;
				keptCount++;
			}
			if (keptCount > 0) kinds.push({name: "pictures kept beside their textures", bytes: kept, count: keptCount, inside: #if js "JavaScript heap" #else "Haxe heap" #end});
			graphics.push({name: "Textures", bytes: onCard, count: textures.length});
			textures.sort((a, b) -> a.bytes > b.bytes ? -1 : a.bytes < b.bytes ? 1 : 0);
			report.textures = [for (texture in textures.slice(0, MOST_TEXTURES))
				([texture.name, texture.width, texture.height, texture.bytes, texture.keptBytes] : Array<Dynamic>)];
		}
		var memoryStats = runtime != null ? runtime.getTextureMemoryStats() : null;
		if (memoryStats != null && memoryStats.renderTargetBytes > 0.0)
			graphics.push({name: "render targets", bytes: memoryStats.renderTargetBytes, inside: "Textures"});

		var total = gx.system._internal.ProcessMemory.privateBytes();
		if (total >= 0.0)
		{
			report.total = total;
			if (total > known) kinds.push({name: "Everything else: the graphics driver, sounds, libraries", bytes: total - known});
			var blocks = gx.system._internal.ProcessMemory.largeBlocks(LARGE_BLOCK);
			if (blocks != null)
			{
				blocks.sort((a, b) -> a > b ? -1 : a < b ? 1 : 0);
				var bytes = 0.0;
				for (block in blocks) bytes += block;
				report.blockCount = blocks.length;
				report.blockBytes = bytes;
				report.blocks = blocks.slice(0, MOST_BLOCKS);
			}
		}
		return report;
	}
}
#end
