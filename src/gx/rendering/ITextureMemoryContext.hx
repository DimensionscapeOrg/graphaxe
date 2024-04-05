package gx.rendering;

/** Optional low-level diagnostics. Queries never upload or initialize resources.
 * Resource queries report only actual context allocations, including incomplete
 * preparations. Family storage and a member's separate 2D copy are independent.
 */
interface ITextureMemoryContext {
	function getTextureMemoryStats():TextureMemoryStats;
	function getTextureDataMemoryBytes(data:gx.textures.TextureData):Float;
	function getTextureArrayMemoryBytes(family:gx.textures.TextureArrayFamily):Float;
}
