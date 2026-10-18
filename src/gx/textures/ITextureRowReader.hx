package gx.textures;

import haxe.io.Bytes;

/** Owned CPU transport. Opening may be asynchronous; reads occur only after ready.
 * readRows fills caller-owned storage with complete pixel/block rows, without retaining it.
 * close is idempotent and must also close any source delivered after cancellation.
 */
interface ITextureRowReader {
	var ready(get,never):Bool;
	var error(get,never):Dynamic;
	function readRows(row:Int,count:Int,destination:Bytes):Void;
	function close():Void;
}
