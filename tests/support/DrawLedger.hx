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
import gx.textures.TextureData;
import lime.utils.Float32Array;
import lime.utils.UInt16Array;

/** One corner of a triangle, or one particle: its numbers, and the pixels it is drawn from, whichever way they were bound. */
typedef Corner = {
	final numbers:Array<Float>;
	final picture:TextureData;
	/** Null for a plain color, which is the same however it is sampled. **/
	final sampler:Null<SamplerState>;
	final blend:String;
	final material:Null<Material>;
	final scale:Float;
}

/**
 * Draws nothing, and writes down for every corner it is given where it is, its color, and which pixels it reads. Two ways of
 * handing over the same things then read the same, however they were put together. It throws at what no card could draw.
 */
class DrawLedger extends GLRenderContext {
	public final corners:Array<Corner> = [];
	/** For each draw, how many corners it had. **/
	public final draws:Array<Int> = [];
	public var quads:Int = 0;

	final slots:Int;
	final arrays:Bool;
	final additive:Bool;
	final fast:Bool;
	final sampling:Bool;

	/** `slots`: how many textures a draw may read. `additive`: ADD can be drawn as NORMAL without alpha. `fast`: single quads are drawn at once. **/
	public function new(slots:Int, arrays:Bool, additive:Bool = false, fast:Bool = false, sampling:Bool = false) {
		super();
		this.slots = slots;
		this.arrays = arrays;
		this.additive = additive;
		this.fast = fast;
		this.sampling = sampling;
	}

	override public function getMaxBatchTextureSlots():Int return slots;

	override public function supportsTextureArrays():Bool return arrays;

	override public function supportsOpaqueNormalAdditiveBatching():Bool return additive;

	override public function supportsTextureSamplingData():Bool return sampling;

	override public function supportsParticleInstancing():Bool return true;

	override public function drawFastQuadMesh(mesh:Mesh, transform:Matrix, alpha:Float):Bool {
		if (!fast) return false;
		var raw = new Float32Array(4 * 8), blend:String = mesh.blendMode;
		mesh.material.copyQuadVertexDataToRaw(mesh.vertexData, raw, 0, transform, alpha);
		if (additive && blend == BlendMode.ADD) {
			blend = BlendMode.NORMAL;
			for (i in 0...4) raw[i * 8 + 7] = 0;
		}
		for (at in [0, 1, 2, 0, 2, 3]) note([for (i in 0...8) raw[at * 8 + i]], mesh.material.texture == null ? null : mesh.material.texture.data, mesh.material.samplerState, blend, mesh.material, 1);
		draws.push(6);
		quads++;
		return true;
	}

	override public function drawMeshBatch(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int, blendMode:BlendMode, info:BatchTextureInfo,
			quadCount:Int, useCanonicalQuadIndices:Bool = false, ?samplerState:SamplerState, ?material:Material, materialScale:Float = 1.0):Void {
		var stride = material.getVertexFormat().stride;
		if (vertexCount > 65536) throw '$vertexCount vertices are more than an index can say';
		if (vertices.length < vertexCount * stride || (!useCanonicalQuadIndices && indices.length < indexCount)) throw "Less is given than is said";
		if (useCanonicalQuadIndices && (indexCount != Std.int(vertexCount / 4) * 6 || vertexCount % 4 != 0)) throw '$indexCount indices for $vertexCount vertices of quads';
		var bound = info.mode == TextureBatchMode.MULTI_SAMPLER ? info.textures.length : info.mode == TextureBatchMode.MULTI_ARRAY_SAMPLER ? info.arrayFamilies.length : 1;
		if (bound > slots) throw '$bound textures where $slots can be read';
		for (i in 0...indexCount) {
			var at = useCanonicalQuadIndices ? Std.int(i / 6) * 4 + [0, 1, 2, 0, 2, 3][i % 6] : indices[i];
			if (at >= vertexCount) throw 'Index $at of $vertexCount vertices';
			var numbers = [for (k in 0...stride) vertices[at * stride + k]], source = read(info, at, samplerState);
			if (info.samplingData != null) {
				if (info.samplingVertexCount != vertexCount) throw "Sampling is told of other vertices than there are";
				for (k in 0...6) numbers.push(info.samplingData[at * 6 + k]);
			}
			note(numbers, source.picture, source.sampler, blendMode, material, materialScale);
		}
		draws.push(indexCount);
		quads += quadCount;
	}

