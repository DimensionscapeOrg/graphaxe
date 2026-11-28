package gx.particles;

import gx.display.Mesh;
import gx.display.MeshBatch;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.particles._internal.ParticleVariantLayout;
import gx.rendering.RenderContext;
import gx.rendering.TextureBatchMode;
import gx.rendering.VertexData;
import gx.rendering._internal.FloatPointer;
import gx.rendering._internal.IndexPointer;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import lime.utils.Float32Array;
import lime.utils.UInt16Array;

/**
 * Draws many small textured quads, each with its own place, turn, size, colour, alpha and texture: the drawing half of
 * a particle system, with no opinion on how the particles move. {@link ParticleEmitter} is one that moves them itself.
 *
 * Write the columns of {@link quads}, set how many are live with `quads.count`, then call
 * {@link setParticlesChanged}:
 *
 * ```haxe
 * var dust = new ParticleBatch(texture, 100);
 * dust.quads.x[0] = 40;
 * dust.quads.y[0] = 30;
 * dust.quads.count = 1;
 * dust.setParticlesChanged();
 * ```
 *
 * Particles are drawn as instances where the runtime can (`GraphaxeRuntime.supportsParticleInstancing`), in one draw
 * with any neighbouring batch of the same texture, and as ordinary meshes where it can't (`drawMode`). Texture
 * variants cut from one atlas page count as one texture, so a whole sprite sheet is still one draw.
 */
class ParticleBatch extends MeshBatch
{
	@:allow(gx.particles)
	@:allow(gx.rendering.BatchProcessor)
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	@:allow(gx._internal.lime.rendering.VulkanRenderContext)
	private static inline var INSTANCE_FLOATS:Int = 20;

	/** The most quads one mesh can index. */
	private static inline var MAX_MESH_QUADS:Int = 16384;

	/** Selects whether the particles are drawn as instances or as ordinary meshes. */
	public var drawMode(get, set):ParticleEmitterDrawMode;
	/** Maximum live particles supported by the batch. */
	public var maxParticles(default, null):Int;
	/** How many particles are live. */
	public var numParticles(get, never):Int;
	/** The particles drawn. After changing them, call {@link setParticlesChanged}. */
	public var quads(default, null):ParticleQuads;
	/** Read-only list of configured texture variants. */
	public var textureVariants(get, never):Array<Texture>;

	private var _drawMode:ParticleEmitterDrawMode = ParticleEmitterDrawMode.AUTO;
	private var geometryDirty:Bool = false;
	private var preparedParticleIndexCount:Int = 0;
	private var seenVariantPlacement:Int = 0;
	private var textureVariantList:Array<Texture>;
	/** One texture for each source the variants are on. */
	private var variantSources:Array<Texture>;
	private var variantArrayCompatible:Bool = false;
	private var variantArrayFamily:TextureArrayFamily;
	private var variantLayouts:Array<ParticleVariantLayout>;

	/**
	 * Creates an empty batch.
	 *
	 * @param texture Primary particle texture.
	 * @param maxParticles Maximum number of live particles.
	 */
	public function new(texture:Texture, maxParticles:Int = 256)
	{
		super();
		this.maxParticles = maxParticles > 0 ? maxParticles : 256;
		quads = new ParticleQuads(this.maxParticles);
		textureVariantList = [texture];
		variantSources = [];
		variantLayouts = [];
		interactive = false;
		material.texture = texture;
		rebuildVariantLayouts();
	}

	/** Marks the particles changed, after writing {@link quads}. */
	public function setParticlesChanged():Void
	{
		refreshGeometry();
	}

	/** Adds another texture variant. */
	public function addTextureVariant(texture:Texture):Void
	{
		if (texture == null) return;
		textureVariantList.push(texture);
		rebuildVariantLayouts();
		if (numParticles > 0) refreshGeometry();
	}

	/** Clears all extra texture variants, keeping the primary texture. */
	public function clearTextureVariants():Void
	{
		var primary = textureVariantList.length > 0 ? textureVariantList[0] : material.texture;
		textureVariantList.resize(0);
		if (primary == null) return;
		this.texture = primary;
	}

	/** Replaces the full texture variant list. */
	public function setTextureVariants(textures:Array<Texture>):Void
	{
		textureVariantList.resize(0);
		if (textures != null)
		{
			for (texture in textures)
			{
				if (texture != null) textureVariantList.push(texture);
			}
		}

		if (textureVariantList.length == 0 && material.texture != null)
		{
			textureVariantList.push(material.texture);
		}
		if (textureVariantList.length == 0)
		{
			return;
		}

		this.texture = textureVariantList[0];
	}

