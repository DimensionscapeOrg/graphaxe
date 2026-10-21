package gx.textures;

import haxe.io.Bytes;

/** Optional nonblocking row transport. Returns zero while pending, or 1..count complete rows
 * copied into caller storage. The next request starts at the previous returned end; count may
 * change between polls. Never retains destination. readRows must not wait to emulate this API.
 */
interface IAsyncTextureRowReader extends ITextureRowReader {
	function tryReadRows(row:Int, count:Int, destination:Bytes):Int;
}
