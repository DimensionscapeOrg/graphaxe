package gx.rendering;

/** Exact standard 2D batch transport; excludes custom materials, SDF and filters. */
class BatchShaderVariant {
	public final mode:TextureBatchMode;
	public final samplers:Int;
	public final key:Int;
	public function new(mode:TextureBatchMode,samplers:Int=1) {
		if((mode!=SINGLE && mode!=MULTI_SAMPLER && mode!=TEXTURE_ARRAY && mode!=MULTI_ARRAY_SAMPLER)
			|| samplers<1 || samplers>256 || ((mode==SINGLE || mode==TEXTURE_ARRAY) && samplers!=1)
			|| ((mode==MULTI_SAMPLER || mode==MULTI_ARRAY_SAMPLER) && samplers<2))
			throw new gx.errors.ArgumentError("Invalid standard batch shader variant.");
		this.mode=mode;this.samplers=samplers;key=(cast mode:Int)*257+samplers;
	}
}