	/** Brings {@link quads} up to date, just before they are read: for a subclass that keeps its particles elsewhere. */
	private function updateQuads():Void {}

	/** Draws nothing, until particles are next marked changed. */
	private inline function clearGeometry():Void
	{
		if (shouldUseInstancedPathForCurrentRuntime()) markGeometryDirty();
		else clear();
	}

	private inline function refreshGeometry():Void
	{
		if (shouldUseInstancedPathForCurrentRuntime()) markGeometryDirty();
		else rebuildBatch();
	}

	private inline function markGeometryDirty():Void
	{
		geometryDirty = true;
		setVertexDataChanged();
	}

	private function rebuildBatch():Void
	{
		geometryDirty = false;
		updateQuads();
		syncVariantPlacement();
		var count = quads.count;
		if (count == 0)
		{
			clear();
			return;
		}

		if (variantSources.length <= 1 && count <= MAX_MESH_QUADS)
		{
			ensureParticleIndexCapacity(count);
			if (vertexData.numVertices != count * 4) vertexData.setNumVertices(count * 4);
			writeQuads(vertexData.rawData, 0, 0, count);
			setVertexDataChanged();
			return;
		}

		// A mesh holds one texture and so many quads: a packet for each run of particles that fits in one.
		clear();
		var layouts = variantLayouts;
		var first = 0;
		while (first < count)
		{
			var layout = layoutAt(layouts, quads.frame[first]);
			var end = first + 1;
			while (end < count && end - first < MAX_MESH_QUADS && layoutAt(layouts, quads.frame[end]).source == layout.source) end++;
			writePacket(layout, first, end);
			first = end;
		}
		super.__setGeometryChanged(true, true);
	}

	private function writePacket(layout:ParticleVariantLayout, first:Int, end:Int):Void
	{
		var packet = acquirePacketFromMaterial(material);
		packet.material.texture = layout.texture;
		var count = end - first;
		packet.vertexData.setNumVertices(count * 4);
		packet.indexData.setNumIndices(count * 6);
		writeQuads(packet.vertexData.rawData, 0, first, end);
		writeQuadIndices(packet.indexData.rawData, 0, count);
		packet.__setGeometryChanged(true, true);
	}

	/** A batch's packets each keep their own texture; the material's is only the first variant's. */
	override private function syncPacketPresentation():Void
	{
		if (!packetPresentationDirty) return;
		for (index in 0...activePacketCount)
		{
			var packet:Mesh = packetMeshes[index];
			var packetTexture = packet.material.texture;
			packet.material.copyFrom(material);
			packet.material.texture = packetTexture;
		}
		packetPresentationDirty = false;
	}

	private function ensureParticleIndexCapacity(count:Int):Void
	{
		var requiredIndices = count * 6;
		if (indexData.numIndices != requiredIndices) indexData.setNumIndices(requiredIndices);
		if (preparedParticleIndexCount >= count) return;
		writeQuadIndices(indexData.rawData, preparedParticleIndexCount, count);
		preparedParticleIndexCount = count;
	}

	private static function writeQuadIndices(indices:UInt16Array, first:Int, end:Int):Void
	{
		var target = new IndexPointer(indices);
		var vertexID = first * 4;
		var offset = first * 6;
		for (_ in first...end)
		{
			target[offset] = vertexID;
			target[offset + 1] = vertexID + 1;
			target[offset + 2] = vertexID + 2;
			target[offset + 3] = vertexID;
			target[offset + 4] = vertexID + 2;
			target[offset + 5] = vertexID + 3;
			vertexID += 4;
			offset += 6;
		}
	}

