package gx.rendering;

/** Optional low-level GL/WebGL external-draw transport, not a batching policy.
 * Callers own programs, buffers and state restoration. Integer arguments use GL
 * primitive/index enums; byteOffset is relative to the bound element buffer.
 */
interface IGLInstancingContext {
	function supportsIndexedInstancing():Bool;
	function setVertexAttributeDivisor(location:Int,divisor:Int):Void;
	function drawElementsInstanced(mode:Int,count:Int,indexType:Int,byteOffset:Int,instances:Int):Void;
}
