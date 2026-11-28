#if telemetry
package gx.rendering._internal;

/** A context that can list the textures it holds, for the profiler. */
@:dox(hide)
interface ITextureInventoryContext
{
	/** @return Every texture on the graphics card: its name, width, height, bytes there, and bytes of it kept in memory too. */
	function listTextures():Array<TextureInventoryEntry>;
}

@:dox(hide)
typedef TextureInventoryEntry =
{
	var name:String;
	var width:Int;
	var height:Int;
	var bytes:Float;
	var keptBytes:Float;
}
#end