	/** Writes the corners of particles `first` to `end` as vertices, from quad `targetQuad`. */
	private function writeQuads(vertices:Float32Array, targetQuad:Int, first:Int, end:Int):Void
	{
		var target = new FloatPointer(vertices);
		var layouts = variantLayouts;
		var offset = targetQuad * 4 * VertexData.ELEMENTS_PER_VERTEX;
		var xs = quads.x, ys = quads.y, rotations = quads.rotation, scaleXs = quads.scaleX, scaleYs = quads.scaleY;
		var reds = quads.red, greens = quads.green, blues = quads.blue, alphas = quads.alpha, frames = quads.frame;

		for (index in first...end)
		{
			var layout = layoutAt(layouts, frames[index]);
			var rotation = rotations[index], scaleX = scaleXs[index], scaleY = scaleYs[index];
			var cos = Math.cos(rotation), sin = Math.sin(rotation);
			var x = xs[index], y = ys[index];
			var left = layout.localX * scaleX, right = left + layout.localWidth * scaleX;
			var top = layout.localY * scaleY, bottom = top + layout.localHeight * scaleY;
			// Straight colour: the material premultiplies vertex colour when the batch is built. (An instance is
			// written straight to the GPU, so it premultiplies itself.)
			var red = reds[index], green = greens[index], blue = blues[index], alpha = alphas[index];
			var u1 = layout.u, v1 = layout.v, u2 = u1 + layout.du, v2 = v1 + layout.dv;
			var turned = layout.rotated;

			writeVertex(target, offset, x + cos * left - sin * top, y + sin * left + cos * top, turned ? u2 : u1, v1, red, green, blue, alpha);
			writeVertex(target, offset + VertexData.ELEMENTS_PER_VERTEX, x + cos * right - sin * top, y + sin * right + cos * top, u2, turned ? v2 : v1,
				red, green, blue, alpha);
			writeVertex(target, offset + VertexData.ELEMENTS_PER_VERTEX * 2, x + cos * right - sin * bottom, y + sin * right + cos * bottom,
				turned ? u1 : u2, v2, red, green, blue, alpha);
			writeVertex(target, offset + VertexData.ELEMENTS_PER_VERTEX * 3, x + cos * left - sin * bottom, y + sin * left + cos * bottom, u1,
				turned ? v1 : v2, red, green, blue, alpha);
			offset += VertexData.ELEMENTS_PER_VERTEX * 4;
		}
	}

	private static inline function writeVertex(target:FloatPointer, offset:Int, x:Float, y:Float, u:Float, v:Float, red:Float, green:Float, blue:Float,
			alpha:Float):Void
	{
		target[offset] = x;
		target[offset + 1] = y;
		target[offset + 2] = u;
		target[offset + 3] = v;
		target[offset + 4] = red;
		target[offset + 5] = green;
		target[offset + 6] = blue;
		target[offset + 7] = alpha;
	}

	private static inline function layoutAt(layouts:Array<ParticleVariantLayout>, frame:Int):ParticleVariantLayout
	{
		return frame > 0 && frame < layouts.length ? layouts[frame] : layouts[0];
	}

	private inline function get_drawMode():ParticleEmitterDrawMode
	{
		return _drawMode;
	}

	private function set_drawMode(value:ParticleEmitterDrawMode):ParticleEmitterDrawMode
	{
		var resolved = ParticleEmitterDrawMode.normalize(value);
		if (_drawMode == resolved) return resolved;
		_drawMode = resolved;
		if (numParticles > 0) refreshGeometry();
		return resolved;
	}

	private function get_numParticles():Int
	{
		return quads.count;
	}

	private function get_textureVariants():Array<Texture>
	{
		return textureVariantList;
	}

	override private function set_texture(value:Texture):Texture
	{
		var result = super.set_texture(value);
		if (textureVariantList.length == 0) textureVariantList.push(value);
		else textureVariantList[0] = value;
		rebuildVariantLayouts();
		if (numParticles > 0) refreshGeometry();
		return result;
	}

	private function shouldUseInstancedPathForCurrentRuntime():Bool
	{
		var activeRuntime = runtime;
		if (_drawMode == ParticleEmitterDrawMode.BATCHED || activeRuntime == null || !activeRuntime.supportsParticleInstancing()) return false;
		if (material == null || !material.supportsSingleFastPath()) return false;
		if (variantSources.length <= 1) return true;
		if (variantArrayCompatible && activeRuntime.supportsTextureArrays()) return true;
		return variantSources.length <= activeRuntime.getMaxBatchTextureSlots();
	}

	private function resolveInstancedBatchMode(context:RenderContext):Null<TextureBatchMode>
	{
		if (_drawMode == ParticleEmitterDrawMode.BATCHED || context == null || !context.supportsParticleInstancing()) return null;
		if (material == null || !material.supportsSingleFastPath()) return null;
		if (variantSources.length <= 1) return TextureBatchMode.SINGLE;
		if (variantArrayCompatible && context.supportsTextureArrays()) return TextureBatchMode.TEXTURE_ARRAY;
		return variantSources.length <= context.getMaxBatchTextureSlots() ? TextureBatchMode.MULTI_SAMPLER : null;
	}

