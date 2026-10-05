package gx.rendering;

/** Immutable transport facts for one compatible pressure window, not packing policy.
 * Array slots are zero when arrays are unavailable, one for non-hybrid SDF, and
 * the available sampler count for base material's multi-array path. 2D and array
 * paths remain separate. Regions can be disabled by sampling or source UVs. */
class TextureBatchCapabilities {
	public var textureSlots(default,null):Int;
	public var arraySlots(default,null):Int;
	public var allowsRegions(default,null):Bool;
	/** True only for GX's exact standard Material path, not SDF/custom/3D. */
	public var standardBatchShaders(default,null):Bool;
	public var contextKey(default,null):String;
	public var key(default,null):String;
	public function new(textureSlots:Int,arraySlots:Int,allowsRegions:Bool,contextKey:String,standardBatchShaders:Bool=false) {
		if (textureSlots < 1 || arraySlots < 0 || arraySlots > textureSlots || contextKey == null)
			throw new gx.errors.ArgumentError("Invalid texture batch capabilities.");
		this.textureSlots = textureSlots; this.arraySlots = arraySlots;
		this.allowsRegions = allowsRegions; this.contextKey = contextKey;
		this.standardBatchShaders=standardBatchShaders;
		key = contextKey + ":" + textureSlots + ":" + arraySlots + ":" + allowsRegions + ":" + standardBatchShaders;
	}
}
