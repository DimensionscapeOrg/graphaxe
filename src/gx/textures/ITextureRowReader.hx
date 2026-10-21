package gx.textures;

import haxe.io.Bytes;

/** Owned CPU transport. Opening may be asynchronous; reads occur only after ready.
 * Consumers supporting background rows must also recognize IAsyncTextureRowReader and yield on
 * zero rows; ready alone does not make an asynchronous strip available to synchronous readRows.
 * readRows fills caller-owned storage with complete pixel/block rows, without retaining it.
 * close is idempotent and must also close any source delivered after cancellation.
 */
interface ITextureRowReader {
	var ready(get,never):Bool;
	var error(get,never):Dynamic;
	function readRows(row:Int,count:Int,destination:Bytes):Void;
	function close():Void;
}