	private function rebuildVariantLayouts():Void
	{
		variantLayouts.resize(0);
		variantSources.resize(0);
		variantArrayFamily = null;
		seenVariantPlacement = variantPlacement();

		for (texture in textureVariantList)
		{
			variantLayouts.push(new ParticleVariantLayout(texture, sourceOf(texture)));
		}

		// Sources drawn together as a texture array are all layers of one family
		variantArrayCompatible = true;
		if (variantSources.length <= 1) return;
		for (texture in variantSources)
		{
			var family = texture.data != null ? texture.data.arrayFamily : null;
			if (family == null || texture.data.arrayFamilyLayer < 0 || (variantArrayFamily != null && variantArrayFamily != family))
			{
				variantArrayCompatible = false;
				variantArrayFamily = null;
				return;
			}
			variantArrayFamily = family;
		}
	}

	/** Which of `variantSources` a texture is on, adding it when it is on none. */
	private function sourceOf(texture:Texture):Int
	{
		for (index in 0...variantSources.length)
		{
			if (variantSources[index].data == texture.data) return index;
		}
		return variantSources.push(texture) - 1;
	}

	/** A number that changes when any variant is moved to other storage (`Texture.placementRevision`). */
	private inline function variantPlacement():Int
	{
		var sum = 0;
		for (texture in textureVariantList) sum += texture.placementRevision;
		return sum;
	}

	private inline function syncVariantPlacement():Void
	{
		if (variantPlacement() != seenVariantPlacement) rebuildVariantLayouts();
	}

	/** The meshes hold UVs from before the primary texture moved. */
	override private function __onTexturePlacementChanged():Void
	{
		geometryDirty = true;
	}

	@:allow(gx.rendering.BatchProcessor)
	private inline function __getActiveParticleCount():Int
	{
		return numParticles;
	}

	@:allow(gx.rendering.BatchProcessor)
	private inline function __getInstancedPrimaryTexture():Texture
	{
		return variantSources.length > 0 ? variantSources[0] : material.texture;
	}

	@:allow(gx.rendering.BatchProcessor)
	private inline function __getInstancedTextures():Array<Texture>
	{
		return variantSources;
	}

	@:allow(gx.rendering.BatchProcessor)
	private function __getInstancedArrayFamily():TextureArrayFamily
	{
		if (variantSources.length > 1) return variantArrayFamily;
		var texture = __getInstancedPrimaryTexture();
		return texture != null && texture.data != null ? texture.data.arrayFamily : null;
	}

	@:allow(gx.rendering.BatchProcessor)
	private inline function __getInstancedPrimaryArrayLayer():Int
	{
		var texture = __getInstancedPrimaryTexture();
		return texture != null && texture.data != null ? texture.data.arrayFamilyLayer : -1;
	}

	@:allow(gx.rendering.BatchProcessor)
	private function __getInstancedBatchMode(context:RenderContext):Null<TextureBatchMode>
	{
		return resolveInstancedBatchMode(context);
	}

	@:allow(gx.rendering.BatchProcessor)
	private inline function __usesInstancedDrawPath(context:RenderContext):Bool
	{
		return resolveInstancedBatchMode(context) != null;
	}

	@:allow(gx.rendering.BatchProcessor)
	private function __ensureCpuGeometry():Void
	{
		if (geometryDirty) rebuildBatch();
	}

	/** Measuring every particle of every frame takes as long as drawing them. */
	override private function __measureExtent():Int
	{
		return gx.display.DisplayObject.EXTENT_ANYWHERE;
	}

	/** Measured from the particles: the instanced path builds no geometry to measure. */
	override private function getMeshBounds():Rectangle
	{
		if (!_boundsDirty) return _boundsCache;
		_boundsDirty = false;
		updateQuads();
		syncVariantPlacement();
		if (quads.count == 0) return _boundsCache.setTo(0.0, 0.0, 0.0, 0.0);

		var left = Math.POSITIVE_INFINITY, top = Math.POSITIVE_INFINITY, right = Math.NEGATIVE_INFINITY, bottom = Math.NEGATIVE_INFINITY;
		for (index in 0...quads.count)
		{
			var layout = layoutAt(variantLayouts, quads.frame[index]);
			var cos = Math.cos(quads.rotation[index]), sin = Math.sin(quads.rotation[index]);
			var a = cos * quads.scaleX[index], b = sin * quads.scaleX[index], c = -sin * quads.scaleY[index], d = cos * quads.scaleY[index];
			var halfWidth = layout.localWidth * 0.5, halfHeight = layout.localHeight * 0.5;
			var middleX = layout.localX + halfWidth, middleY = layout.localY + halfHeight;
			var x = quads.x[index] + a * middleX + c * middleY, y = quads.y[index] + b * middleX + d * middleY;
			var reachX = Math.abs(a) * halfWidth + Math.abs(c) * halfHeight, reachY = Math.abs(b) * halfWidth + Math.abs(d) * halfHeight;
			if (x - reachX < left) left = x - reachX;
			if (x + reachX > right) right = x + reachX;
			if (y - reachY < top) top = y - reachY;
			if (y + reachY > bottom) bottom = y + reachY;
		}
		return _boundsCache.setTo(left, top, right - left, bottom - top);
	}

