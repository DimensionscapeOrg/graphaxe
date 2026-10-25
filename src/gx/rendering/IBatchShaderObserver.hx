package gx.rendering;

/** Optional observation only. Callbacks may enqueue CPU work, never mutate GPU resources.
 * `samplers` describes the selected built-in program capacity, not the draw's live texture count.
 */
interface IBatchShaderObserver {
	function batchShaderUsed(mode:TextureBatchMode,samplers:Int):Void;
	function batchShaderCompiled(mode:TextureBatchMode,samplers:Int,milliseconds:Float):Void;
	function batchFastQuadUsed():Void;
	function batchFastQuadCompiled(milliseconds:Float):Void;
}
