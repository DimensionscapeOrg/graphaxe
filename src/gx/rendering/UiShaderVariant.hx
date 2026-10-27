package gx.rendering;

import gx.errors.ArgumentError;
import gx.filters.FragmentFilter;

/** Immutable CPU description of an SDF program or one fragment-filter pass.
 * Contains no textures, filter instances or backend handles. Filter sources use
 * the existing FragmentFilter shader contract, not a backend pipeline object.
 */
class UiShaderVariant
{
	public final key:String;
	public final isDistanceField:Bool;
	public final mode:TextureBatchMode;
	public final samplers:Int;
	public final distanceMode:String;
	public final multiChannel:Bool;
	public final sourceSampling:Bool;
	public final filterKey:String;
	public final vertexSource:String;
	public final fragmentSource:String;
	public final usesDefaultVertex:Bool;

	private function new(mode:TextureBatchMode, samplers:Int, distanceMode:String, multiChannel:Bool,
		sourceSampling:Bool, filterKey:String, vertexSource:String, fragmentSource:String, usesDefaultVertex:Bool)
	{
		this.mode = mode;
		this.samplers = samplers;
		this.distanceMode = distanceMode;
		this.multiChannel = multiChannel;
		this.sourceSampling = sourceSampling;
		this.filterKey = filterKey;
		this.vertexSource = vertexSource;
		this.fragmentSource = fragmentSource;
		this.usesDefaultVertex = usesDefaultVertex;
		isDistanceField = filterKey == null;
		key = isDistanceField ? 'sdf:$mode:$samplers:$distanceMode:$multiChannel:$sourceSampling' : 'filter:$filterKey:$samplers';
	}

	/** Exact SDF/MSDF transport. Shadow always enables sourceSampling;
	 * other effects can also need it for source-relative sampling bounds.
	 * MULTI_ARRAY_SAMPLER is not an SDF transport.
	 */
	public static function distanceField(mode:TextureBatchMode, samplers:Int = 1,
		distanceMode:String = SDFMaterial.MODE_BASIC, multiChannel:Bool = false, sourceSampling:Bool = false):UiShaderVariant
	{
		if ((mode != SINGLE && mode != MULTI_SAMPLER && mode != TEXTURE_ARRAY)
			|| samplers < 1 || samplers > 256 || (mode != MULTI_SAMPLER && samplers != 1)
			|| (mode == MULTI_SAMPLER && samplers < 2)
			|| (distanceMode != SDFMaterial.MODE_BASIC && distanceMode != SDFMaterial.MODE_OUTLINE
				&& distanceMode != SDFMaterial.MODE_GLOW && distanceMode != SDFMaterial.MODE_SHADOW))
			throw new ArgumentError("Invalid distance-field shader variant.");
		return new UiShaderVariant(mode, samplers, distanceMode, multiChannel, sourceSampling || distanceMode == SDFMaterial.MODE_SHADOW, null, null, null, false);
	}

	/** Snapshot one actual pass, not a compound filter's wrapper. Use
	 * filter.getShaderVariants() to enumerate built-in compound filters.
	 */
	public static function filterPass(filter:FragmentFilter, samplers:Int = 0):UiShaderVariant
	{
		if (filter == null) throw new ArgumentError("Filter preparation needs a pass.");
		if (samplers == 0) samplers = 1 + filter.getTextureInputs().length;
		return filterProgram(filter.getProgramKey(), filter.getVertexShaderSource(), filter.getFragmentShaderSource(),
			filter.usesDefaultVertexShaderSource(), samplers);
	}

	/** Snapshot the existing filter program contract. A key must identify identical
	 * sources/vertex contract, just as on the ordinary drawing path. Changing sources
	 * requires a new key. Uniform values, pass sizes and input textures are not retained.
	 */
	public static function filterProgram(key:String, vertexSource:String, fragmentSource:String,
		usesDefaultVertex:Bool = true, samplers:Int = 1):UiShaderVariant
	{
		if (key == null || key.length == 0 || vertexSource == null || vertexSource.length == 0
			|| fragmentSource == null || fragmentSource.length == 0 || samplers < 1 || samplers > 256)
			throw new ArgumentError("Invalid filter shader variant.");
		return new UiShaderVariant(SINGLE, samplers, null, false, false, key, vertexSource, fragmentSource, usesDefaultVertex);
	}
}
