package gx.rendering;

/** Standard 2D batch transport and required sampler count; excludes custom materials, SDF and filters.
 * A backend may satisfy multiple counts with one compatible program capacity.
 * `fastQuad` describes the separate standalone quad shader and is valid only for SINGLE/1.
 */
class BatchShaderVariant {
	public final mode:TextureBatchMode;
	public final samplers:Int;
	/** Standalone fast-quad program used when a single quad leaves the batcher. */
	public final fastQuad:Bool;
	public final key:Int;
	public function new(mode:TextureBatchMode,samplers:Int=1,fastQuad:Bool=false) {
		if((mode!=SINGLE && mode!=MULTI_SAMPLER && mode!=TEXTURE_ARRAY && mode!=MULTI_ARRAY_SAMPLER)
			|| samplers<1 || samplers>256 || ((mode==SINGLE || mode==TEXTURE_ARRAY) && samplers!=1)
			|| ((mode==MULTI_SAMPLER || mode==MULTI_ARRAY_SAMPLER) && samplers<2)
			|| (fastQuad && (mode!=SINGLE || samplers!=1)))
			throw new gx.errors.ArgumentError("Invalid standard batch shader variant.");
		this.mode=mode;this.samplers=samplers;this.fastQuad=fastQuad;key=(cast mode:Int)*257+samplers+(fastQuad ? 2048 : 0);
	}
}
