package support;

import gx._internal.lime.rendering.GLRenderContext;
import gx.display.BlendMode;
import gx.display.Mesh;
import gx.math.Matrix;
import gx.rendering.BatchTextureInfo;
import gx.rendering.Material;
import gx.rendering.SamplerState;
import gx.rendering.TextureBatchMode;
import gx.textures.Texture;
import lime.utils.Float32Array;
import lime.utils.UInt16Array;

/** Notes what it's told to draw: for each batch, how many quads, which pictures, and how they're sampled. */
class RecordingContext extends GLRenderContext
{
	public var log:Array<String> = [];
	public var names:Map<Texture, String>;
	public var slots:Int = 8;
	public var arrays:Bool = false;

	override public function getMaxBatchTextureSlots():Int return slots;

	override public function supportsTextureArrays():Bool return arrays;

	override public function drawFastQuadMesh(mesh:Mesh, transform:Matrix, alpha:Float):Bool
	{
		log.push("fast");
		return true;
	}

	override public function drawMeshBatch(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int, blendMode:BlendMode, info:BatchTextureInfo,
			quadCount:Int, useCanonicalQuadIndices:Bool = false, ?samplerState:SamplerState, ?material:Material, materialScale:Float = 1.0):Void
	{
		var pictures = switch (info.mode)
		{
			case TextureBatchMode.SINGLE: [info.texture];
			case TextureBatchMode.MULTI_SAMPLER: info.textures;
			default: null;
		};
		var drawn = if (pictures != null) [for (picture in pictures) picture == null ? "none" : names[picture]].join("+");
			else if (info.mode == TextureBatchMode.TEXTURE_ARRAY) "array " + info.arrayFamily.id;
			else "arrays " + [for (family in info.arrayFamilies) family.id].join("+");
		var ways:Array<String> = [];
		if (info.samplers == null) ways.push(samplerState.smoothing);
		else for (i in 0...info.samplers.length)
		{
			// How a plain color is sampled is nothing to it.
			if (pictures != null && names[pictures[i]] == "white") continue;
			if (!ways.contains(info.samplers[i].smoothing)) ways.push(info.samplers[i].smoothing);
		}
		log.push(quadCount + ": " + drawn + ", " + ways.join("+"));
	}
}