	override public function drawParticleBatch(instanceData:Float32Array, instanceCount:Int, blendMode:BlendMode, info:BatchTextureInfo, ?samplerState:SamplerState):Void {
		if (info.mode == TextureBatchMode.MULTI_SAMPLER && info.textures.length > slots) throw '${info.textures.length} textures where $slots can be read';
		for (i in 0...instanceCount) {
			var numbers = [for (k in 0...20) instanceData[i * 20 + k]], slot = Std.int(numbers[6]), layer = Std.int(numbers[7]);
			// Which one of those that are bound is said by the picture
			numbers[6] = numbers[7] = 0;
			note(numbers, info.mode == TextureBatchMode.TEXTURE_ARRAY ? info.arrayFamily.getTextureDataAt(layer) : info.mode == TextureBatchMode.MULTI_SAMPLER ? of(info.textures, slot).data : info.texture.data,
				samplerState, blendMode, null, 1);
		}
		draws.push(instanceCount);
	}

	function read(info:BatchTextureInfo, at:Int, whole:SamplerState):{picture:TextureData, sampler:SamplerState} {
		if (info.mode != TextureBatchMode.SINGLE && info.selectorCount < 1) throw "Nothing says which picture is meant";
		return switch (info.mode) {
			case TextureBatchMode.MULTI_SAMPLER:
				var slot = number(info.selectorData[at]);
				{picture: of(info.textures, slot).data, sampler: info.samplerAt(slot, whole)};
			case TextureBatchMode.TEXTURE_ARRAY:
				{picture: info.arrayFamily.getTextureDataAt(number(info.selectorData[at])), sampler: whole};
			case TextureBatchMode.MULTI_ARRAY_SAMPLER:
				var slot = number(info.selectorData[at]);
				{picture: of(info.arrayFamilies, slot).getTextureDataAt(number(info.secondarySelectorData[at])), sampler: info.samplerAt(slot, whole)};
			default:
				{picture: info.texture == null ? null : info.texture.data, sampler: whole};
		}
	}

	static function number(selector:Float):Int {
		if (selector != Std.int(selector)) throw 'There is no picture $selector';
		return Std.int(selector);
	}

	static function of<T>(from:Array<T>, at:Int):T {
		if (at < 0 || at >= from.length || from[at] == null) throw 'Picture $at of ${from.length}';
		return from[at];
	}

	function note(numbers:Array<Float>, picture:TextureData, sampler:SamplerState, blend:String, material:Material, scale:Float):Void {
		var white = Texture.sharedWhitePixel().data;
		if (picture == null) picture = white;
		// Nor does it matter which part of a white pixel is read
		if (picture == white && material != null) numbers[2] = numbers[3] = 0;
		corners.push({numbers: numbers, picture: picture, sampler: picture == white || sampler == null ? null : sampler.clone(), blend: blend, material: material, scale: material != null && material.requiresMatchingBatchRenderScale() ? scale : 1});
	}

	/** Null if `other` was told to draw just the same corners in the same order, or else what is different first. **/
	public static function unlike(is:Array<Corner>, should:Array<Corner>):Null<String> {
		for (i in 0...(is.length < should.length ? is.length : should.length)) {
			var a = is[i], b = should[i];
			if (a.picture != b.picture) return 'corner $i reads another picture';
			if (a.blend != b.blend) return 'corner $i is drawn as ${a.blend}, not ${b.blend}';
			if ((a.sampler == null) != (b.sampler == null) || (a.sampler != null && !a.sampler.equals(b.sampler))) return 'corner $i is sampled in another way';
			if (Math.abs(a.scale - b.scale) > 0.001) return 'corner $i is drawn for scale ${a.scale}, not ${b.scale}';
			if ((a.material == null) != (b.material == null) || (a.material != null && a.material != b.material && !a.material.canShareBatchMaterialWith(b.material)
				&& !(a.material.supportsSingleFastPath() && b.material.supportsSingleFastPath()))) return 'corner $i has another material';
			if (a.numbers.length != b.numbers.length) return 'corner $i has ${a.numbers.length} numbers, not ${b.numbers.length}';
			for (k in 0...a.numbers.length) if (!(Math.abs(a.numbers[k] - b.numbers[k]) < 0.0001)) return 'number $k of corner $i is ${a.numbers[k]}, not ${b.numbers[k]}';
		}
		return is.length == should.length ? null : '${is.length} corners, not ${should.length}';
	}
}