	/** A non-batchable batch is drawn from its CPU geometry as is. */
	override private function __prepareStandaloneDraw():Void
	{
		__ensureCpuGeometry();
	}

	@:allow(gx.rendering.BatchProcessor)
	private function __writeInstanceData(target:Float32Array, startInstance:Int, transform:Matrix, alpha:Float, selectorOffset:Int = 0):Int
	{
		if (target == null || transform == null || numParticles == 0) return 0;

		updateQuads();
		syncVariantPlacement();
		var count = quads.count;
		var layouts = variantLayouts;
		var xs = quads.x, ys = quads.y, rotations = quads.rotation, scaleXs = quads.scaleX, scaleYs = quads.scaleY;
		var reds = quads.red, greens = quads.green, blues = quads.blue, alphas = quads.alpha, frames = quads.frame;
		var offset = startInstance * INSTANCE_FLOATS;
		var out = new FloatPointer(target);
		var parentA = transform.a;
		var parentB = transform.b;
		var parentC = transform.c;
		var parentD = transform.d;
		var parentTx = transform.tx;
		var parentTy = transform.ty;
		var parentAlpha = alpha < 0.0 ? 0.0 : (alpha > 1.0 ? 1.0 : alpha);
		var premultiply = material != null && material.usesPremultipliedVertexColor();
		// The frame last drawn, kept to hand: most particles show the same one as the particle before
		var shown = -1;
		var rotated = false;
		var selector = 0.0, layer = 0.0, rectX = 0.0, rectY = 0.0, rectWidth = 0.0, rectHeight = 0.0, u = 0.0, v = 0.0, du = 0.0, dv = 0.0;

		for (index in 0...count)
		{
			if (frames[index] != shown)
			{
				shown = frames[index];
				var layout = layoutAt(layouts, shown);
				rotated = layout.rotated;
				selector = layout.source + selectorOffset;
				layer = layout.arrayLayer >= 0 ? layout.arrayLayer : 0.0;
				rectX = layout.rectX;
				rectY = layout.rectY;
				rectWidth = layout.rectWidth;
				rectHeight = layout.rectHeight;
				u = layout.u;
				v = layout.v;
				du = layout.du;
				dv = layout.dv;
			}
			var drawAlpha = alphas[index] * parentAlpha;
			var tint = premultiply ? drawAlpha : 1.0;
			var rotation = rotations[index], scaleX = scaleXs[index], scaleY = scaleYs[index];
			var cos = 1.0, sin = 0.0;
			if (rotation != 0.0)
			{
				cos = Math.cos(rotation);
				sin = Math.sin(rotation);
			}
			var a = cos * scaleX, b = sin * scaleX, c = -sin * scaleY, d = cos * scaleY;
			// A frame on its side is drawn with its basis swapped: see ParticleVariantLayout
			var across = rotated ? 2 : 0, down = rotated ? 0 : 2;
			var x = xs[index], y = ys[index];

			out[offset + across] = parentA * a + parentC * b;
			out[offset + across + 1] = parentB * a + parentD * b;
			out[offset + down] = parentA * c + parentC * d;
			out[offset + down + 1] = parentB * c + parentD * d;
			out[offset + 4] = parentA * x + parentC * y + parentTx;
			out[offset + 5] = parentB * x + parentD * y + parentTy;
			out[offset + 6] = selector;
			out[offset + 7] = layer;
			out[offset + 8] = rectX;
			out[offset + 9] = rectY;
			out[offset + 10] = rectWidth;
			out[offset + 11] = rectHeight;
			out[offset + 12] = u;
			out[offset + 13] = v;
			out[offset + 14] = du;
			out[offset + 15] = dv;
			out[offset + 16] = reds[index] * tint;
			out[offset + 17] = greens[index] * tint;
			out[offset + 18] = blues[index] * tint;
			out[offset + 19] = drawAlpha;
			offset += INSTANCE_FLOATS;
		}

		return count;
	}
}
