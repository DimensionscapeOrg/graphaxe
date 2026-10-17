package gx.rendering;

import haxe.io.Bytes;
import gx.textures.Texture;

/**
 * Unpublished GPU storage. Use only outside rendering on the owning current context.
 * uploadRows consumes the supplied bytes before returning; callers may reuse their buffer.
 * Only finish transfers texture ownership. cancel owns no source and is idempotent.
 */
interface ITextureUploadSession
{
	var uploadedRows(get, never):Int;
	var valid(get, never):Bool;
	/** Appends tightly packed pixel rows, or compressed block rows. Final edge blocks are complete. */
	function uploadRows(bytes:Bytes, offset:Int, rows:Int):Void;
	/** Rejects incomplete sessions. The returned GPU-only backing needs owner-driven recovery. */
	function finish():Texture;
	function cancel():Void;
}
