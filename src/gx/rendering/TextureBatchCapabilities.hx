package gx.rendering;

/** Immutable transport facts for one compatible pressure window, not packing policy.
 * Array slots are zero when arrays are unavailable, one for non-hybrid SDF, and
 * the available sampler count for base material's multi-array path. 2D and array
 * paths remain separate. Regions can be disabled by sampling or source UVs: `allowsRegions`
 * is for all of the window's textures, `allowsRegion` for one. */
class TextureBatchCapabilities {
	public var textureSlots(default,null):Int;
	public var arraySlots(default,null):Int;
	public var allowsRegions(default,null):Bool;
	/** True only for GX's exact standard Material path, not SDF/custom/3D. */
	public var standardBatchShaders(default,null):Bool;
	public var contextKey(default,null):String;
	public var key(default,null):String;
	/** What {@link samplingOf} gives for the white pixel that plain colors are drawn from, which looks the same however it's sampled. */
	public static inline var SAMPLED_ANY_WAY:Int = -1;
	private var samplings:Array<Int>;
	private var regions:Array<Bool>;
	/**
	 * @param samplings What {@link samplingOf} gives for each texture of the window, or `null` where all are sampled alike.
	 * @param regions What {@link allowsRegion} gives for each, or `null` where it's `allowsRegions` for all.
	 */
	public function new(textureSlots:Int,arraySlots:Int,allowsRegions:Bool,contextKey:String,standardBatchShaders:Bool=false,?samplings:Array<Int>,?regions:Array<Bool>) {
		if (textureSlots < 1 || arraySlots < 0 || arraySlots > textureSlots || contextKey == null)
			throw new gx.errors.ArgumentError("Invalid texture batch capabilities.");
		this.textureSlots = textureSlots; this.arraySlots = arraySlots;
		this.allowsRegions = allowsRegions; this.contextKey = contextKey;
		this.standardBatchShaders=standardBatchShaders;
		this.samplings=samplings;this.regions=regions;
		key = contextKey + ":" + textureSlots + ":" + arraySlots + ":" + allowsRegions + ":" + standardBatchShaders;
	}
	/**
	 * How the texture at `index` of the window is sampled, as a number that's the same for all that are sampled alike. A
	 * texture, or an array, is sampled one way in a draw: what is moved onto one page or into one array and isn't sampled
	 * alike ends the draw at every change.
	 */
	public function samplingOf(index:Int):Int return samplings==null ? 0 : samplings[index];
	/** Whether the texture at `index` of the window could be drawn from a part of a page: not where it repeats, or is drawn beyond its edge. */
	public function allowsRegion(index:Int):Bool return regions==null ? allowsRegions : regions[index];
}
