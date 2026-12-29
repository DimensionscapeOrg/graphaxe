package gx.rendering;

import lime.utils.Float32Array;
import lime.utils.UInt16Array;
import gx.display.BlendMode;
import gx.display.Mesh;
import gx.errors.RenderError;
import gx.particles.ParticleBatch;
import gx.math.Matrix;
import gx.rendering._internal.FloatPointer;
import gx.rendering._internal.IndexPointer;
#if telemetry
import gx.rendering._internal.BatchProcessorTelemetryHooks;
#end
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.rendering.VertexDataFormat;

@:dox(hide)
class BatchProcessor
{
	/** Optional usage hook; does not alter GX batching policy. */
	public var textureUsageObserver(default,set):ITextureUsageObserver;
	private var bindingObserver:ITextureBindingObserver;
	private var pressureObserver:ITextureBatchPressureObserver;
	private var capabilityObserver:ITextureBatchCapabilityObserver;
	private var evidenceTextureSlots:Int = 0;
	private var evidenceArraySlots:Int = 0;
	private var evidenceContextKey:String;
	private var evidenceAllowsRegions:Bool = true;
	private var evidenceStandardBatchShaders:Bool = false;
	private var evidenceRegionsEligible:Bool = true;
	private var evidenceTextures:Array<Texture>;
	/** How each of `evidenceTextures` is sampled, and whether it could be drawn from a part of a page. */
	private var evidenceSamplings:Array<Int> = [];
	private var evidenceRegions:Array<Bool> = [];
	private var evidenceLimit:Int = 0;
	private var evidenceBreaks:Int = 0;
	private var evidenceCapacity:Int = 0;
	private var evidenceTruncated:Bool = false;
	private var preserveEvidence:Bool = false;
	private function set_textureUsageObserver(value:ITextureUsageObserver):ITextureUsageObserver {
		if(textureUsageObserver==value)return value;
		textureUsageObserver=value;
		bindingObserver=Std.isOfType(value,ITextureBindingObserver) ? cast value : null;
		pressureObserver=Std.isOfType(value,ITextureBatchPressureObserver) ? cast value : null;
		capabilityObserver=Std.isOfType(value,ITextureBatchCapabilityObserver) ? cast value : null;
		resetEvidenceCapabilities();
		evidenceTextures = pressureObserver != null ? [] : null;
		evidenceLimit = pressureObserver != null ? pressureObserver.getTextureEvidenceLimit() : 0;
		evidenceSamplings.resize(0); evidenceRegions.resize(0);
		evidenceBreaks = 0; evidenceTruncated = false; preserveEvidence = false;
		return value;
	}
	private function noteEvidenceTexture(texture:Texture, regionEligible:Bool = true):Void {
		if (pressureObserver == null || evidenceTruncated) return;
		if (texture == null || texture.data == null) { evidenceTruncated = true; return; }
		if (texture.data.multiBatchPriority != 0) evidenceRegionsEligible = false;
		var sampling = samplingNumber(joiningSampler, texture);
		var region = regionEligible && sampling != TextureBatchCapabilities.SAMPLED_ANY_WAY && (joiningSampler == null || !joiningSampler.repeat);
		var length = evidenceTextures.length;
		if (length > 0 && evidenceTextures[length-1].data == texture.data && evidenceSamplings[length-1] == sampling && evidenceRegions[length-1] == region) return;
		if (length >= evidenceLimit) { evidenceTruncated = true; return; }
		evidenceTextures.push(texture); evidenceSamplings.push(sampling); evidenceRegions.push(region);
	}
	/** The texture that something is noted by: a plain color takes the place of a picture in a draw, that of its white pixel. */
	private static inline function evidenceTexture(source:Texture, material:Material):Texture return source != null ? source : plainTexture(material);
	/** A number for how a texture is sampled that's the same for all that {@link sampledAlike} would have in one draw. */
	private static function samplingNumber(sampler:SamplerState, texture:Texture):Int {
		if (texture.data == Texture.sharedWhitePixel().data) return TextureBatchCapabilities.SAMPLED_ANY_WAY;
		return sampler == null ? 0 : 1 + sampler.smoothingMode * 2 + (sampler.repeat ? 1 : 0);
	}
	private function evidenceIsSampledAlike():Bool {
		var first = TextureBatchCapabilities.SAMPLED_ANY_WAY;
		for (sampling in evidenceSamplings) if (sampling != TextureBatchCapabilities.SAMPLED_ANY_WAY) {
			if (first == TextureBatchCapabilities.SAMPLED_ANY_WAY) first = sampling;
			else if (sampling != first) return false;
		}
		return true;
	}
	private function finishEvidence():Void {
		if (pressureObserver == null) return;
		if (!evidenceTruncated && evidenceBreaks > 0 && evidenceCapacity > 0) {
			if (capabilityObserver != null) {
				var regions = evidenceAllowsRegions && evidenceRegionsEligible;
				capabilityObserver.textureCapacityReachedWithCapabilities(evidenceTextures,evidenceCapacity,evidenceBreaks,
					new TextureBatchCapabilities(evidenceTextureSlots,evidenceArraySlots,regions && !evidenceRegions.contains(false),evidenceContextKey,evidenceStandardBatchShaders,
						evidenceSamplings.copy(),regions ? evidenceRegions.copy() : null));
			}
			// Who can't be told that they are sampled in different ways would take them for alike
			else if (evidenceIsSampledAlike()) pressureObserver.textureCapacityReached(evidenceTextures,evidenceCapacity,evidenceBreaks);
		}
		evidenceTextures.resize(0); evidenceSamplings.resize(0); evidenceRegions.resize(0); evidenceBreaks = 0; evidenceCapacity = 0;
		evidenceTruncated = false; preserveEvidence = false;
		resetEvidenceCapabilities();
	}
	private function noteTexturePressure(incoming:Texture, context:RenderContext):Void {
		if (pressureObserver != null && currentMaterial != null && (currentMaterial.hasExactMaterialClass(Material) || currentMaterial.hasExactMaterialClass(SDFMaterial))) {
			var capacity = currentMaterial.hasExactMaterialClass(SDFMaterial) && currentBatchMode == TextureBatchMode.TEXTURE_ARRAY
				? 1 : getAvailableTextureSlots(currentMaterial,currentMaterial,context);
			noteCapacityBreak(currentMaterial, capacity, context);
		}
	}
	private function noteCapacityBreak(material:Material, capacity:Int, context:RenderContext):Void {
		if (pressureObserver != null) {
			// Shadow pressure can justify regions only when the backend carries source
			// sampling bounds and logical texel metrics. Identity aliases alone cannot.
			if (capabilityObserver == null && material.hasExactMaterialClass(SDFMaterial) && (cast material:SDFMaterial).mode == SDFMaterial.MODE_SHADOW
				&& !supportsSourceSampling(material, context)) {
				evidenceTruncated = true;
				return;
			}
			if (capabilityObserver != null) {
				var slots = getAvailableTextureSlots(material,material,context);
				var arrays = context.supportsTextureArrays();
				var arraySlots = arrays ? (material.hasExactMaterialClass(SDFMaterial) ? 1 : slots) : 0;
				var sampling = Std.isOfType(context,ITextureSamplingContext) && (cast context:ITextureSamplingContext).supportsTextureSamplingData();
				var key = context.getMaxBatchTextureSlots() + ":" + arrays + ":" + sampling;
				// Whether one repeats is its own matter: a background that does is drawn along with what is on it
				var regions = !material.hasExactMaterialClass(SDFMaterial) || (cast material:SDFMaterial).mode != SDFMaterial.MODE_SHADOW || sampling;
				var standard=material.hasExactMaterialClass(Material);
				if (evidenceTextureSlots != 0 && (evidenceTextureSlots != slots || evidenceArraySlots != arraySlots
					|| evidenceContextKey != key || evidenceAllowsRegions != regions || evidenceStandardBatchShaders!=standard)) evidenceTruncated = true;
				evidenceTextureSlots = slots; evidenceArraySlots = arraySlots;
				evidenceContextKey = key; evidenceAllowsRegions = regions;evidenceStandardBatchShaders=standard;
			}
			if (evidenceCapacity != 0 && evidenceCapacity != capacity) evidenceTruncated = true;
			evidenceCapacity = capacity; evidenceBreaks++; preserveEvidence = true;
		}
	}
	private inline function noteSdfFamilyPressure(first:Texture, incoming:Texture, material:Material, context:RenderContext):Void {
		// Called only after material/sampler/scale/priority compatibility checks. SDF's
		// non-hybrid array path has exactly one family slot, even when the first quad
		// hasn't yet materialized a buffered TEXTURE_ARRAY submission.
		if (pressureObserver != null && material.hasExactMaterialClass(SDFMaterial) && context.supportsTextureArrays()
			&& resolveTextureArrayFamily(first) != null && resolveTextureArrayFamily(incoming) != null
			&& resolveTextureArrayFamily(first) != resolveTextureArrayFamily(incoming)) noteCapacityBreak(material, 1, context);
	}
	private inline function resetEvidenceCapabilities():Void {
		evidenceTextureSlots = 0; evidenceArraySlots = 0; evidenceContextKey = null;
		evidenceAllowsRegions = true; evidenceRegionsEligible = true;
		evidenceStandardBatchShaders = false;
	}
	private inline function observeTexture(texture:Texture):Void {
		if (textureUsageObserver != null) textureUsageObserver.observeTexture(texture);
	}
	private static inline var DEFAULT_MAX_INDICES:Int = 24576;
	private static inline var DEFAULT_MAX_VERTICES:Int = 16384;
	private static inline var INDICES_PER_CANONICAL_QUAD:Int = 6;
	private static inline var VERTICES_PER_CANONICAL_QUAD:Int = 4;

	private var batchIndexCount:Int = 0;
	private var batchIndices:UInt16Array;
	private var batchQuadCount:Int = 0;
	private var batchSelectorData:Float32Array;
	private var batchSecondarySelectorData:Float32Array;
	private var batchSamplingData:Float32Array;
	private var batchUsesSamplingData:Bool = false;
	/** Whether anything in the batch has a picture: how pictures are sampled is nothing to one that's all plain colors. */
	private var batchIsTextured:Bool = false;
	private var batchUsesCanonicalQuadIndices:Bool = true;
	private var batchVertexCount:Int = 0;
	private var batchVertices:Float32Array;
	// Reused only for explicitly source-local retained packets. Unmanaged ordinary GX
	// submissions don't allocate these scratch buffers or scan selector contracts.
	private var rawSourceVertices:Float32Array;
	private var rawSourceIndices:UInt16Array;
	private var rawSourceMap:Array<Int> = [];
	private var rawSourceGeneration:Array<Int> = [];
	private var rawSourceSerial:Int = 0;
	private var currentArrayFamily:TextureArrayFamily;
	private var currentArrayFamilies:Array<TextureArrayFamily> = [];
	private var currentBatchMode:TextureBatchMode = TextureBatchMode.SINGLE;
	private var currentBlendMode:Null<BlendMode>;
	private var currentParticleArrayFamily:TextureArrayFamily;
	private var currentParticleBatchMode:TextureBatchMode = TextureBatchMode.SINGLE;
	private var currentParticleBlendMode:Null<BlendMode>;
	private var currentParticleMaterial:Material;
	private var currentParticleTexture:Texture;
	private var currentParticleTextures:Array<Texture> = [];
	private var currentMaterialScale:Float = 1.0;
	private var currentMaterial:Material;
	private var currentTexture:Texture;
	private var currentTextures:Array<Texture> = [];
	/** How each of `currentTextures`, or of `currentArrayFamilies`, is sampled. */
	private var currentSamplers:Array<SamplerState> = [];
	/** How what is joining the batch is sampled. */
	private var joiningSampler:SamplerState;
	private var currentVertexFormat:VertexDataFormat = VertexDataFormat.STANDARD;
	private var lastTextureCompatibilityReason:BatchEndReason = null;
	/** How many batches were sent, and why each was, since {@link beginFrameMetrics}. */
	public final ends = new BatchEnds();
	/** Why the next batch to be sent is. */
	private var endReason:BatchEndReason = BatchEndReason.FRAME_END;
	private var multiBatchPrioritySplitCount:Int = 0;
	private var particleInstanceCount:Int = 0;
	private var particleInstances:Float32Array;
	/** What each flush tells the render context about its textures: one object, set again per draw call and released after it. */
	private final flushTextureInfo = new BatchTextureInfo(TextureBatchMode.SINGLE);
	private var pendingSingleAlpha:Float = 1.0;
	private var pendingSingleMesh:Mesh;
	private var pendingSingleScale:Float = 1.0;
	private var pendingSingleTransform:Matrix;
	#if telemetry
	private var telemetryHooks:BatchProcessorTelemetryHooks;
	#end

	public function new(maxVertices:Int = DEFAULT_MAX_VERTICES, maxIndices:Int = DEFAULT_MAX_INDICES)
	{
		batchVertices = new Float32Array(maxVertices * VertexDataFormat.STANDARD.stride);
		batchIndices = new UInt16Array(maxIndices);
		batchSelectorData = new Float32Array(maxVertices);
		batchSecondarySelectorData = new Float32Array(maxVertices);
		particleInstances = new Float32Array(ParticleBatch.INSTANCE_FLOATS * 256);
		pendingSingleTransform = new Matrix();
		#if telemetry
		telemetryHooks = new BatchProcessorTelemetryHooks();
		#end
	}

	public inline function beginFrameMetrics():Void
	{
		ends.reset();
		multiBatchPrioritySplitCount = 0;
	}

	public inline function getMultiBatchPrioritySplitCount():Int
	{
		return multiBatchPrioritySplitCount;
	}

	#if telemetry
	public inline function beginTelemetryCapture(capture:RenderTelemetryCapture):Void
	{
		telemetryHooks.beginCapture(capture);
	}

	public inline function endTelemetryCapture():Void
	{
		telemetryHooks.endCapture();
	}
	#end

	#if telemetry
	private inline function telemetryResetState():Void telemetryHooks.resetState();
	private inline function telemetryNoteParticleSplit(reason:String):Void telemetryHooks.noteParticleSplit(reason);
	private inline function telemetryNoteBufferedSplit(reason:String):Void telemetryHooks.noteBufferedSplit(reason);
	private inline function telemetryNoteBatchContribution(quads:Int, vertices:Int, indices:Int):Void
		telemetryHooks.noteBatchContribution(quads, vertices, indices);
	private inline function telemetrySetBufferedBatchProjected(value:Bool):Void telemetryHooks.setBufferedBatchProjected(value);
	private inline function telemetryBeginBufferedBatch(kind:String, projected:Bool):Void telemetryHooks.beginBufferedBatch(kind, projected);
	private inline function telemetryCommitBufferedBatch(currentBatchMode:TextureBatchMode, currentBlendMode:BlendMode, batchQuadCount:Int, batchVertexCount:Int,
			batchIndexCount:Int, currentMaterial:Material, currentArrayFamily:TextureArrayFamily, currentTexture:Texture, currentTextures:Array<Texture>,
			textureSlotCapacity:Int):Void
	{
		telemetryHooks.commitBufferedBatch(currentBatchMode, currentBlendMode, batchQuadCount, batchVertexCount, batchIndexCount, currentMaterial,
			currentArrayFamily, currentTexture, currentTextures, textureSlotCapacity);
	}
	private inline function telemetryBeginParticleBatch():Void telemetryHooks.beginParticleBatch();
	private inline function telemetryNoteParticleContribution(count:Int):Void telemetryHooks.noteParticleContribution(count);
	private inline function telemetryCommitParticleBatch(currentParticleBatchMode:TextureBatchMode, currentParticleBlendMode:BlendMode,
			particleInstanceCount:Int, currentParticleMaterial:Material, currentParticleArrayFamily:TextureArrayFamily, currentParticleTexture:Texture,
			currentParticleTextures:Array<Texture>, textureSlotCapacity:Int):Void
	{
		telemetryHooks.commitParticleBatch(currentParticleBatchMode, currentParticleBlendMode, particleInstanceCount, currentParticleMaterial,
			currentParticleArrayFamily, currentParticleTexture, currentParticleTextures, textureSlotCapacity);
	}
	private inline function telemetryRecordPendingSingleFastDraw(pendingSingleMesh:Mesh, reason:String):Void
		telemetryHooks.recordPendingSingleFastDraw(pendingSingleMesh, reason);
	private inline function telemetryClearPendingSingleSource():Void telemetryHooks.clearPendingSingleSource();
	private inline function telemetryCapturePendingSingleSource():Void telemetryHooks.capturePendingSingleSource();
	private inline function telemetryNotePendingSingleContribution(mesh:Mesh):Void telemetryHooks.notePendingSingleContribution(mesh);
	#else
	private static inline function telemetryResetState():Void {}
	private static inline function telemetryNoteParticleSplit(reason:String):Void {}
	private static inline function telemetryNoteBufferedSplit(reason:String):Void {}
	private static inline function telemetryNoteBatchContribution(quads:Int, vertices:Int, indices:Int):Void {}
	private static inline function telemetrySetBufferedBatchProjected(value:Bool):Void {}
	private static inline function telemetryBeginBufferedBatch(kind:String, projected:Bool):Void {}
	private static inline function telemetryCommitBufferedBatch(currentBatchMode:TextureBatchMode, currentBlendMode:BlendMode, batchQuadCount:Int,
			batchVertexCount:Int, batchIndexCount:Int, currentMaterial:Material, currentArrayFamily:TextureArrayFamily, currentTexture:Texture,
			currentTextures:Array<Texture>, textureSlotCapacity:Int):Void {}
	private static inline function telemetryBeginParticleBatch():Void {}
	private static inline function telemetryNoteParticleContribution(count:Int):Void {}
	private static inline function telemetryCommitParticleBatch(currentParticleBatchMode:TextureBatchMode, currentParticleBlendMode:BlendMode,
			particleInstanceCount:Int, currentParticleMaterial:Material, currentParticleArrayFamily:TextureArrayFamily, currentParticleTexture:Texture,
			currentParticleTextures:Array<Texture>, textureSlotCapacity:Int):Void {}
	private static inline function telemetryRecordPendingSingleFastDraw(pendingSingleMesh:Mesh, reason:String):Void {}
	private static inline function telemetryClearPendingSingleSource():Void {}
	private static inline function telemetryCapturePendingSingleSource():Void {}
	private static inline function telemetryNotePendingSingleContribution(mesh:Mesh):Void {}
	#end

	public function addMesh(mesh:Mesh, transform:Matrix, alpha:Float, context:RenderContext):Void
	{
		if (mesh == null) return;
		mesh.__syncTexturePlacement();
		observeTexture(mesh.material != null ? mesh.material.texture : null);
		if (!hasRenderableTexture(mesh.material != null ? mesh.material.texture : null)) return;

		joiningSampler = mesh.material != null ? mesh.material.samplerState : null;
		var particleBatch:ParticleBatch = Std.downcast(mesh, ParticleBatch);
		if (particleBatch != null)
		{
			if (particleBatch.__usesInstancedDrawPath(context))
			{
				if (pendingSingleMesh != null)
				{
					endFor(BatchEndReason.PARTICLE_BATCH);
					flushPendingSingle(context);
				}

				if (tryAddParticles(particleBatch, transform, alpha, context))
				{
					return;
				}
			}

			particleBatch.__ensureCpuGeometry();
		}

		if (mesh.numVertices == 0 || mesh.numIndices == 0) return;

		if (exceedsIndexableVertexRange(mesh.numVertices))
		{
			rejectOversizedContribution(mesh.numVertices, "addMesh");
		}

		if (particleInstanceCount > 0)
		{
			endFor(BatchEndReason.DRAW_TYPE_CHANGE);
			flushParticleBatch(context);
		}

		if (pendingSingleMesh != null)
		{
			if (pendingHasRoomFor(mesh.numVertices) && canBatchPending(mesh, transform, null, context))
			{
				realizePendingSingleToBatch(context);
			}
			else
			{
				flushPendingSingle(context);
			}
		}

		if (batchVertexCount == 0 && canUseSingleFastPath(mesh, context))
		{
			storePendingSingle(mesh, transform, alpha, resolveMaterialScale(mesh, transform, null));
			return;
		}

		var meshUsesCanonicalQuadIndices = mesh.usesCanonicalQuadIndices();
		if (batchVertexCount > 0)
		{
			var flushReason:BatchEndReason = null;
			if (currentBlendMode != resolveBatchBlendMode(mesh.__getRenderBlendMode(), mesh.material, context)) flushReason = BatchEndReason.BLEND_MODE;
			else if (!canShareMaterial(currentMaterial, mesh.material)) flushReason = BatchEndReason.MATERIAL;
			else if (batchUsesSamplingData != supportsSourceSampling(mesh.material, context)) flushReason = BatchEndReason.SAMPLING_CONTRACT;
			else if (!hasCompatibleMaterialScale(mesh, transform, null)) flushReason = BatchEndReason.MATERIAL_SCALE;
			else if (wouldOverflowVertexRange(mesh.numVertices)) flushReason = BatchEndReason.VERTEX_CAPACITY;
			else if (!prepareTextureModeFor(mesh, context)) flushReason = lastTextureCompatibilityReason != null ? lastTextureCompatibilityReason : BatchEndReason.TEXTURE_COMPATIBILITY;

			if (flushReason != null)
			{
				endFor(flushReason);
				flush(context);
			}
			else joinBatch(mesh.material, mesh.material.texture != null);
		}

		ensureCapacity(batchVertexCount + mesh.numVertices, batchIndexCount + mesh.numIndices, mesh.vertexData.format);

		if (batchVertexCount == 0)
		{
			beginBatch(mesh, meshUsesCanonicalQuadIndices, resolveMaterialScale(mesh, transform, null), context);
		}
		else if (batchUsesCanonicalQuadIndices && !meshUsesCanonicalQuadIndices)
		{
			backfillCanonicalQuadIndices(batchQuadCount);
			batchUsesCanonicalQuadIndices = false;
		}

		if (meshUsesCanonicalQuadIndices && mesh.numVertices == VERTICES_PER_CANONICAL_QUAD)
		{
			mesh.material.copyQuadVertexDataToRaw(mesh.vertexData, batchVertices, batchVertexCount, transform, alpha);
		}
		else
		{
			mesh.material.copyVertexDataToRaw(mesh.vertexData, batchVertices, batchVertexCount, transform, alpha);
		}
		if (shouldEncodeAdditiveAsNormal(mesh.__getRenderBlendMode(), mesh.material, context))
		{
			clearBatchVertexAlpha(batchVertexCount, mesh.numVertices, mesh.vertexData.format);
		}
		applyPlacementUVs(mesh.material.texture, resolveMeshTexture(mesh, context), batchVertexCount, mesh.numVertices, mesh.vertexData.format);

		if (!batchUsesCanonicalQuadIndices)
		{
			mesh.material.copyIndexDataToRaw(mesh.indexData, batchIndices, batchIndexCount, batchVertexCount);
		}

		writeTextureSelectors(mesh, batchVertexCount, context);
		noteEvidenceTexture(evidenceTexture(mesh.material.texture, mesh.material), capabilityObserver == null || uvsInSourceBounds(mesh.vertexData.rawData,mesh.numVertices,mesh.vertexData.format));
		batchVertexCount += mesh.numVertices;
		batchIndexCount += mesh.numIndices;
		batchQuadCount += mesh.getQuadCountEstimate();
		telemetryNoteBatchContribution(mesh.getQuadCountEstimate(), mesh.numVertices, mesh.numIndices);
	}

	public function addTexturedQuad(texture:Texture, transform:Matrix, width:Float, height:Float, alpha:Float, blendMode:BlendMode, context:RenderContext,
			?samplerState:SamplerState):Void
	{
		observeTexture(texture);
		if (width <= 0.0 || height <= 0.0) return;
		if (!hasRenderableTexture(texture)) return;

		if (particleInstanceCount > 0)
		{
			endFor(BatchEndReason.DRAW_TYPE_CHANGE);
			flushParticleBatch(context);
		}

		var quadMaterial = createTexturedQuadMaterial(texture, samplerState);
		joiningSampler = quadMaterial.samplerState;
		var sourceTexture = texture;
		texture = resolveDrawnTexture(texture, quadMaterial, context);
		var batchBlendMode = resolveBatchBlendMode(blendMode, quadMaterial, context);
		var encodeAdditiveAsNormal = batchBlendMode == BlendMode.NORMAL && blendMode == BlendMode.ADD;

		if (pendingSingleMesh != null)
		{
			if (pendingHasRoomFor(4) && canBatchPendingTexture(texture, quadMaterial, batchBlendMode, context))
			{
				realizePendingSingleToBatch(context);
			}
			else
			{
				flushPendingSingle(context);
			}
		}

		if (batchVertexCount > 0)
		{
			var flushReason:BatchEndReason = null;
			if (currentBlendMode != batchBlendMode) flushReason = BatchEndReason.BLEND_MODE;
			else if (!canShareMaterial(currentMaterial, quadMaterial)) flushReason = BatchEndReason.MATERIAL;
			else if (wouldOverflowVertexRange(4)) flushReason = BatchEndReason.VERTEX_CAPACITY;
			else if (!prepareTextureModeForTexture(texture, quadMaterial, context)) flushReason = lastTextureCompatibilityReason != null ? lastTextureCompatibilityReason : BatchEndReason.TEXTURE_COMPATIBILITY;

			if (flushReason != null)
			{
				endFor(flushReason);
				flush(context);
			}
			else joinBatch(quadMaterial, quadMaterial.texture != null);
		}

		ensureCapacity(batchVertexCount + 4, batchIndexCount + 6, VertexDataFormat.STANDARD);

		if (batchVertexCount == 0)
		{
			beginTexturedQuadBatch(texture, batchBlendMode, quadMaterial);
		}

		writeTexturedQuadVertices(batchVertexCount, sourceTexture, transform, width, height, alpha, encodeAdditiveAsNormal);
		applyPlacementUVs(sourceTexture, texture, batchVertexCount, 4, VertexDataFormat.STANDARD);
		if (!batchUsesCanonicalQuadIndices)
		{
			writeCanonicalQuadIndices(batchIndexCount, batchVertexCount);
		}
		writeTextureSelectorsForTexture(texture, batchVertexCount);
		noteEvidenceTexture(evidenceTexture(sourceTexture, quadMaterial));
		batchVertexCount += 4;
		batchIndexCount += 6;
		batchQuadCount++;
		telemetryNoteBatchContribution(1, 4, 6);
	}

	public function addTexturedQuadProjected(texture:Texture, transform:Matrix, projection:Projection3D, width:Float, height:Float, alpha:Float, blendMode:BlendMode,
			context:RenderContext, ?samplerState:SamplerState):Void
	{
		observeTexture(texture);
		if (projection == null)
		{
			addTexturedQuad(texture, transform, width, height, alpha, blendMode, context, samplerState);
			return;
		}
		if (width <= 0.0 || height <= 0.0) return;
		if (!hasRenderableTexture(texture)) return;

		if (particleInstanceCount > 0)
		{
			endFor(BatchEndReason.DRAW_TYPE_CHANGE);
			flushParticleBatch(context);
		}

		var quadMaterial = createTexturedQuadMaterial(texture, samplerState);
		joiningSampler = quadMaterial.samplerState;
		var sourceTexture = texture;
		texture = resolveDrawnTexture(texture, quadMaterial, context);
		var batchBlendMode = resolveBatchBlendMode(blendMode, quadMaterial, context);
		var encodeAdditiveAsNormal = batchBlendMode == BlendMode.NORMAL && blendMode == BlendMode.ADD;

		if (pendingSingleMesh != null)
		{
			endFor(BatchEndReason.PROJECTION);
			flushPendingSingle(context);
		}

		if (batchVertexCount > 0)
		{
			var flushReason:BatchEndReason = null;
			if (currentBlendMode != batchBlendMode) flushReason = BatchEndReason.BLEND_MODE;
			else if (!canShareMaterial(currentMaterial, quadMaterial)) flushReason = BatchEndReason.MATERIAL;
			else if (wouldOverflowVertexRange(4)) flushReason = BatchEndReason.VERTEX_CAPACITY;
			else if (!prepareTextureModeForTexture(texture, quadMaterial, context)) flushReason = lastTextureCompatibilityReason != null ? lastTextureCompatibilityReason : BatchEndReason.TEXTURE_COMPATIBILITY;

			if (flushReason != null)
			{
				endFor(flushReason);
				flush(context);
			}
			else joinBatch(quadMaterial, quadMaterial.texture != null);
		}

		ensureCapacity(batchVertexCount + 4, batchIndexCount + 6, VertexDataFormat.STANDARD);

		if (batchVertexCount == 0)
		{
			beginTexturedQuadBatch(texture, batchBlendMode, quadMaterial);
		}

		writeProjectedTexturedQuadVertices(batchVertexCount, sourceTexture, transform, projection, width, height, alpha, encodeAdditiveAsNormal);
		applyPlacementUVs(sourceTexture, texture, batchVertexCount, 4, VertexDataFormat.STANDARD);
		if (!batchUsesCanonicalQuadIndices)
		{
			writeCanonicalQuadIndices(batchIndexCount, batchVertexCount);
		}
		writeTextureSelectorsForTexture(texture, batchVertexCount);
		noteEvidenceTexture(evidenceTexture(sourceTexture, quadMaterial));
		batchVertexCount += 4;
		batchIndexCount += 6;
		batchQuadCount++;
		telemetrySetBufferedBatchProjected(true);
		telemetryNoteBatchContribution(1, 4, 6);
	}

	public function addRawBatch(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int, blendMode:BlendMode, textureInfo:BatchTextureInfo,
			quadCount:Int, useCanonicalQuadIndices:Bool, context:RenderContext, ?samplerState:SamplerState, ?material:Material, materialScale:Float = 1.0):Void
	{
		if (vertices == null || indices == null || vertexCount <= 0 || indexCount <= 0) return;
		if (!hasRenderableTextureInfo(textureInfo)) return;
		if (textureInfo.sourceLocalSelectors && textureInfo.mode == TextureBatchMode.MULTI_SAMPLER
			&& (material == null || material.hasExactMaterialClass(Material) || material.hasExactMaterialClass(SDFMaterial))) {
			addSourceLocalRawBatch(vertices, vertexCount, indices, indexCount, blendMode, textureInfo,
				quadCount, useCanonicalQuadIndices, context, samplerState, material, materialScale);
			return;
		}
		if(bindingObserver!=null && textureInfo.mode!=TextureBatchMode.SINGLE)bindingObserver.observeRawTextureBindings(textureInfo);
		if (textureUsageObserver != null && textureInfo != null) {
			observeTexture(textureInfo.texture);
			if (textureInfo.textures != null) for (texture in textureInfo.textures) observeTexture(texture);
		}

		if (exceedsIndexableVertexRange(vertexCount))
		{
			rejectOversizedContribution(vertexCount, "addRawBatch");
		}

		if (particleInstanceCount > 0)
		{
			endFor(BatchEndReason.DRAW_TYPE_CHANGE);
			flushParticleBatch(context);
		}

		var batchMaterial = material != null ? sampledBy(material, samplerState) : createBatchMaterialForTextureInfo(textureInfo, samplerState);
		if (batchMaterial == null)
		{
			endFor(BatchEndReason.MATERIAL);
			flushPendingSingle(context);
			return;
		}
		joiningSampler = batchMaterial.samplerState;
		// Raw multi-source selectors remain caller-authored. Only source-local SINGLE UVs
		// can be remapped here without changing that packet's selector contract.
		var sourceTexture = textureInfo.mode == TextureBatchMode.SINGLE ? textureInfo.texture : null;
		var placedTexture = resolvePlacedTexture(sourceTexture, batchMaterial, context);
		if (placedTexture != sourceTexture && !uvsInSourceBounds(vertices, vertexCount, batchMaterial.getVertexFormat())) placedTexture=sourceTexture;
		if (placedTexture != sourceTexture) textureInfo=BatchTextureInfo.single(placedTexture);

		if (pendingSingleMesh != null)
		{
			if ((textureInfo.mode == TextureBatchMode.SINGLE || endsFor(BatchEndReason.BATCH_MODE)) && pendingHasRoomFor(vertexCount)
				&& canBatchPendingTexture(placedTexture, batchMaterial, blendMode, context))
			{
				realizePendingSingleToBatch(context);
			}
			else
			{
				flushPendingSingle(context);
			}
		}

		if (batchVertexCount > 0)
		{
			var flushReason:BatchEndReason = null;
			if (currentBlendMode != blendMode) flushReason = BatchEndReason.BLEND_MODE;
			else if (!canShareMaterial(currentMaterial, batchMaterial)) flushReason = BatchEndReason.MATERIAL;
			else if (batchUsesSamplingData != (textureInfo.mode == TextureBatchMode.SINGLE && supportsSourceSampling(batchMaterial, context))) flushReason = BatchEndReason.SAMPLING_CONTRACT;
			else if (!hasCompatibleMaterialScaleValue(batchMaterial, materialScale)) flushReason = BatchEndReason.MATERIAL_SCALE;
			else if (wouldOverflowVertexRange(vertexCount)) flushReason = BatchEndReason.VERTEX_CAPACITY;
			else if (!prepareTextureModeForTextureInfo(textureInfo, batchMaterial, context)) flushReason = lastTextureCompatibilityReason != null ? lastTextureCompatibilityReason : BatchEndReason.TEXTURE_COMPATIBILITY;

			if (flushReason != null)
			{
				endFor(flushReason);
				flush(context);
			}
			else joinBatch(batchMaterial, true);
		}

		ensureCapacity(batchVertexCount + vertexCount, batchIndexCount + indexCount, batchMaterial.getVertexFormat());

		if (batchVertexCount == 0)
		{
			beginRawBatch(textureInfo, blendMode, batchMaterial, materialScale, useCanonicalQuadIndices, context);
		}
		else if (batchUsesCanonicalQuadIndices && !useCanonicalQuadIndices)
		{
			backfillCanonicalQuadIndices(batchQuadCount);
			batchUsesCanonicalQuadIndices = false;
		}

		copyRawVertexData(vertices, vertexCount, batchVertexCount, batchMaterial.getVertexFormat().stride);
		applyPlacementUVs(sourceTexture, placedTexture, batchVertexCount, vertexCount, batchMaterial.getVertexFormat());
		if (!batchUsesCanonicalQuadIndices)
		{
			copyRawIndexData(indices, indexCount, batchIndexCount, batchVertexCount);
		}

		writeTextureSelectorsFromInfo(textureInfo, batchVertexCount, vertexCount);
		if (sourceTexture != null) noteEvidenceTexture(sourceTexture, capabilityObserver == null || uvsInSourceBounds(vertices,vertexCount,batchMaterial.getVertexFormat()));
		else if (pressureObserver != null) evidenceTruncated = true; // Raw selectors are caller-authored.
		batchVertexCount += vertexCount;
		batchIndexCount += indexCount;
		batchQuadCount += quadCount;
		telemetryNoteBatchContribution(quadCount, vertexCount, indexCount);
	}

	private function addSourceLocalRawBatch(vertices:Float32Array, vertexCount:Int, indices:UInt16Array, indexCount:Int,
		blendMode:BlendMode, info:BatchTextureInfo, quadCount:Int, canonical:Bool, context:RenderContext,
		sampler:SamplerState, material:Material, scale:Float):Void {
		if (exceedsIndexableVertexRange(vertexCount)) rejectOversizedContribution(vertexCount, "source-local raw packet");
		var resolvedMaterial = material != null ? material : createBatchMaterialForTextureInfo(info, sampler);
		var format = resolvedMaterial.getVertexFormat(), stride = format.stride;
		if (vertices.length < vertexCount * stride || indices.length < indexCount || indexCount % 3 != 0
			|| info.selectorData == null || info.selectorCount < vertexCount || info.selectorData.length < vertexCount)
			throw new RenderError("Incomplete source-local raw packet.");
		// Validate the complete packet before appending anything, including degenerate
		// triangles. Interpolating a sampler identity is not a defined source contract.
		for (vertex in 0...vertexCount) {
			var selector = info.selectorData[vertex];
			if (!(selector >= 0 && selector < info.textures.length) || selector != Std.int(selector)
				|| !hasRenderableTexture(info.textures[Std.int(selector)]) || info.textures[Std.int(selector)] == null)
				throw new RenderError("Invalid source selector in source-local raw packet.");
		}
		var position = 0;
		while (position < indexCount) {
			var first = indices[position], second = indices[position + 1], third = indices[position + 2];
			if (first >= vertexCount || second >= vertexCount || third >= vertexCount
				|| info.selectorData[first] != info.selectorData[second] || info.selectorData[first] != info.selectorData[third])
				throw new RenderError("Each source-local triangle must reference one valid source.");
			position += 3;
		}
		canonical = canonical && quadCount * 4 == vertexCount && quadCount * 6 == indexCount;
		if (canonical) for (quad in 0...quadCount) {
			var v = quad * 4, i = quad * 6;
			if (indices[i] != v || indices[i + 1] != v + 1 || indices[i + 2] != v + 2
				|| indices[i + 3] != v || indices[i + 4] != v + 2 || indices[i + 5] != v + 3) {
				canonical = false; break;
			}
		}
		if (rawSourceVertices == null || rawSourceVertices.length < vertexCount * stride)
			rawSourceVertices = new Float32Array(vertexCount * stride);
		if (rawSourceIndices == null || rawSourceIndices.length < indexCount) rawSourceIndices = new UInt16Array(indexCount);
		while (rawSourceMap.length < vertexCount) { rawSourceMap.push(0); rawSourceGeneration.push(0); }
		var source = -1, count = 0, indexTotal = 0;
		function submit():Void {
			if (count == 0) return;
			addRawBatch(rawSourceVertices, count, rawSourceIndices, indexTotal, blendMode, BatchTextureInfo.single(info.textures[source]),
				canonical ? Std.int(indexTotal / 6) : 0, canonical, context, sampler, resolvedMaterial, scale);
		}
		position = 0;
		while (position < indexCount) {
			var incoming = Std.int(info.selectorData[indices[position]]);
			if (incoming != source) {
				submit(); source = incoming; count = indexTotal = 0;
				if (++rawSourceSerial == 0x7fffffff) {
					for (i in 0...rawSourceGeneration.length) rawSourceGeneration[i] = 0;
					rawSourceSerial = 1;
				}
			}
			// Canonical quads retain the implicit-index fast path. Arbitrary triangles
			// compact shared vertices per consecutive source run, preserving draw order.
			if (canonical) {
				var first = indices[position];
				var base = count;
				for (vertex in first...first + 4) {
					for (attribute in 0...stride) rawSourceVertices[count * stride + attribute] = vertices[vertex * stride + attribute];
					count++;
				}
				rawSourceIndices[indexTotal] = base;
				rawSourceIndices[indexTotal + 1] = base + 1;
				rawSourceIndices[indexTotal + 2] = base + 2;
				rawSourceIndices[indexTotal + 3] = base;
				rawSourceIndices[indexTotal + 4] = base + 2;
				rawSourceIndices[indexTotal + 5] = base + 3;
				indexTotal += 6; position += 6;
			} else {
				for (i in position...position + 3) {
					var vertex = indices[i];
					if (rawSourceGeneration[vertex] != rawSourceSerial) {
						rawSourceGeneration[vertex] = rawSourceSerial; rawSourceMap[vertex] = count;
						for (attribute in 0...stride) rawSourceVertices[count * stride + attribute] = vertices[vertex * stride + attribute];
						count++;
					}
					rawSourceIndices[indexTotal++] = rawSourceMap[vertex];
				}
				position += 3;
			}
		}
		submit();
	}

	public function addMeshProjected(mesh:Mesh, transform:Matrix, alpha:Float, projection:Projection3D, context:RenderContext):Void
	{
		if (mesh != null) mesh.__syncTexturePlacement();
		if (mesh == null) return;
		observeTexture(mesh.material != null ? mesh.material.texture : null);
		if (!hasRenderableTexture(mesh.material != null ? mesh.material.texture : null)) return;
		joiningSampler = mesh.material != null ? mesh.material.samplerState : null;
		if (particleInstanceCount > 0)
		{
			endFor(BatchEndReason.DRAW_TYPE_CHANGE);
			flushParticleBatch(context);
		}

		if (mesh.numVertices == 0 || mesh.numIndices == 0) return;

		if (exceedsIndexableVertexRange(mesh.numVertices))
		{
			rejectOversizedContribution(mesh.numVertices, "addMeshProjected");
		}

		if (pendingSingleMesh != null)
		{
			endFor(BatchEndReason.PROJECTION);
			flushPendingSingle(context);
		}

		if (batchVertexCount > 0)
		{
			var flushReason:BatchEndReason = null;
			if (currentBlendMode != resolveBatchBlendMode(mesh.__getRenderBlendMode(), mesh.material, context)) flushReason = BatchEndReason.BLEND_MODE;
			else if (!canShareMaterial(currentMaterial, mesh.material)) flushReason = BatchEndReason.MATERIAL;
			else if (batchUsesSamplingData != supportsSourceSampling(mesh.material, context)) flushReason = BatchEndReason.SAMPLING_CONTRACT;
			else if (!hasCompatibleMaterialScale(mesh, transform, projection)) flushReason = BatchEndReason.MATERIAL_SCALE;
			else if (wouldOverflowVertexRange(mesh.numVertices)) flushReason = BatchEndReason.VERTEX_CAPACITY;
			else if (!prepareTextureModeFor(mesh, context)) flushReason = lastTextureCompatibilityReason != null ? lastTextureCompatibilityReason : BatchEndReason.TEXTURE_COMPATIBILITY;

			if (flushReason != null)
			{
				endFor(flushReason);
				flush(context);
			}
			else joinBatch(mesh.material, mesh.material.texture != null);
		}

		ensureCapacity(batchVertexCount + mesh.numVertices, batchIndexCount + mesh.numIndices, mesh.vertexData.format);

		if (batchVertexCount == 0)
		{
			beginBatch(mesh, mesh.usesCanonicalQuadIndices(), resolveMaterialScale(mesh, transform, projection), context);
		}
		else if (batchUsesCanonicalQuadIndices && !mesh.usesCanonicalQuadIndices())
		{
			backfillCanonicalQuadIndices(batchQuadCount);
			batchUsesCanonicalQuadIndices = false;
		}

		mesh.material.copyProjectedVertexDataToRaw(mesh.vertexData, batchVertices, batchVertexCount, transform, alpha, projection);
		applyPlacementUVs(mesh.material.texture, resolveMeshTexture(mesh, context), batchVertexCount, mesh.numVertices, mesh.vertexData.format);
		if (shouldEncodeAdditiveAsNormal(mesh.__getRenderBlendMode(), mesh.material, context))
		{
			clearBatchVertexAlpha(batchVertexCount, mesh.numVertices, mesh.vertexData.format);
		}
		if (!batchUsesCanonicalQuadIndices)
		{
			mesh.material.copyIndexDataToRaw(mesh.indexData, batchIndices, batchIndexCount, batchVertexCount);
		}
		writeTextureSelectors(mesh, batchVertexCount, context);
		noteEvidenceTexture(evidenceTexture(mesh.material.texture, mesh.material), capabilityObserver == null || uvsInSourceBounds(mesh.vertexData.rawData,mesh.numVertices,mesh.vertexData.format));

		batchVertexCount += mesh.numVertices;
		batchIndexCount += mesh.numIndices;
		batchQuadCount += mesh.getQuadCountEstimate();
		telemetrySetBufferedBatchProjected(true);
		telemetryNoteBatchContribution(mesh.getQuadCountEstimate(), mesh.numVertices, mesh.numIndices);
	}

	/** Sends what has been gathered, which ends for `reason`. */
	public function finish(context:RenderContext, reason:BatchEndReason = BatchEndReason.FRAME_END):Void
	{
		endFor(reason);
		flushPendingSingle(context);
		flush(context);
		flushParticleBatch(context);
		finishEvidence();
	}

	/** Counts a draw that something made by itself, past the batches, so that it isn't missing from what is told of the frame. */
	public inline function noteDirectDraw(reason:BatchEndReason, blendMode:BlendMode, quads:Int, vertices:Int, indices:Int, textureInfo:BatchTextureInfo):Void
	{
		ends.add(reason);
		#if telemetry
		telemetryHooks.recordDirectDraw(reason, blendMode, quads, vertices, indices, textureInfo);
		#end
	}

	/** Notes why the next batch to be sent is. */
	private inline function endFor(reason:BatchEndReason):Void
	{
		endReason = reason;
		telemetryNoteBufferedSplit(reason);
		telemetryNoteParticleSplit(reason);
	}

	/** `false`, having noted why. */
	private inline function endsFor(reason:BatchEndReason):Bool
	{
		endFor(reason);
		return false;
	}

	private inline function pendingHasRoomFor(vertices:Int):Bool
	{
		return pendingSingleMesh.numVertices + vertices <= IndexData.MAX_VERTICES || endsFor(BatchEndReason.VERTEX_CAPACITY);
	}

	public function reset():Void
	{
		if (evidenceTextures != null) evidenceTextures.resize(0);
		evidenceSamplings.resize(0); evidenceRegions.resize(0);
		evidenceBreaks = 0; evidenceCapacity = 0; evidenceTruncated = false; preserveEvidence = false;
		resetEvidenceCapabilities();
		batchVertexCount = 0;
		batchIndexCount = 0;
		batchQuadCount = 0;
		batchUsesCanonicalQuadIndices = true;
		batchUsesSamplingData = false;
		currentMaterial = null;
		currentBlendMode = null;
		currentBatchMode = TextureBatchMode.SINGLE;
		currentMaterialScale = 1.0;
		currentTexture = null;
		currentTextures.resize(0);
		currentSamplers.resize(0);
		currentArrayFamily = null;
		currentArrayFamilies.resize(0);
		currentVertexFormat = VertexDataFormat.STANDARD;
		lastTextureCompatibilityReason = null;
		currentParticleArrayFamily = null;
		currentParticleBatchMode = TextureBatchMode.SINGLE;
		currentParticleBlendMode = null;
		currentParticleMaterial = null;
		currentParticleTexture = null;
		currentParticleTextures.resize(0);
		particleInstanceCount = 0;
		pendingSingleMesh = null;
		pendingSingleAlpha = 1.0;
		pendingSingleScale = 1.0;
		telemetryResetState();
	}

	private function beginBatch(mesh:Mesh, usesCanonicalQuadIndices:Bool, materialScale:Float, context:RenderContext):Void
	{
		currentMaterial = mesh.material;
		batchIsTextured = currentMaterial != null && currentMaterial.texture != null;
		batchUsesSamplingData = supportsSourceSampling(currentMaterial, context);
		currentBlendMode = resolveBatchBlendMode(mesh.__getRenderBlendMode(), mesh.material, context);
		currentBatchMode = TextureBatchMode.SINGLE;
		currentMaterialScale = materialScale;
		currentTexture = resolveMeshTexture(mesh, context);
		currentTextures.resize(0);
		currentSamplers.resize(0);
		currentArrayFamily = null;
		currentArrayFamilies.resize(0);
		currentVertexFormat = mesh != null && mesh.vertexData != null && mesh.vertexData.format != null ? mesh.vertexData.format : VertexDataFormat.STANDARD;
		batchUsesCanonicalQuadIndices = usesCanonicalQuadIndices;
		telemetryBeginBufferedBatch("mesh_batch", false);
	}

	/**
	 * Whether two materials can be drawn together, as far as the materials go. How pictures are sampled is each picture's
	 * own, so two that differ in that alone can be: {@link sampledAlike} is asked of one picture drawn both ways.
	 */
	private static inline function canShareMaterial(left:Material, right:Material):Bool
	{
		return left != null && right != null
			&& (left.canShareBatchMaterialWith(right) || (left.supportsSingleFastPath() && right.supportsSingleFastPath()));
	}

	/** Whether a texture can be sampled both ways in one draw: a white pixel is the same however it's sampled. */
	private static inline function sampledAlike(left:SamplerState, right:SamplerState, texture:Texture):Bool
	{
		return left == right || (left != null && left.equals(right)) || (texture != null && texture.data == Texture.sharedWhitePixel().data);
	}

	/** Notes the material of something that joins the batch: its pictures are sampled as the first of them is. */
	private inline function joinBatch(material:Material, isTextured:Bool):Void
	{
		if (isTextured && !batchIsTextured)
		{
			currentMaterial = material;
			batchIsTextured = true;
		}
	}

	private inline function canBatchPending(mesh:Mesh, transform:Matrix, projection:Projection3D, context:RenderContext):Bool
	{
		if (pendingSingleMesh == null) return false;
		if (resolveBatchBlendMode(pendingSingleMesh.__getRenderBlendMode(), pendingSingleMesh.material, context)
			!= resolveBatchBlendMode(mesh.__getRenderBlendMode(), mesh.material, context)) return endsFor(BatchEndReason.BLEND_MODE);
		if (!canShareMaterial(pendingSingleMesh.material, mesh.material)) return endsFor(BatchEndReason.MATERIAL);
		if (!hasCompatiblePendingScale(mesh, transform, projection)) return endsFor(BatchEndReason.MATERIAL_SCALE);

		var pendingTexture = resolveMeshTexture(pendingSingleMesh, context);
		var texture = resolveMeshTexture(mesh, context);
		if (haveSameTextureSource(pendingTexture, texture)) return sampledAlike(pendingSingleMesh.material.samplerState, mesh.material.samplerState, texture)
			|| endsFor(BatchEndReason.SAMPLING);
		if (!supportsAutomaticTextureBatching(pendingSingleMesh.material, mesh.material)) return endsFor(BatchEndReason.AUTOMATIC_BATCHING_UNSUPPORTED);
		if (shouldSplitForMultiBatchPriority(pendingTexture, texture))
		{
			multiBatchPrioritySplitCount++;
			return endsFor(BatchEndReason.PRIORITY_SPLIT);
		}
		var compatible = canUseTextureArray(pendingTexture, texture, pendingSingleMesh.material, mesh.material, context)
			|| canUseMultiArraySampler(pendingTexture, texture, pendingSingleMesh.material, mesh.material, context)
			|| canUseMultiSampler(pendingTexture, texture, pendingSingleMesh.material, mesh.material, context);
		if (!compatible)
		{
			endFor(BatchEndReason.TEXTURE_UPGRADE_UNAVAILABLE);
			noteSdfFamilyPressure(pendingTexture, texture, mesh.material, context);
		}
		return compatible;
	}

	private inline function resolveBatchBlendMode(blendMode:BlendMode, material:Material, context:RenderContext):BlendMode
	{
		return shouldEncodeAdditiveAsNormal(blendMode, material, context) ? BlendMode.NORMAL : blendMode;
	}

	private inline function shouldEncodeAdditiveAsNormal(blendMode:BlendMode, material:Material, context:RenderContext):Bool
	{
		return blendMode == BlendMode.ADD
			&& material != null
			&& material.supportsSingleFastPath()
			&& context != null
			&& context.supportsOpaqueNormalAdditiveBatching();
	}

	private function prepareTextureModeFor(mesh:Mesh, context:RenderContext):Bool
	{
		return prepareTextureModeForTexture(resolveMeshTexture(mesh, context), mesh.material, context);
	}

	private function prepareTextureModeForTexture(texture:Texture, material:Material, context:RenderContext):Bool
	{
		lastTextureCompatibilityReason = null;
		switch (currentBatchMode)
		{
			case TextureBatchMode.SINGLE:
				if (haveSameTextureSource(currentTexture, texture))
				{
					if (sampledAlike(currentMaterial.samplerState, material.samplerState, texture)) return true;
					lastTextureCompatibilityReason = BatchEndReason.SAMPLING;
					return false;
				}
				if (!supportsAutomaticTextureBatching(currentMaterial, material))
				{
					lastTextureCompatibilityReason = BatchEndReason.AUTOMATIC_BATCHING_UNSUPPORTED;
					return false;
				}
				if (shouldSplitForMultiBatchPriority(currentTexture, texture))
				{
					multiBatchPrioritySplitCount++;
					lastTextureCompatibilityReason = BatchEndReason.PRIORITY_SPLIT;
					return false;
				}
				if (canUseTextureArray(currentTexture, texture, currentMaterial, material, context))
				{
					switchSingleToTextureArray();
					return canBatchIntoTextureArray(texture, context);
				}
				if (canUseMultiArraySampler(currentTexture, texture, currentMaterial, material, context))
				{
					switchSingleToMultiArraySampler(texture);
					return canBatchIntoMultiArraySampler(texture, context);
				}
				if (canUseMultiSampler(currentTexture, texture, currentMaterial, material, context))
				{
					switchSingleToMultiSampler(texture);
					return true;
				}
				lastTextureCompatibilityReason = BatchEndReason.TEXTURE_UPGRADE_UNAVAILABLE;
				noteSdfFamilyPressure(currentTexture, texture, material, context);
				return false;

			case TextureBatchMode.MULTI_SAMPLER:
				if (shouldSplitCurrentMultiSamplerBatchForPriority(texture))
				{
					multiBatchPrioritySplitCount++;
					lastTextureCompatibilityReason = BatchEndReason.PRIORITY_SPLIT;
					return false;
				}
				var canBatchMultiSamplerTexture = canBatchIntoMultiSampler(texture, context);
				if (!canBatchMultiSamplerTexture) {
					if (findTextureSlot(texture) >= 0) lastTextureCompatibilityReason = BatchEndReason.SAMPLING;
					else { lastTextureCompatibilityReason = BatchEndReason.TEXTURE_SLOT_CAPACITY;noteTexturePressure(texture,context); }
				}
				return canBatchMultiSamplerTexture;

			case TextureBatchMode.TEXTURE_ARRAY:
				var canBatchArrayTexture = canBatchIntoTextureArray(texture, context);
				if (canBatchArrayTexture) return true;
				if (canPromoteTextureArrayToMultiArray(texture, context))
				{
					promoteTextureArrayToMultiArraySampler();
					return canBatchIntoMultiArraySampler(texture, context);
				}
				lastTextureCompatibilityReason = BatchEndReason.TEXTURE_ARRAY_FAMILY;
				if(currentMaterial.hasExactMaterialClass(SDFMaterial))noteTexturePressure(texture,context);
				return false;

			case TextureBatchMode.MULTI_ARRAY_SAMPLER:
				var canBatchMultiArrayTexture = canBatchIntoMultiArraySampler(texture, context);
				if (!canBatchMultiArrayTexture) {
					lastTextureCompatibilityReason = BatchEndReason.TEXTURE_ARRAY_FAMILY;
					if(context.supportsTextureArrays() && supportsHybridArrayBatching(currentMaterial,currentMaterial)
						&& resolveTextureArrayFamily(texture)!=null && findArrayFamilySlot(resolveTextureArrayFamily(texture))<0 && currentArrayFamilies.length>=getAvailableTextureSlots(currentMaterial,currentMaterial,context))noteTexturePressure(texture,context);
				}
				return canBatchMultiArrayTexture;

			default:
				lastTextureCompatibilityReason = BatchEndReason.BATCH_MODE;
				return false;
		}
	}

	private inline function supportsAutomaticTextureBatching(left:Material, right:Material):Bool
	{
		return left != null
			&& right != null
			&& left.supportsAutomaticTextureBatching()
			&& right.supportsAutomaticTextureBatching();
	}

	private function prepareTextureModeForTextureInfo(textureInfo:BatchTextureInfo, material:Material, context:RenderContext):Bool
	{
		if (textureInfo != null && textureInfo.mode == TextureBatchMode.SINGLE)
			return prepareTextureModeForTexture(textureInfo.texture,material,context);
		lastTextureCompatibilityReason = null;
		var resolvedTextureInfo = textureInfo != null ? textureInfo : BatchTextureInfo.single(null);

		switch (currentBatchMode)
		{
			case TextureBatchMode.SINGLE:
				switch (resolvedTextureInfo.mode)
				{
					case TextureBatchMode.SINGLE:
						return prepareTextureModeForTexture(resolvedTextureInfo.texture, material, context);

					case TextureBatchMode.TEXTURE_ARRAY:
						if (!supportsAutomaticTextureBatching(currentMaterial, material))
						{
							lastTextureCompatibilityReason = BatchEndReason.AUTOMATIC_BATCHING_UNSUPPORTED;
							return false;
						}
						if (canUseTextureArrayInfoFromSingle(currentTexture, resolvedTextureInfo, currentMaterial, material, context))
						{
							switchSingleToTextureArray();
							return canBatchTextureArrayInfo(resolvedTextureInfo, context);
						}
						if (canUseTextureArrayInfoAsMultiArrayFromSingle(currentTexture, resolvedTextureInfo, currentMaterial, material, context))
						{
							switchSingleToMultiArraySamplerWithFamily(resolvedTextureInfo.arrayFamily);
							return canBatchTextureArrayInfoIntoMultiArray(resolvedTextureInfo, context);
						}
						lastTextureCompatibilityReason = BatchEndReason.TEXTURE_ARRAY_FAMILY;
						return false;

					case TextureBatchMode.MULTI_SAMPLER:
						if (!supportsAutomaticTextureBatching(currentMaterial, material))
						{
							lastTextureCompatibilityReason = BatchEndReason.AUTOMATIC_BATCHING_UNSUPPORTED;
							return false;
						}
						if (!canUseMultiSamplerInfoFromSingle(currentTexture, resolvedTextureInfo, currentMaterial, material, context))
						{
							lastTextureCompatibilityReason = BatchEndReason.TEXTURE_SLOT_CAPACITY;
							return false;
						}
						switchSingleToMultiSamplerTextures(resolvedTextureInfo.textures);
						return canBatchMultiSamplerInfo(resolvedTextureInfo, context);

					case TextureBatchMode.MULTI_ARRAY_SAMPLER:
						if (!supportsAutomaticTextureBatching(currentMaterial, material))
						{
							lastTextureCompatibilityReason = BatchEndReason.AUTOMATIC_BATCHING_UNSUPPORTED;
							return false;
						}
						if (resolveTextureArrayLayer(currentTexture) >= 0
							&& canUseMultiArrayInfoWithFamily(resolveTextureArrayFamily(currentTexture), resolvedTextureInfo, material, context))
						{
							switchSingleToMultiArraySamplerWithFamily(null);
							return canBatchMultiArraySamplerInfo(resolvedTextureInfo, context);
						}
						lastTextureCompatibilityReason = BatchEndReason.TEXTURE_ARRAY_FAMILY;
						return false;

					default:
						lastTextureCompatibilityReason = BatchEndReason.BATCH_MODE;
						return false;
				}

			case TextureBatchMode.MULTI_SAMPLER:
				switch (resolvedTextureInfo.mode)
				{
					case TextureBatchMode.SINGLE:
						return canBatchIntoMultiSampler(resolvedTextureInfo.texture, context);

					case TextureBatchMode.MULTI_SAMPLER:
						var canBatchMultiSamplerPayload = canBatchMultiSamplerInfo(resolvedTextureInfo, context);
						if (!canBatchMultiSamplerPayload) lastTextureCompatibilityReason = BatchEndReason.TEXTURE_SLOT_CAPACITY;
						return canBatchMultiSamplerPayload;

					default:
						lastTextureCompatibilityReason = BatchEndReason.BATCH_MODE;
						return false;
				}

			case TextureBatchMode.TEXTURE_ARRAY:
				switch (resolvedTextureInfo.mode)
				{
					case TextureBatchMode.SINGLE:
						if (canBatchIntoTextureArray(resolvedTextureInfo.texture, context)) return true;
						if (canPromoteTextureArrayToMultiArray(resolvedTextureInfo.texture, context))
						{
							promoteTextureArrayToMultiArraySampler();
							return canBatchIntoMultiArraySampler(resolvedTextureInfo.texture, context);
						}
						lastTextureCompatibilityReason = BatchEndReason.TEXTURE_ARRAY_FAMILY;
						return false;

					case TextureBatchMode.TEXTURE_ARRAY:
						var canBatchArrayPayload = canBatchTextureArrayInfo(resolvedTextureInfo, context);
						if (canBatchArrayPayload) return true;
						if (canPromoteTextureArrayInfoToMultiArray(resolvedTextureInfo, context))
						{
							promoteTextureArrayToMultiArraySampler();
							return canBatchTextureArrayInfoIntoMultiArray(resolvedTextureInfo, context);
						}
						lastTextureCompatibilityReason = BatchEndReason.TEXTURE_ARRAY_FAMILY;
						return false;

					case TextureBatchMode.MULTI_ARRAY_SAMPLER:
						if (canUseMultiArrayInfoWithFamily(currentArrayFamily, resolvedTextureInfo, material, context))
						{
							promoteTextureArrayToMultiArraySampler();
							return canBatchMultiArraySamplerInfo(resolvedTextureInfo, context);
						}
						lastTextureCompatibilityReason = BatchEndReason.TEXTURE_ARRAY_FAMILY;
						return false;

					default:
						lastTextureCompatibilityReason = BatchEndReason.BATCH_MODE;
						return false;
				}

			case TextureBatchMode.MULTI_ARRAY_SAMPLER:
				switch (resolvedTextureInfo.mode)
				{
					case TextureBatchMode.SINGLE:
						var canBatchHybridSingle = canBatchIntoMultiArraySampler(resolvedTextureInfo.texture, context);
						if (!canBatchHybridSingle) lastTextureCompatibilityReason = BatchEndReason.TEXTURE_ARRAY_FAMILY;
						return canBatchHybridSingle;

					case TextureBatchMode.TEXTURE_ARRAY:
						var canBatchHybridArrayPayload = canBatchTextureArrayInfoIntoMultiArray(resolvedTextureInfo, context);
						if (!canBatchHybridArrayPayload) lastTextureCompatibilityReason = BatchEndReason.TEXTURE_ARRAY_FAMILY;
						return canBatchHybridArrayPayload;

					case TextureBatchMode.MULTI_ARRAY_SAMPLER:
						var canBatchHybridPayload = canBatchMultiArraySamplerInfo(resolvedTextureInfo, context);
						if (!canBatchHybridPayload) lastTextureCompatibilityReason = BatchEndReason.TEXTURE_ARRAY_FAMILY;
						return canBatchHybridPayload;

					default:
						lastTextureCompatibilityReason = BatchEndReason.BATCH_MODE;
						return false;
				}

			default:
				lastTextureCompatibilityReason = BatchEndReason.BATCH_MODE;
				return false;
		}
	}

	private inline function canUseTextureArray(first:Texture, second:Texture, firstMaterial:Material, secondMaterial:Material, context:RenderContext):Bool
	{
		if (first == null || second == null || !context.supportsTextureArrays()) return false;
		if (getAvailableTextureSlots(firstMaterial, secondMaterial, context) < 1) return false;
		var firstFamily = first.data != null ? first.data.arrayFamily : null;
		return firstFamily != null
			&& sampledAlike(firstMaterial.samplerState, secondMaterial.samplerState, null)
			&& second.data != null
			&& second.data.arrayFamily == firstFamily
			&& firstFamily.layerCount >= firstFamily.minimumLayers
			&& first.data.arrayFamilyLayer >= 0
			&& second.data.arrayFamilyLayer >= 0;
	}

	private inline function canUseMultiSampler(first:Texture, second:Texture, firstMaterial:Material, secondMaterial:Material, context:RenderContext):Bool
	{
		return first != null
			&& second != null
			&& !requiresArraySubmission(first, context)
			&& !requiresArraySubmission(second, context)
			&& getAvailableTextureSlots(firstMaterial, secondMaterial, context) >= 2;
	}

	/** Keep ready array storage on the array path instead of lazily uploading each
	 * layer again as a 2D sampler when a standalone texture interrupts the batch.
	 * Devices without arrays retain the existing standalone fallback. So does a family of
	 * too few layers to need its array (`TextureArrayFamily.minimumLayers`).
	 */
	private inline function requiresArraySubmission(texture:Texture, context:RenderContext):Bool
	{
		return context != null && context.supportsTextureArrays()
			&& isFamilyLargeEnough(resolveTextureArrayFamily(texture)) && resolveTextureArrayLayer(texture) >= 0;
	}

	private static inline function isFamilyLargeEnough(family:TextureArrayFamily):Bool
	{
		return family != null && family.layerCount >= family.minimumLayers;
	}

	private inline function supportsHybridArrayBatching(firstMaterial:Material, secondMaterial:Material):Bool
	{
		var firstShader = firstMaterial != null && (firstMaterial.isShaderMaterial() || firstMaterial.isSdfMaterial());
		var secondShader = secondMaterial != null && (secondMaterial.isShaderMaterial() || secondMaterial.isSdfMaterial());
		return !firstShader && !secondShader;
	}

	private inline function resolveTextureArrayFamily(texture:Texture):TextureArrayFamily
	{
		return texture != null && texture.data != null ? texture.data.arrayFamily : null;
	}

	private inline function resolveTextureArrayLayer(texture:Texture):Int
	{
		return texture != null && texture.data != null ? texture.data.arrayFamilyLayer : -1;
	}

	private inline function canUseMultiArraySampler(first:Texture, second:Texture, firstMaterial:Material, secondMaterial:Material, context:RenderContext):Bool
	{
		if (!supportsHybridArrayBatching(firstMaterial, secondMaterial)) return false;
		if (first == null || second == null || context == null || !context.supportsTextureArrays())
		{
			return false;
		}
		if (getAvailableTextureSlots(firstMaterial, secondMaterial, context) < 2) return false;
		var firstFamily = resolveTextureArrayFamily(first);
		var secondFamily = resolveTextureArrayFamily(second);
		return firstFamily != null
			&& secondFamily != null
			&& firstFamily != secondFamily
			&& (isFamilyLargeEnough(firstFamily) || isFamilyLargeEnough(secondFamily))
			&& resolveTextureArrayLayer(first) >= 0
			&& resolveTextureArrayLayer(second) >= 0;
	}

	private function canUseTextureArrayInfoFromSingle(currentTexture:Texture, textureInfo:BatchTextureInfo, currentMaterial:Material, incomingMaterial:Material,
			context:RenderContext):Bool
	{
		if (currentTexture == null || textureInfo == null || textureInfo.mode != TextureBatchMode.TEXTURE_ARRAY || !context.supportsTextureArrays()) return false;
		if (getAvailableTextureSlots(currentMaterial, incomingMaterial, context) < 1) return false;
		var currentData = currentTexture.data;
		return currentData != null
			&& currentData.arrayFamily != null
			&& currentData.arrayFamily == textureInfo.arrayFamily
			&& sampledAlike(currentMaterial.samplerState, incomingMaterial.samplerState, null)
			&& currentData.arrayFamilyLayer >= 0;
	}

	private function canUseMultiSamplerInfoFromSingle(currentTexture:Texture, textureInfo:BatchTextureInfo, currentMaterial:Material, incomingMaterial:Material,
			context:RenderContext):Bool
	{
		if (currentTexture == null || textureInfo == null || textureInfo.mode != TextureBatchMode.MULTI_SAMPLER) return false;
		if (requiresArraySubmission(currentTexture, context)) return false;
		var textures = textureInfo.textures;
		if (textures == null || textures.length == 0) return false;
		var availableSlots = getAvailableTextureSlots(currentMaterial, incomingMaterial, context);
		if (availableSlots < 2) return false;

		var uniqueCount = 1;
		for (texture in textures)
		{
			if (requiresArraySubmission(texture, context)) return false;
			if (texture == null) continue;
			if (haveSameTextureSource(texture, currentTexture))
			{
				if (!sampledAlike(currentMaterial.samplerState, incomingMaterial.samplerState, texture)) return false;
				continue;
			}

			var seen = false;
			for (existing in textures)
			{
				if (existing == texture) break;
				if (haveSameTextureSource(existing, texture))
				{
					seen = true;
					break;
				}
			}
			if (!seen) uniqueCount++;
			if (uniqueCount > availableSlots) return false;
		}

		return true;
	}

	private function canUseTextureArrayInfoAsMultiArrayFromSingle(currentTexture:Texture, textureInfo:BatchTextureInfo, currentMaterial:Material,
			incomingMaterial:Material, context:RenderContext):Bool
	{
		if (!supportsHybridArrayBatching(currentMaterial, incomingMaterial)) return false;
		if (currentTexture == null
			|| textureInfo == null
			|| textureInfo.mode != TextureBatchMode.TEXTURE_ARRAY
			|| context == null
			|| !context.supportsTextureArrays())
		{
			return false;
		}
		if (getAvailableTextureSlots(currentMaterial, incomingMaterial, context) < 2) return false;
		var currentFamily = resolveTextureArrayFamily(currentTexture);
		var currentLayer = resolveTextureArrayLayer(currentTexture);
		return currentFamily != null
			&& textureInfo.arrayFamily != null
			&& textureInfo.arrayFamily != currentFamily
			&& currentLayer >= 0;
	}

	/** Whether a batch that draws from one array so far can take something that draws from several. */
	private function canUseMultiArrayInfoWithFamily(family:TextureArrayFamily, textureInfo:BatchTextureInfo, incomingMaterial:Material, context:RenderContext):Bool
	{
		if (family == null || textureInfo.arrayFamilies == null || context == null || !context.supportsTextureArrays()) return false;
		if (!supportsHybridArrayBatching(currentMaterial, incomingMaterial)) return false;
		var families = textureInfo.arrayFamilies, required = 1;
		for (index in 0...families.length)
		{
			var other = families[index];
			if (other == family)
			{
				if (!sampledAlike(currentMaterial.samplerState, joiningSampler, null)) return false;
			}
			else if (other != null && families.indexOf(other) == index) required++;
		}
		return required >= 2 && required <= getAvailableTextureSlots(currentMaterial, incomingMaterial, context);
	}

	private function switchSingleToMultiSampler(nextTexture:Texture):Void
	{
		currentBatchMode = TextureBatchMode.MULTI_SAMPLER;
		currentTextures.resize(0);
		currentSamplers.resize(0);
		currentArrayFamilies.resize(0);
		if (currentTexture != null) addTextureSlot(currentTexture, currentMaterial.samplerState);
		if (nextTexture != null) ensureTextureSlot(nextTexture);
		writeSelectorRange(0, batchVertexCount, 0.0);
		currentArrayFamily = null;
	}

	private function switchSingleToMultiSamplerTextures(textures:Array<Texture>):Void
	{
		currentBatchMode = TextureBatchMode.MULTI_SAMPLER;
		currentTextures.resize(0);
		currentSamplers.resize(0);
		currentArrayFamilies.resize(0);
		if (currentTexture != null) addTextureSlot(currentTexture, currentMaterial.samplerState);

		if (textures != null)
		{
			for (texture in textures)
			{
				if (texture != null) ensureTextureSlot(texture);
			}
		}

		writeSelectorRange(0, batchVertexCount, 0.0);
		currentArrayFamily = null;
	}

	private function switchSingleToTextureArray():Void
	{
		currentBatchMode = TextureBatchMode.TEXTURE_ARRAY;
		currentTextures.resize(0);
		currentSamplers.resize(0);
		currentArrayFamilies.resize(0);
		currentArrayFamily = currentTexture != null && currentTexture.data != null ? currentTexture.data.arrayFamily : null;
		var initialLayer = currentTexture != null && currentTexture.data != null ? currentTexture.data.arrayFamilyLayer : -1;
		writeSelectorRange(0, batchVertexCount, initialLayer >= 0 ? initialLayer : 0.0);
	}

	private function switchSingleToMultiArraySampler(nextTexture:Texture):Void
	{
		currentBatchMode = TextureBatchMode.MULTI_ARRAY_SAMPLER;
		currentTextures.resize(0);
		currentSamplers.resize(0);
		currentArrayFamilies.resize(0);
		var slot = ensureArrayFamilySlot(currentTexture != null ? resolveTextureArrayFamily(currentTexture) : null, currentTexture, currentMaterial.samplerState);
		writeSelectorRange(0, batchVertexCount, slot >= 0 ? slot : 0.0);
		var initialLayer = resolveTextureArrayLayer(currentTexture);
		writeSecondarySelectorRange(0, batchVertexCount, initialLayer >= 0 ? initialLayer : 0.0);
		currentArrayFamily = null;
		if (nextTexture != null) ensureArrayFamilySlot(resolveTextureArrayFamily(nextTexture), nextTexture);
	}

	private function switchSingleToMultiArraySamplerWithFamily(family:TextureArrayFamily):Void
	{
		currentBatchMode = TextureBatchMode.MULTI_ARRAY_SAMPLER;
		currentTextures.resize(0);
		currentSamplers.resize(0);
		currentArrayFamilies.resize(0);
		var slot = ensureArrayFamilySlot(currentTexture != null ? resolveTextureArrayFamily(currentTexture) : null, currentTexture, currentMaterial.samplerState);
		writeSelectorRange(0, batchVertexCount, slot >= 0 ? slot : 0.0);
		var initialLayer = resolveTextureArrayLayer(currentTexture);
		writeSecondarySelectorRange(0, batchVertexCount, initialLayer >= 0 ? initialLayer : 0.0);
		currentArrayFamily = null;
		ensureArrayFamilySlot(family, null);
	}

	private function promoteTextureArrayToMultiArraySampler():Void
	{
		if (currentBatchMode != TextureBatchMode.TEXTURE_ARRAY) return;
		currentBatchMode = TextureBatchMode.MULTI_ARRAY_SAMPLER;
		currentTextures.resize(0);
		currentSamplers.resize(0);
		currentArrayFamilies.resize(0);
		ensureArrayFamilySlot(currentArrayFamily, currentTexture, currentMaterial.samplerState);
		copySecondarySelectorRange(batchSelectorData, batchVertexCount, 0, batchVertexCount);
		writeSelectorRange(0, batchVertexCount, 0.0);
		currentArrayFamily = null;
	}

	private function findArrayFamilySlot(family:TextureArrayFamily):Int
	{
		if (family == null) return -1;
		for (index in 0...currentArrayFamilies.length)
		{
			if (currentArrayFamilies[index] == family) return index;
		}
		return -1;
	}

	private function ensureArrayFamilySlot(family:TextureArrayFamily, representative:Texture, ?sampler:SamplerState):Int
	{
		if (family == null) return -1;
		var existing = findArrayFamilySlot(family);
		if (existing >= 0)
		{
			if (existing < currentTextures.length && currentTextures[existing] == null && representative != null) currentTextures[existing] = representative;
			return existing;
		}
		addTextureSlot(representative, sampler != null ? sampler : joiningSampler);
		return currentArrayFamilies.push(family) - 1;
	}

	private inline function canBatchIntoMultiSampler(texture:Texture, context:RenderContext):Bool
	{
		if (texture == null) return false;
		if (requiresArraySubmission(texture, context)) return false;
		var slot = findTextureSlot(texture);
		if (slot >= 0) return sampledAlike(currentSamplers[slot], joiningSampler, texture);
		return currentTextures.length < getAvailableTextureSlots(currentMaterial, currentMaterial, context);
	}

	private inline function canBatchIntoTextureArray(texture:Texture, context:RenderContext):Bool
	{
		if (getAvailableTextureSlots(currentMaterial, currentMaterial, context) < 1) return false;
		return texture != null
			&& texture.data != null
			&& texture.data.arrayFamily == currentArrayFamily
			&& sampledAlike(currentMaterial.samplerState, joiningSampler, null)
			&& texture.data.arrayFamilyLayer >= 0
			&& context.supportsTextureArrays();
	}

	private inline function canPromoteTextureArrayToMultiArray(texture:Texture, context:RenderContext):Bool
	{
		// A batch that began with geometry that was ready has an array, and no first texture
		var family = resolveTextureArrayFamily(texture);
		return currentBatchMode == TextureBatchMode.TEXTURE_ARRAY
			&& currentArrayFamily != null
			&& family != null
			&& family != currentArrayFamily
			&& resolveTextureArrayLayer(texture) >= 0
			&& supportsHybridArrayBatching(currentMaterial, currentMaterial)
			&& context != null
			&& context.supportsTextureArrays()
			&& getAvailableTextureSlots(currentMaterial, currentMaterial, context) >= 2;
	}

	private inline function canBatchTextureArrayInfo(textureInfo:BatchTextureInfo, context:RenderContext):Bool
	{
		return textureInfo != null
			&& textureInfo.mode == TextureBatchMode.TEXTURE_ARRAY
			&& textureInfo.arrayFamily != null
			&& textureInfo.arrayFamily == currentArrayFamily
			&& sampledAlike(currentMaterial.samplerState, joiningSampler, null)
			&& getAvailableTextureSlots(currentMaterial, currentMaterial, context) >= 1
			&& context.supportsTextureArrays();
	}

	private inline function canPromoteTextureArrayInfoToMultiArray(textureInfo:BatchTextureInfo, context:RenderContext):Bool
	{
		if (currentBatchMode != TextureBatchMode.TEXTURE_ARRAY || textureInfo == null || textureInfo.mode != TextureBatchMode.TEXTURE_ARRAY) return false;
		if (!supportsHybridArrayBatching(currentMaterial, currentMaterial)) return false;
		if (context == null || !context.supportsTextureArrays()) return false;
		if (getAvailableTextureSlots(currentMaterial, currentMaterial, context) < 2) return false;
		return currentArrayFamily != null
			&& textureInfo.arrayFamily != null
			&& textureInfo.arrayFamily != currentArrayFamily;
	}

	private inline function canBatchIntoMultiArraySampler(texture:Texture, context:RenderContext):Bool
	{
		if (context == null || !context.supportsTextureArrays() || !supportsHybridArrayBatching(currentMaterial, currentMaterial))
		{
			return false;
		}
		var family = resolveTextureArrayFamily(texture);
		if (family == null || resolveTextureArrayLayer(texture) < 0) return false;
		var slot = findArrayFamilySlot(family);
		if (slot >= 0) return sampledAlike(currentSamplers[slot], joiningSampler, null);
		return currentArrayFamilies.length < getAvailableTextureSlots(currentMaterial, currentMaterial, context);
	}

	private inline function canBatchTextureArrayInfoIntoMultiArray(textureInfo:BatchTextureInfo, context:RenderContext):Bool
	{
		if (textureInfo == null || textureInfo.mode != TextureBatchMode.TEXTURE_ARRAY || textureInfo.arrayFamily == null) return false;
		if (context == null || !context.supportsTextureArrays() || !supportsHybridArrayBatching(currentMaterial, currentMaterial))
		{
			return false;
		}
		var slot = findArrayFamilySlot(textureInfo.arrayFamily);
		if (slot >= 0) return sampledAlike(currentSamplers[slot], joiningSampler, null);
		return currentArrayFamilies.length < getAvailableTextureSlots(currentMaterial, currentMaterial, context);
	}

	private function canBatchMultiSamplerInfo(textureInfo:BatchTextureInfo, context:RenderContext):Bool
	{
		if (textureInfo == null || textureInfo.mode != TextureBatchMode.MULTI_SAMPLER || textureInfo.textures == null || textureInfo.textures.length == 0)
		{
			return false;
		}

		for (texture in textureInfo.textures)
		{
			if (texture == null) continue;
			if (!canBatchIntoMultiSampler(texture, context)) return false;
		}

		return true;
	}

	private function canBatchMultiArraySamplerInfo(textureInfo:BatchTextureInfo, context:RenderContext):Bool
	{
		if (textureInfo == null || textureInfo.mode != TextureBatchMode.MULTI_ARRAY_SAMPLER || textureInfo.arrayFamilies == null
			|| textureInfo.arrayFamilies.length == 0)
		{
			return false;
		}
		if (context == null || !context.supportsTextureArrays() || !supportsHybridArrayBatching(currentMaterial, currentMaterial))
		{
			return false;
		}

		var availableSlots = getAvailableTextureSlots(currentMaterial, currentMaterial, context);
		var required = currentArrayFamilies.length;
		var newFamilies:Array<TextureArrayFamily> = [];
		for (family in textureInfo.arrayFamilies)
		{
			if (family == null) continue;
			var slot = findArrayFamilySlot(family);
			if (slot >= 0)
			{
				if (!sampledAlike(currentSamplers[slot], joiningSampler, null)) return false;
				continue;
			}
			var seen = false;
			for (existing in newFamilies)
			{
				if (existing == family)
				{
					seen = true;
					break;
				}
			}
			if (seen) continue;
			required++;
			if (required > availableSlots) return false;
			newFamilies.push(family);
		}

		return true;
	}

	private inline function getAvailableTextureSlots(firstMaterial:Material, secondMaterial:Material, context:RenderContext):Int
	{
		var total = context != null ? context.getMaxBatchTextureSlots() : 1;
		var firstReserved = firstMaterial != null ? firstMaterial.getReservedTextureSlotCount() : 0;
		var secondReserved = secondMaterial != null ? secondMaterial.getReservedTextureSlotCount() : 0;
		var reserved = firstReserved > secondReserved ? firstReserved : secondReserved;
		var available = total - reserved;
		return available > 0 ? available : 0;
	}

	private inline function haveSameTextureSource(left:Texture, right:Texture):Bool
	{
		if (left == right) return true;
		var leftData = left != null ? left.data : null;
		var rightData = right != null ? right.data : null;
		return leftData == rightData;
	}

	private inline function wouldOverflowVertexRange(additionalVertices:Int):Bool
	{
		return batchVertexCount + additionalVertices > IndexData.MAX_VERTICES;
	}

	private inline function exceedsIndexableVertexRange(vertexCount:Int):Bool
	{
		return vertexCount > IndexData.MAX_VERTICES;
	}

	private inline function rejectOversizedContribution(vertexCount:Int, source:String):Void
	{
		throw new RenderError(source + " supplies " + vertexCount + " vertices, exceeding the 16-bit indexable limit of " + IndexData.MAX_VERTICES
			+ "; split the geometry into smaller meshes.");
	}

	private inline function createTexturedQuadMaterial(texture:Texture, samplerState:SamplerState):Material
	{
		var material = new Material(texture);
		if (samplerState != null)
		{
			material.samplerState.copyFrom(samplerState);
		}
		return material;
	}

	/** `material`, or a copy of it if `samplerState` has its textures sampled in another way than its own. */
	private static function sampledBy(material:Material, samplerState:SamplerState):Material
	{
		if (samplerState == null || samplerState.equals(material.samplerState)) return material;
		var copy = material.clone();
		copy.samplerState.copyFrom(samplerState);
		return copy;
	}

	private inline function createBatchMaterialForTextureInfo(textureInfo:BatchTextureInfo, samplerState:SamplerState):Material
	{
		var material = new Material(resolvePrimaryTexture(textureInfo));
		if (samplerState != null)
		{
			material.samplerState.copyFrom(samplerState);
		}
		return material;
	}

	private function ensureCapacity(requiredVertices:Int, requiredIndices:Int, ?vertexFormat:VertexDataFormat):Void
	{
		var resolvedFormat = vertexFormat != null ? vertexFormat : currentVertexFormat;
		var stride = resolvedFormat != null ? resolvedFormat.stride : VertexDataFormat.STANDARD.stride;
		var requiredVertexFloats = requiredVertices * stride;
		if (requiredVertexFloats > batchVertices.length)
		{
			var expandedVertices = new Float32Array(expandCapacity(batchVertices.length, requiredVertexFloats));
			var existingStride = currentVertexFormat != null ? currentVertexFormat.stride : stride;
			for (index in 0...(batchVertexCount * existingStride))
			{
				expandedVertices[index] = batchVertices[index];
			}
			batchVertices = expandedVertices;
		}

		if (requiredVertices > batchSelectorData.length)
		{
			var expandedSelectors = new Float32Array(expandCapacity(batchSelectorData.length, requiredVertices));
			for (index in 0...batchVertexCount)
			{
				expandedSelectors[index] = batchSelectorData[index];
			}
			batchSelectorData = expandedSelectors;
		}

		if (requiredVertices > batchSecondarySelectorData.length)
		{
			var expandedSecondarySelectors = new Float32Array(expandCapacity(batchSecondarySelectorData.length, requiredVertices));
			for (index in 0...batchVertexCount)
			{
				expandedSecondarySelectors[index] = batchSecondarySelectorData[index];
			}
			batchSecondarySelectorData = expandedSecondarySelectors;
		}

		if (requiredIndices > batchIndices.length)
		{
			var expandedIndices = new UInt16Array(expandCapacity(batchIndices.length, requiredIndices));
			for (index in 0...batchIndexCount)
			{
				expandedIndices[index] = batchIndices[index];
			}
			batchIndices = expandedIndices;
		}
	}

	private function expandCapacity(current:Int, required:Int):Int
	{
		var capacity = current > 0 ? current : 1;
		while (capacity < required)
		{
			capacity <<= 1;
		}

		return capacity;
	}

	private function flush(context:RenderContext):Void
	{
		if (batchVertexCount == 0 || batchIndexCount == 0 || currentBlendMode == null) return;
		// A batch can end before a second page promotes it (a blend boundary, or an animation
		// using just one page this frame). Keep explicit array members on their array storage;
		// otherwise that one frame reloads and uploads a redundant standalone copy of the page.
		if (currentBatchMode == TextureBatchMode.SINGLE
			&& supportsAutomaticTextureBatching(currentMaterial, currentMaterial)
			&& canUseTextureArray(currentTexture, currentTexture, currentMaterial, currentMaterial, context))
		{
			switchSingleToTextureArray();
		}

		var textureInfo = switch (currentBatchMode)
		{
			case TextureBatchMode.MULTI_SAMPLER:
				flushTextureInfo.setTo(TextureBatchMode.MULTI_SAMPLER, null, currentTextures, batchSelectorData, batchVertexCount);
			case TextureBatchMode.TEXTURE_ARRAY:
				flushTextureInfo.setTo(TextureBatchMode.TEXTURE_ARRAY, null, null, batchSelectorData, batchVertexCount, currentArrayFamily);
			case TextureBatchMode.MULTI_ARRAY_SAMPLER:
				flushTextureInfo.setTo(TextureBatchMode.MULTI_ARRAY_SAMPLER, null, currentTextures, batchSelectorData, batchVertexCount, null,
					currentArrayFamilies, batchSecondarySelectorData, batchVertexCount);
			default:
				// With no pictures among them, plain colors need none bound.
				if (!batchIsTextured) currentTexture = null;
				flushTextureInfo.setTo(TextureBatchMode.SINGLE, currentTexture);
		};

		if (batchUsesSamplingData) {
			textureInfo.samplingData = batchSamplingData;
			textureInfo.samplingVertexCount = batchVertexCount;
		}
		if (currentBatchMode == TextureBatchMode.MULTI_SAMPLER || currentBatchMode == TextureBatchMode.MULTI_ARRAY_SAMPLER) textureInfo.samplers = currentSamplers;
		context.drawMeshBatch(batchVertices, batchVertexCount, batchIndices, batchIndexCount, currentBlendMode, textureInfo, batchQuadCount, batchUsesCanonicalQuadIndices,
			currentMaterial != null ? currentMaterial.samplerState : null, currentMaterial, currentMaterialScale);
		flushTextureInfo.release();
		ends.add(endReason);
		telemetryCommitBufferedBatch(currentBatchMode, currentBlendMode, batchQuadCount, batchVertexCount, batchIndexCount, currentMaterial, currentArrayFamily,
			currentTexture, currentTextures, getAvailableTextureSlots(currentMaterial, currentMaterial, context));
		if (preserveEvidence) preserveEvidence = false;
		else finishEvidence();

		batchVertexCount = 0;
		batchIndexCount = 0;
		batchQuadCount = 0;
		batchUsesCanonicalQuadIndices = true;
		batchUsesSamplingData = false;
		currentMaterial = null;
		currentBlendMode = null;
		currentBatchMode = TextureBatchMode.SINGLE;
		currentMaterialScale = 1.0;
		currentTexture = null;
		currentTextures.resize(0);
		currentSamplers.resize(0);
		currentArrayFamily = null;
		currentArrayFamilies.resize(0);
		currentVertexFormat = VertexDataFormat.STANDARD;
		lastTextureCompatibilityReason = null;
	}

	private inline function hasRenderableTextureInfo(textureInfo:BatchTextureInfo):Bool
	{
		return textureInfo != null && textureInfo.hasTexture();
	}

	private inline function resolvePrimaryTexture(textureInfo:BatchTextureInfo):Texture
	{
		if (textureInfo == null) return null;
		return switch (textureInfo.mode)
		{
			case TextureBatchMode.MULTI_SAMPLER:
				textureInfo.textures != null && textureInfo.textures.length > 0 ? textureInfo.textures[0] : null;
			case TextureBatchMode.MULTI_ARRAY_SAMPLER:
				textureInfo.textures != null && textureInfo.textures.length > 0 ? textureInfo.textures[0] : null;
			default:
				textureInfo.texture;
		};
	}

	private function tryAddParticles(batch:ParticleBatch, transform:Matrix, alpha:Float, context:RenderContext):Bool
	{
		if (batch == null || context == null || batch.__getActiveParticleCount() == 0) return false;

		var incomingMode = batch.__getInstancedBatchMode(context);
		if (incomingMode == null) return false;

		if (batchVertexCount > 0)
		{
			endFor(BatchEndReason.PARTICLE_BATCH);
			flush(context);
		}

		var incomingTexture = batch.__getInstancedPrimaryTexture();
		if (!hasRenderableTexture(incomingTexture)) return false;
		var incomingTextures = batch.__getInstancedTextures();
		var incomingFamily = batch.__getInstancedArrayFamily();
		var incomingPrimaryLayer = batch.__getInstancedPrimaryArrayLayer();
		var incomingSelectorOffset = 0;

		if (particleInstanceCount > 0)
		{
			incomingSelectorOffset = resolveParticleBatchSelectorOffset(batch, incomingMode, incomingTexture, incomingTextures, incomingFamily, incomingPrimaryLayer, context);
			if (incomingSelectorOffset < 0)
			{
				endFor(BatchEndReason.TEXTURE_COMPATIBILITY);
				flushParticleBatch(context);
			}
		}

		if (particleInstanceCount == 0)
		{
			beginParticleBatch(batch, incomingMode, incomingTexture, incomingTextures, incomingFamily);
			incomingSelectorOffset = 0;
		}

		var incomingCount = batch.__getActiveParticleCount();
		ensureParticleInstanceCapacity(particleInstanceCount + incomingCount);
		particleInstanceCount += batch.__writeInstanceData(particleInstances, particleInstanceCount, transform, alpha, incomingSelectorOffset);
		telemetryNoteParticleContribution(incomingCount);
		return true;
	}

	private function beginParticleBatch(batch:ParticleBatch, mode:TextureBatchMode, texture:Texture, textures:Array<Texture>, family:TextureArrayFamily):Void
	{
		currentParticleMaterial = batch.material;
		currentParticleBlendMode = batch.__getRenderBlendMode();
		currentParticleBatchMode = mode;
		currentParticleTexture = texture;
		currentParticleArrayFamily = family != null ? family : resolveParticleArrayFamily(texture, null);
		currentParticleTextures.resize(0);
		if (textures != null)
		{
			for (candidate in textures)
			{
				if (candidate != null) currentParticleTextures.push(candidate);
			}
		}
		if (currentParticleTextures.length == 0 && texture != null)
		{
			currentParticleTextures.push(texture);
		}
		telemetryBeginParticleBatch();
	}

	private function resolveParticleBatchSelectorOffset(batch:ParticleBatch, incomingMode:TextureBatchMode, incomingTexture:Texture, incomingTextures:Array<Texture>,
			incomingFamily:TextureArrayFamily, incomingPrimaryLayer:Int, context:RenderContext):Int
	{
		if (currentParticleBlendMode != batch.__getRenderBlendMode()) return -1;
		if (currentParticleMaterial == null || !currentParticleMaterial.canShareBatchMaterialWith(batch.material)) return -1;

		switch (currentParticleBatchMode)
		{
			case TextureBatchMode.TEXTURE_ARRAY:
				return currentParticleArrayFamily != null
					&& incomingPrimaryLayer >= 0
					&& incomingFamily == currentParticleArrayFamily
					? 0
					: -1;

			case TextureBatchMode.MULTI_SAMPLER:
				return resolveParticleMultiSamplerOffset(incomingTextures, context);

			default:
				if (incomingMode == TextureBatchMode.SINGLE && haveSameTextureSource(currentParticleTexture, incomingTexture))
				{
					return 0;
				}

				if (!supportsAutomaticTextureBatching(currentParticleMaterial, batch.material))
				{
					return -1;
				}

				if (canUseParticleTextureArray(currentParticleTexture, incomingTexture, currentParticleArrayFamily, incomingFamily, incomingPrimaryLayer, context))
				{
					currentParticleBatchMode = TextureBatchMode.TEXTURE_ARRAY;
					currentParticleArrayFamily = incomingFamily != null ? incomingFamily : resolveParticleArrayFamily(currentParticleTexture, currentParticleArrayFamily);
					currentParticleTextures.resize(0);
					return 0;
				}

				return promoteParticleBatchToMultiSampler(incomingTextures, context);
		}
	}

	private inline function resolveParticleArrayFamily(texture:Texture, fallback:TextureArrayFamily):TextureArrayFamily
	{
		if (texture != null && texture.data != null && texture.data.arrayFamily != null)
		{
			return texture.data.arrayFamily;
		}

		return fallback;
	}

	private inline function canUseParticleTextureArray(currentTexture:Texture, incomingTexture:Texture, currentFamily:TextureArrayFamily,
			incomingFamily:TextureArrayFamily, incomingPrimaryLayer:Int, context:RenderContext):Bool
	{
		if (context == null || !context.supportsTextureArrays()) return false;
		if (incomingPrimaryLayer < 0) return false;

		var resolvedCurrentFamily = resolveParticleArrayFamily(currentTexture, currentFamily);
		var currentPrimaryLayer = currentTexture != null && currentTexture.data != null ? currentTexture.data.arrayFamilyLayer : -1;
		return resolvedCurrentFamily != null
			&& incomingFamily == resolvedCurrentFamily
			&& currentPrimaryLayer >= 0;
	}

	private function promoteParticleBatchToMultiSampler(incomingTextures:Array<Texture>, context:RenderContext):Int
	{
		if (context == null || incomingTextures == null || incomingTextures.length == 0) return -1;

		var promotedTextures:Array<Texture> = [];
		if (currentParticleTextures.length > 0)
		{
			for (texture in currentParticleTextures)
			{
				if (texture != null) promotedTextures.push(texture);
			}
		}
		else if (currentParticleTexture != null)
		{
			promotedTextures.push(currentParticleTexture);
		}

		if (promotedTextures.length == 0) return -1;

		var offset = findParticleTextureSegment(promotedTextures, incomingTextures);
		if (offset < 0)
		{
			var availableSlots = getAvailableTextureSlots(currentParticleMaterial, currentParticleMaterial, context);
			if (promotedTextures.length + incomingTextures.length > availableSlots) return -1;
			offset = promotedTextures.length;
			for (texture in incomingTextures)
			{
				if (texture != null) promotedTextures.push(texture);
			}
		}

		currentParticleBatchMode = TextureBatchMode.MULTI_SAMPLER;
		currentParticleArrayFamily = null;
		currentParticleTextures = promotedTextures;
		return offset;
	}

	private function resolveParticleMultiSamplerOffset(incomingTextures:Array<Texture>, context:RenderContext):Int
	{
		if (context == null || incomingTextures == null || incomingTextures.length == 0) return -1;
		var offset = findParticleTextureSegment(currentParticleTextures, incomingTextures);
		if (offset >= 0) return offset;

		var availableSlots = getAvailableTextureSlots(currentParticleMaterial, currentParticleMaterial, context);
		if (currentParticleTextures.length + incomingTextures.length > availableSlots) return -1;

		offset = currentParticleTextures.length;
		for (texture in incomingTextures)
		{
			if (texture != null) currentParticleTextures.push(texture);
		}
		return offset;
	}

	private function findParticleTextureSegment(pool:Array<Texture>, segment:Array<Texture>):Int
	{
		if (pool == null || segment == null || pool.length == 0 || segment.length == 0) return -1;
		if (segment.length > pool.length) return -1;

		for (start in 0...(pool.length - segment.length + 1))
		{
			var matches = true;
			for (index in 0...segment.length)
			{
				if (!haveSameTextureSource(pool[start + index], segment[index]))
				{
					matches = false;
					break;
				}
			}
			if (matches) return start;
		}

		return -1;
	}

	private function ensureParticleInstanceCapacity(requiredInstances:Int):Void
	{
		var requiredFloats = requiredInstances * ParticleBatch.INSTANCE_FLOATS;
		if (requiredFloats <= particleInstances.length) return;

		var expanded = new Float32Array(expandCapacity(particleInstances.length, requiredFloats));
		for (index in 0...(particleInstanceCount * ParticleBatch.INSTANCE_FLOATS))
		{
			expanded[index] = particleInstances[index];
		}
		particleInstances = expanded;
	}

	private function flushParticleBatch(context:RenderContext):Void
	{
		if (particleInstanceCount == 0 || currentParticleBlendMode == null || context == null) return;

		var textureInfo = currentParticleBatchMode == TextureBatchMode.TEXTURE_ARRAY
			? flushTextureInfo.setTo(TextureBatchMode.TEXTURE_ARRAY, null, null, null, 0, currentParticleArrayFamily)
			: (currentParticleBatchMode == TextureBatchMode.MULTI_SAMPLER
				? flushTextureInfo.setTo(TextureBatchMode.MULTI_SAMPLER, null, currentParticleTextures)
				: flushTextureInfo.setTo(TextureBatchMode.SINGLE, currentParticleTexture));
		context.drawParticleBatch(particleInstances, particleInstanceCount, currentParticleBlendMode, textureInfo,
			currentParticleMaterial != null ? currentParticleMaterial.samplerState : null);
		flushTextureInfo.release();
		ends.add(endReason);
		telemetryCommitParticleBatch(currentParticleBatchMode, currentParticleBlendMode, particleInstanceCount, currentParticleMaterial,
			currentParticleArrayFamily, currentParticleTexture, currentParticleTextures,
			getAvailableTextureSlots(currentParticleMaterial, currentParticleMaterial, context));

		particleInstanceCount = 0;
		currentParticleArrayFamily = null;
		currentParticleBatchMode = TextureBatchMode.SINGLE;
		currentParticleBlendMode = null;
		currentParticleMaterial = null;
		currentParticleTexture = null;
		currentParticleTextures.resize(0);
	}

	private function flushPendingSingle(context:RenderContext):Void
	{
		if (pendingSingleMesh == null) return;

		var reason = endReason;
		if (!context.drawFastQuadMesh(pendingSingleMesh, pendingSingleTransform, pendingSingleAlpha))
		{
			if (batchVertexCount > 0 && wouldOverflowVertexRange(pendingSingleMesh.numVertices))
			{
				endFor(BatchEndReason.VERTEX_CAPACITY);
				flush(context);
			}
			realizePendingSingleToBatch(context);
			endFor(reason);
			flush(context);
		}
		else {
			ends.add(reason);
			telemetryRecordPendingSingleFastDraw(pendingSingleMesh, reason);
			if (preserveEvidence) preserveEvidence = false;
			else finishEvidence();
		}

		pendingSingleMesh = null;
		pendingSingleAlpha = 1.0;
		pendingSingleScale = 1.0;
		telemetryClearPendingSingleSource();
	}

	private inline function canBatchPendingTexture(texture:Texture, material:Material, blendMode:BlendMode, context:RenderContext):Bool
	{
		if (pendingSingleMesh == null) return false;
		if (resolveBatchBlendMode(pendingSingleMesh.__getRenderBlendMode(), pendingSingleMesh.material, context) != blendMode) return endsFor(BatchEndReason.BLEND_MODE);
		if (!canShareMaterial(pendingSingleMesh.material, material)) return endsFor(BatchEndReason.MATERIAL);

		var pendingTexture = resolveMeshTexture(pendingSingleMesh, context);
		if (haveSameTextureSource(pendingTexture, texture)) return sampledAlike(pendingSingleMesh.material.samplerState, material.samplerState, texture)
			|| endsFor(BatchEndReason.SAMPLING);
		if (!supportsAutomaticTextureBatching(pendingSingleMesh.material, material)) return endsFor(BatchEndReason.AUTOMATIC_BATCHING_UNSUPPORTED);
		if (shouldSplitForMultiBatchPriority(pendingTexture, texture))
		{
			multiBatchPrioritySplitCount++;
			return endsFor(BatchEndReason.PRIORITY_SPLIT);
		}
		var compatible = canUseTextureArray(pendingTexture, texture, pendingSingleMesh.material, material, context)
			|| canUseMultiArraySampler(pendingTexture, texture, pendingSingleMesh.material, material, context)
			|| canUseMultiSampler(pendingTexture, texture, pendingSingleMesh.material, material, context);
		if (!compatible)
		{
			endFor(BatchEndReason.TEXTURE_UPGRADE_UNAVAILABLE);
			noteSdfFamilyPressure(pendingTexture, texture, material, context);
		}
		return compatible;
	}

	private inline function canUseSingleFastPath(mesh:Mesh, context:RenderContext):Bool
	{
		return mesh.supportsFastQuadRendering()
			&& mesh.material != null
			&& mesh.material.supportsSingleFastPath()
			&& !(supportsAutomaticTextureBatching(mesh.material, mesh.material)
				&& canUseTextureArray(mesh.material.texture, mesh.material.texture, mesh.material, mesh.material, context))
			&& (mesh.material.texture == null || resolveMeshTexture(mesh, context) == mesh.material.texture);
	}

	private inline function storePendingSingle(mesh:Mesh, transform:Matrix, alpha:Float, scale:Float):Void
	{
		noteEvidenceTexture(evidenceTexture(mesh.material.texture, mesh.material), capabilityObserver == null || uvsInSourceBounds(mesh.vertexData.rawData,mesh.numVertices,mesh.vertexData.format));
		pendingSingleMesh = mesh;
		pendingSingleTransform.copyFrom(transform);
		pendingSingleAlpha = alpha;
		pendingSingleScale = scale;
		telemetryCapturePendingSingleSource();
	}

	private function realizePendingSingleToBatch(context:RenderContext):Void
	{
		if (pendingSingleMesh == null) return;

		var mesh = pendingSingleMesh;
		var meshUsesCanonicalQuadIndices = mesh.usesCanonicalQuadIndices();
		ensureCapacity(batchVertexCount + mesh.numVertices, batchIndexCount + mesh.numIndices, mesh.vertexData.format);

		if (batchVertexCount == 0)
		{
			beginBatch(mesh, meshUsesCanonicalQuadIndices, pendingSingleScale, context);
		}
		else if (batchUsesCanonicalQuadIndices && !meshUsesCanonicalQuadIndices)
		{
			backfillCanonicalQuadIndices(batchQuadCount);
			batchUsesCanonicalQuadIndices = false;
		}

		if (meshUsesCanonicalQuadIndices && mesh.numVertices == VERTICES_PER_CANONICAL_QUAD)
		{
			mesh.material.copyQuadVertexDataToRaw(mesh.vertexData, batchVertices, batchVertexCount, pendingSingleTransform, pendingSingleAlpha);
		}
		else
		{
			mesh.material.copyVertexDataToRaw(mesh.vertexData, batchVertices, batchVertexCount, pendingSingleTransform, pendingSingleAlpha);
		}
		if (shouldEncodeAdditiveAsNormal(mesh.__getRenderBlendMode(), mesh.material, context))
		{
			clearBatchVertexAlpha(batchVertexCount, mesh.numVertices, mesh.vertexData.format);
		}

		if (!batchUsesCanonicalQuadIndices)
		{
			mesh.material.copyIndexDataToRaw(mesh.indexData, batchIndices, batchIndexCount, batchVertexCount);
		}

		writeTextureSelectors(mesh, batchVertexCount, context);
		applyPlacementUVs(mesh.material.texture, resolveMeshTexture(mesh, context), batchVertexCount, mesh.numVertices, mesh.vertexData.format);
		batchVertexCount += mesh.numVertices;
		batchIndexCount += mesh.numIndices;
		batchQuadCount += mesh.getQuadCountEstimate();
		telemetryNotePendingSingleContribution(mesh);
		telemetryClearPendingSingleSource();
		pendingSingleMesh = null;
		pendingSingleAlpha = 1.0;
		pendingSingleScale = 1.0;
	}

	private inline function hasCompatibleMaterialScaleValue(material:Material, scale:Float):Bool
	{
		if (material == null || !material.requiresMatchingBatchRenderScale()) return true;
		return Math.abs(scale - currentMaterialScale) <= 0.0001;
	}

	private inline function resolveMaterialScale(mesh:Mesh, transform:Matrix, projection:Projection3D):Float
	{
		return mesh != null && mesh.material != null ? mesh.material.getBatchRenderScale(transform, projection) : 1.0;
	}

	private inline function beginTexturedQuadBatch(texture:Texture, blendMode:BlendMode, material:Material):Void
	{
		currentMaterial = material != null ? material : new Material(texture);
		batchIsTextured = currentMaterial.texture != null;
		batchUsesSamplingData = false;
		currentBlendMode = blendMode;
		currentBatchMode = TextureBatchMode.SINGLE;
		currentMaterialScale = 1.0;
		currentTexture = texture;
		currentTextures.resize(0);
		currentSamplers.resize(0);
		currentArrayFamily = null;
		currentArrayFamilies.resize(0);
		currentVertexFormat = VertexDataFormat.STANDARD;
		batchUsesCanonicalQuadIndices = true;
		telemetryBeginBufferedBatch("textured_quad_batch", false);
	}

	private inline function beginRawBatch(textureInfo:BatchTextureInfo, blendMode:BlendMode, material:Material, materialScale:Float, useCanonicalQuadIndices:Bool, context:RenderContext):Void
	{
		var resolvedTextureInfo = textureInfo != null ? textureInfo : BatchTextureInfo.single(null);
		currentMaterial = material != null ? material : createBatchMaterialForTextureInfo(resolvedTextureInfo, null);
		batchIsTextured = resolvedTextureInfo.hasTexture();
		batchUsesSamplingData = resolvedTextureInfo.mode == TextureBatchMode.SINGLE && supportsSourceSampling(currentMaterial, context);
		currentBlendMode = blendMode;
		currentBatchMode = resolvedTextureInfo.mode;
		currentMaterialScale = materialScale;
		currentTexture = resolvedTextureInfo.mode == TextureBatchMode.SINGLE ? resolvedTextureInfo.texture : null;
		currentTextures.resize(0);
		currentSamplers.resize(0);
		currentArrayFamily = null;
		currentArrayFamilies.resize(0);
		currentVertexFormat = currentMaterial != null ? currentMaterial.getVertexFormat() : VertexDataFormat.STANDARD;

		switch (resolvedTextureInfo.mode)
		{
			case TextureBatchMode.MULTI_SAMPLER:
				if (resolvedTextureInfo.textures != null)
				{
					for (texture in resolvedTextureInfo.textures)
					{
						if (texture != null) ensureTextureSlot(texture);
					}
				}

			case TextureBatchMode.TEXTURE_ARRAY:
				currentArrayFamily = resolvedTextureInfo.arrayFamily;

			case TextureBatchMode.MULTI_ARRAY_SAMPLER:
				if (resolvedTextureInfo.arrayFamilies != null)
				{
					for (index in 0...resolvedTextureInfo.arrayFamilies.length)
					{
						var family = resolvedTextureInfo.arrayFamilies[index];
						var representative = resolvedTextureInfo.textures != null && index < resolvedTextureInfo.textures.length ? resolvedTextureInfo.textures[index] : null;
						ensureArrayFamilySlot(family, representative);
					}
				}

			default:
		}

		batchUsesCanonicalQuadIndices = useCanonicalQuadIndices;
		telemetryBeginBufferedBatch("raw_batch", false);
	}

	private inline function hasCompatibleMaterialScale(mesh:Mesh, transform:Matrix, projection:Projection3D):Bool
	{
		var material = mesh != null ? mesh.material : null;
		if (material == null || !material.requiresMatchingBatchRenderScale()) return true;
		return Math.abs(resolveMaterialScale(mesh, transform, projection) - currentMaterialScale) <= 0.0001;
	}

	private inline function hasCompatiblePendingScale(mesh:Mesh, transform:Matrix, projection:Projection3D):Bool
	{
		var material = mesh != null ? mesh.material : null;
		if (material == null || !material.requiresMatchingBatchRenderScale()) return true;
		return Math.abs(resolveMaterialScale(mesh, transform, projection) - pendingSingleScale) <= 0.0001;
	}

	private function findTextureSlot(texture:Texture):Int
	{
		for (index in 0...currentTextures.length)
		{
			if (haveSameTextureSource(currentTextures[index], texture))
			{
				return index;
			}
		}

		return -1;
	}

	private inline function ensureTextureSlot(texture:Texture):Int
	{
		var existing = findTextureSlot(texture);
		return existing >= 0 ? existing : addTextureSlot(texture, joiningSampler);
	}

	private inline function addTextureSlot(texture:Texture, sampler:SamplerState):Int
	{
		currentSamplers.push(sampler);
		return currentTextures.push(texture) - 1;
	}

	private function writeTextureSelectorsFromInfo(textureInfo:BatchTextureInfo, targetVertexID:Int, vertexCount:Int):Void
	{
		var resolvedTextureInfo = textureInfo != null ? textureInfo : BatchTextureInfo.single(null);

		switch (currentBatchMode)
		{
			case TextureBatchMode.MULTI_SAMPLER:
				switch (resolvedTextureInfo.mode)
				{
					case TextureBatchMode.SINGLE:
						var slot = ensureTextureSlot(resolvedTextureInfo.texture);
						writeSelectorRange(targetVertexID, vertexCount, slot);

					case TextureBatchMode.MULTI_SAMPLER:
						copyMultiSamplerSelectors(resolvedTextureInfo, targetVertexID, vertexCount);

					default:
						writeSelectorRange(targetVertexID, vertexCount, 0.0);
				}

			case TextureBatchMode.TEXTURE_ARRAY:
				switch (resolvedTextureInfo.mode)
				{
					case TextureBatchMode.SINGLE:
						var layer = resolvedTextureInfo.texture != null && resolvedTextureInfo.texture.data != null
							? resolvedTextureInfo.texture.data.arrayFamilyLayer
							: -1;
						writeSelectorRange(targetVertexID, vertexCount, layer >= 0 ? layer : 0.0);

					case TextureBatchMode.TEXTURE_ARRAY:
						copySelectorRange(resolvedTextureInfo.selectorData, resolvedTextureInfo.selectorCount, targetVertexID, vertexCount);

					default:
						writeSelectorRange(targetVertexID, vertexCount, 0.0);
				}

			case TextureBatchMode.MULTI_ARRAY_SAMPLER:
				switch (resolvedTextureInfo.mode)
				{
					case TextureBatchMode.SINGLE:
						var family = resolveTextureArrayFamily(resolvedTextureInfo.texture);
						var slot = ensureArrayFamilySlot(family, resolvedTextureInfo.texture);
						var layer = resolveTextureArrayLayer(resolvedTextureInfo.texture);
						writeSelectorRange(targetVertexID, vertexCount, slot >= 0 ? slot : 0.0);
						writeSecondarySelectorRange(targetVertexID, vertexCount, layer >= 0 ? layer : 0.0);

					case TextureBatchMode.TEXTURE_ARRAY:
						var arraySlot = ensureArrayFamilySlot(resolvedTextureInfo.arrayFamily, null);
						writeSelectorRange(targetVertexID, vertexCount, arraySlot >= 0 ? arraySlot : 0.0);
						copySecondarySelectorRange(resolvedTextureInfo.selectorData, resolvedTextureInfo.selectorCount, targetVertexID, vertexCount);

					case TextureBatchMode.MULTI_ARRAY_SAMPLER:
						copyMultiArraySamplerSelectors(resolvedTextureInfo, targetVertexID, vertexCount);

					default:
						writeSelectorRange(targetVertexID, vertexCount, 0.0);
						writeSecondarySelectorRange(targetVertexID, vertexCount, 0.0);
				}

			default:
		}
	}

	private function writeTextureSelectors(mesh:Mesh, targetVertexID:Int, context:RenderContext):Void
	{
		var texture = resolveMeshTexture(mesh, context);
		switch (currentBatchMode)
		{
			case TextureBatchMode.MULTI_SAMPLER:
				var slot = ensureTextureSlot(texture);
				writeSelectorRange(targetVertexID, mesh.numVertices, slot);

			case TextureBatchMode.TEXTURE_ARRAY:
				var layer = resolveTextureArrayLayer(texture);
				writeSelectorRange(targetVertexID, mesh.numVertices, layer >= 0 ? layer : 0.0);

			case TextureBatchMode.MULTI_ARRAY_SAMPLER:
				var family = resolveTextureArrayFamily(texture);
				var slot = ensureArrayFamilySlot(family, texture);
				var hybridLayer = resolveTextureArrayLayer(texture);
				writeSelectorRange(targetVertexID, mesh.numVertices, slot >= 0 ? slot : 0.0);
				writeSecondarySelectorRange(targetVertexID, mesh.numVertices, hybridLayer >= 0 ? hybridLayer : 0.0);

			default:
		}
	}

	private function writeTextureSelectorsForTexture(texture:Texture, targetVertexID:Int):Void
	{
		switch (currentBatchMode)
		{
			case TextureBatchMode.MULTI_SAMPLER:
				var slot = ensureTextureSlot(texture);
				writeSelectorRange(targetVertexID, 4, slot);

			case TextureBatchMode.TEXTURE_ARRAY:
				var layer = texture != null && texture.data != null ? texture.data.arrayFamilyLayer : -1;
				writeSelectorRange(targetVertexID, 4, layer >= 0 ? layer : 0.0);

			case TextureBatchMode.MULTI_ARRAY_SAMPLER:
				var family = resolveTextureArrayFamily(texture);
				var slot = ensureArrayFamilySlot(family, texture);
				var hybridLayer = resolveTextureArrayLayer(texture);
				writeSelectorRange(targetVertexID, 4, slot >= 0 ? slot : 0.0);
				writeSecondarySelectorRange(targetVertexID, 4, hybridLayer >= 0 ? hybridLayer : 0.0);

			default:
		}
	}

	private inline function writeSelectorRange(startVertex:Int, vertexCount:Int, value:Float):Void
	{
		if (vertexCount == 0) return;
		var selectors = new FloatPointer(batchSelectorData);
		var end = startVertex + vertexCount;
		for (vertexID in startVertex...end)
		{
			selectors[vertexID] = value;
		}
	}

	private inline function writeSecondarySelectorRange(startVertex:Int, vertexCount:Int, value:Float):Void
	{
		if (vertexCount == 0) return;
		var selectors = new FloatPointer(batchSecondarySelectorData);
		var end = startVertex + vertexCount;
		for (vertexID in startVertex...end)
		{
			selectors[vertexID] = value;
		}
	}

	private inline function copySelectorRange(source:Float32Array, sourceCount:Int, targetVertexID:Int, vertexCount:Int):Void
	{
		if (source == null || sourceCount < vertexCount)
		{
			writeSelectorRange(targetVertexID, vertexCount, 0.0);
			return;
		}

		if (vertexCount == 0) return;
		var from = new FloatPointer(source), to = new FloatPointer(batchSelectorData);
		for (vertexID in 0...vertexCount)
		{
			to[targetVertexID + vertexID] = from[vertexID];
		}
	}

	private inline function copySecondarySelectorRange(source:Float32Array, sourceCount:Int, targetVertexID:Int, vertexCount:Int):Void
	{
		if (source == null || sourceCount < vertexCount)
		{
			writeSecondarySelectorRange(targetVertexID, vertexCount, 0.0);
			return;
		}

		if (vertexCount == 0) return;
		var from = new FloatPointer(source), to = new FloatPointer(batchSecondarySelectorData);
		for (vertexID in 0...vertexCount)
		{
			to[targetVertexID + vertexID] = from[vertexID];
		}
	}

	private function copyMultiSamplerSelectors(textureInfo:BatchTextureInfo, targetVertexID:Int, vertexCount:Int):Void
	{
		var textures = textureInfo != null ? textureInfo.textures : null;
		var selectors = textureInfo != null ? textureInfo.selectorData : null;
		var selectorCount = textureInfo != null ? textureInfo.selectorCount : 0;
		if (textures == null || textures.length == 0 || selectors == null || selectorCount < vertexCount)
		{
			writeSelectorRange(targetVertexID, vertexCount, 0.0);
			return;
		}

		for (vertexID in 0...vertexCount)
		{
			var incomingSlot = Std.int(selectors[vertexID]);
			var incomingTexture = incomingSlot >= 0 && incomingSlot < textures.length ? textures[incomingSlot] : null;
			var resolvedSlot = ensureTextureSlot(incomingTexture);
			batchSelectorData[targetVertexID + vertexID] = resolvedSlot >= 0 ? resolvedSlot : 0.0;
		}
	}

	private function copyMultiArraySamplerSelectors(textureInfo:BatchTextureInfo, targetVertexID:Int, vertexCount:Int):Void
	{
		var families = textureInfo != null ? textureInfo.arrayFamilies : null;
		var representatives = textureInfo != null ? textureInfo.textures : null;
		var slotSelectors = textureInfo != null ? textureInfo.selectorData : null;
		var slotSelectorCount = textureInfo != null ? textureInfo.selectorCount : 0;
		var layerSelectors = textureInfo != null ? textureInfo.secondarySelectorData : null;
		var layerSelectorCount = textureInfo != null ? textureInfo.secondarySelectorCount : 0;
		if (families == null || families.length == 0 || slotSelectors == null || slotSelectorCount < vertexCount)
		{
			writeSelectorRange(targetVertexID, vertexCount, 0.0);
			writeSecondarySelectorRange(targetVertexID, vertexCount, 0.0);
			return;
		}

		for (vertexID in 0...vertexCount)
		{
			var incomingSlot = Std.int(slotSelectors[vertexID]);
			var family = incomingSlot >= 0 && incomingSlot < families.length ? families[incomingSlot] : null;
			var representative = representatives != null && incomingSlot >= 0 && incomingSlot < representatives.length ? representatives[incomingSlot] : null;
			var resolvedSlot = ensureArrayFamilySlot(family, representative);
			batchSelectorData[targetVertexID + vertexID] = resolvedSlot >= 0 ? resolvedSlot : 0.0;
			batchSecondarySelectorData[targetVertexID + vertexID] = layerSelectors != null && layerSelectorCount > vertexID ? layerSelectors[vertexID] : 0.0;
		}
	}

	private function copyRawVertexData(source:Float32Array, vertexCount:Int, targetVertexID:Int, stride:Int):Void
	{
		var sourceFloats = vertexCount * stride;
		var targetOffset = targetVertexID * stride;
		if (sourceFloats == 0) return;
		var from = new FloatPointer(source), to = new FloatPointer(batchVertices);
		for (index in 0...sourceFloats)
		{
			to[targetOffset + index] = from[index];
		}
	}

	private function copyRawIndexData(source:UInt16Array, indexCount:Int, targetIndexID:Int, vertexOffset:Int):Void
	{
		if (indexCount == 0) return;
		var from = new IndexPointer(source), to = new IndexPointer(batchIndices);
		for (index in 0...indexCount)
		{
			to[targetIndexID + index] = from[index] + vertexOffset;
		}
	}

	private function backfillCanonicalQuadIndices(quadCount:Int):Void
	{
		var vertexOffset = 0;
		var indexOffset = 0;

		for (_ in 0...quadCount)
		{
			writeCanonicalQuadIndices(indexOffset, vertexOffset);
			vertexOffset += VERTICES_PER_CANONICAL_QUAD;
			indexOffset += INDICES_PER_CANONICAL_QUAD;
		}
	}

	private inline function writeCanonicalQuadIndices(indexOffset:Int, vertexOffset:Int):Void
	{
		batchIndices[indexOffset] = vertexOffset;
		batchIndices[indexOffset + 1] = vertexOffset + 1;
		batchIndices[indexOffset + 2] = vertexOffset + 2;
		batchIndices[indexOffset + 3] = vertexOffset;
		batchIndices[indexOffset + 4] = vertexOffset + 2;
		batchIndices[indexOffset + 5] = vertexOffset + 3;
	}

	private function writeTexturedQuadVertices(targetVertexID:Int, texture:Texture, transform:Matrix, width:Float, height:Float, alpha:Float,
			encodeAdditiveAsNormal:Bool = false):Void
	{
		var targetOffset = targetVertexID * VertexData.ELEMENTS_PER_VERTEX;
		var effectiveAlpha = alpha < 0.0 ? 0.0 : (alpha > 1.0 ? 1.0 : alpha);
		var outputAlpha = encodeAdditiveAsNormal ? 0.0 : effectiveAlpha;
		var u1 = texture != null ? texture.u1 : 0.0;
		var v1 = texture != null ? texture.v1 : 0.0;
		var u2 = texture != null ? texture.u2 : 1.0;
		var v2 = texture != null ? texture.v2 : 1.0;

		writeTexturedQuadVertex(targetOffset, transform, 0.0, 0.0, u1, v1, effectiveAlpha, outputAlpha);
		writeTexturedQuadVertex(targetOffset + VertexData.ELEMENTS_PER_VERTEX, transform, width, 0.0, u2, v1, effectiveAlpha, outputAlpha);
		writeTexturedQuadVertex(targetOffset + VertexData.ELEMENTS_PER_VERTEX * 2, transform, width, height, u2, v2, effectiveAlpha, outputAlpha);
		writeTexturedQuadVertex(targetOffset + VertexData.ELEMENTS_PER_VERTEX * 3, transform, 0.0, height, u1, v2, effectiveAlpha, outputAlpha);
	}

	private function writeProjectedTexturedQuadVertices(targetVertexID:Int, texture:Texture, transform:Matrix, projection:Projection3D, width:Float, height:Float,
			alpha:Float, encodeAdditiveAsNormal:Bool = false):Void
	{
		var targetOffset = targetVertexID * VertexData.ELEMENTS_PER_VERTEX;
		var effectiveAlpha = alpha < 0.0 ? 0.0 : (alpha > 1.0 ? 1.0 : alpha);
		var outputAlpha = encodeAdditiveAsNormal ? 0.0 : effectiveAlpha;
		var u1 = texture != null ? texture.u1 : 0.0;
		var v1 = texture != null ? texture.v1 : 0.0;
		var u2 = texture != null ? texture.u2 : 1.0;
		var v2 = texture != null ? texture.v2 : 1.0;

		writeProjectedTexturedQuadVertex(targetOffset, transform, projection, 0.0, 0.0, u1, v1, effectiveAlpha, outputAlpha);
		writeProjectedTexturedQuadVertex(targetOffset + VertexData.ELEMENTS_PER_VERTEX, transform, projection, width, 0.0, u2, v1, effectiveAlpha,
			outputAlpha);
		writeProjectedTexturedQuadVertex(targetOffset + VertexData.ELEMENTS_PER_VERTEX * 2, transform, projection, width, height, u2, v2, effectiveAlpha,
			outputAlpha);
		writeProjectedTexturedQuadVertex(targetOffset + VertexData.ELEMENTS_PER_VERTEX * 3, transform, projection, 0.0, height, u1, v2, effectiveAlpha,
			outputAlpha);
	}

	private inline function writeTexturedQuadVertex(offset:Int, transform:Matrix, x:Float, y:Float, u:Float, v:Float, alpha:Float, outputAlpha:Float):Void
	{
		batchVertices[offset] = transform.a * x + transform.c * y + transform.tx;
		batchVertices[offset + 1] = transform.b * x + transform.d * y + transform.ty;
		batchVertices[offset + 2] = u;
		batchVertices[offset + 3] = v;
		batchVertices[offset + 4] = alpha;
		batchVertices[offset + 5] = alpha;
		batchVertices[offset + 6] = alpha;
		batchVertices[offset + 7] = outputAlpha;
	}

	private inline function writeProjectedTexturedQuadVertex(offset:Int, transform:Matrix, projection:Projection3D, x:Float, y:Float, u:Float, v:Float,
			alpha:Float, outputAlpha:Float):Void
	{
		projection.writeProjectedPosition(batchVertices, offset, transform, x, y);
		batchVertices[offset + 2] = u;
		batchVertices[offset + 3] = v;
		batchVertices[offset + 4] = alpha;
		batchVertices[offset + 5] = alpha;
		batchVertices[offset + 6] = alpha;
		batchVertices[offset + 7] = outputAlpha;
	}

	/** What a quad or mesh is drawn from. A plain color is a white pixel, so that it can be drawn along with what has a picture. */
	private static function resolveDrawnTexture(texture:Texture, material:Material, context:RenderContext):Texture {
		return texture == null ? plainTexture(material) : resolvePlacedTexture(texture, material, context);
	}
	private static inline function plainTexture(material:Material):Texture return material != null && material.supportsSingleFastPath() ? Texture.sharedWhitePixel() : null;
	/** Packed placement is a submission concern, never a mutation of retained CPU geometry. */
	private static function resolvePlacedTexture(texture:Texture, material:Material, context:RenderContext):Texture {
		if (texture == null || texture.data == null || material == null
			|| material.samplerState.repeat || texture.data.multiBatchPriority != 0) return texture;
		var placement=texture.data.placement;
		if (placement==null || !placement.valid) return texture;
		if (material.hasExactMaterialClass(Material)) return placement.backing;
		if (material.hasExactMaterialClass(SDFMaterial))
		{
			var sdf:SDFMaterial = cast material;
			// Fill/outline/glow sample only the submitted UV. Their distance thresholds
			// and render-scale contract are independent of the backing page dimensions.
			// Shadows require source texel metrics and edge clamping for both samples.
			// Unsupported contexts retain the original source or a matching identity alias.
			if (sdf.mode != SDFMaterial.MODE_SHADOW
				|| supportsSourceSampling(material, context)
				|| (placement.identityUV && texture.scale == placement.backing.scale))
				return placement.backing;
		}
		return texture;
	}
	private static function uvsInSourceBounds(vertices:Float32Array, count:Int, format:VertexDataFormat):Bool {
		var uv=format.getAttribute(VertexDataFormat.ATTRIBUTE_TEX_COORDS);
		if (uv == null || uv.size < 2) return false;
		if (count == 0) return true;
		var offset=uv.offset;
		var vertices=new FloatPointer(vertices);
		for (_ in 0...count) {
			var u=vertices[offset], v=vertices[offset+1];
			if (!(u>=0 && u<=1 && v>=0 && v<=1)) return false;
			offset+=format.stride;
		}
		return true;
	}
	private static function resolveMeshTexture(mesh:Mesh, context:RenderContext):Texture {
		var source=mesh.material != null ? mesh.material.texture : null;
		var resolved=resolveDrawnTexture(source, mesh.material, context);
		if (source == null) return resolved;
		return resolved != source && !uvsInSourceBounds(mesh.vertexData.rawData,mesh.numVertices,mesh.vertexData.format) ? source : resolved;
	}
	private function applyPlacementUVs(source:Texture, resolved:Texture, first:Int, count:Int, format:VertexDataFormat):Void {
		if (batchUsesSamplingData) writeSamplingData(source, resolved, first, count);
		if (source == null || source == resolved) return;
		var placement=source.data.placement, offset=first*format.stride+format.requireAttribute(VertexDataFormat.ATTRIBUTE_TEX_COORDS).offset;
		for (_ in 0...count) {
			batchVertices[offset]=placement.offsetU+batchVertices[offset]*placement.scaleU;
			batchVertices[offset+1]=placement.offsetV+batchVertices[offset+1]*placement.scaleV;
			offset+=format.stride;
		}
	}
	private static function supportsSourceSampling(material:Material, context:RenderContext):Bool {
		return material != null && material.hasExactMaterialClass(SDFMaterial)
			&& (cast material:SDFMaterial).mode == SDFMaterial.MODE_SHADOW && !material.samplerState.repeat
			&& Std.isOfType(context, ITextureSamplingContext)
			&& (cast context:ITextureSamplingContext).supportsTextureSamplingData();
	}
	private function writeSamplingData(source:Texture, resolved:Texture, first:Int, count:Int):Void {
		var required = (first + count) * 6;
		if (batchSamplingData == null || batchSamplingData.length < required) {
			var capacity = batchSamplingData != null ? batchSamplingData.length : 24;
			while (capacity < required) capacity *= 2;
			var grown = new Float32Array(capacity);
			if (batchSamplingData != null) for (i in 0...first*6) grown[i] = batchSamplingData[i];
			batchSamplingData = grown;
		}
		if (source == null || source.data == null) return;
		var placement = source != resolved ? source.data.placement : null;
		var su = placement != null ? placement.scaleU : 1.0, sv = placement != null ? placement.scaleV : 1.0;
		var ou = placement != null ? placement.offsetU : 0.0, ov = placement != null ? placement.offsetV : 0.0;
		var du = su / source.nativeWidth, dv = sv / source.nativeHeight;
		var offset = first * 6;
		for (_ in 0...count) {
			batchSamplingData[offset++] = ou + du * .5;
			batchSamplingData[offset++] = ov + dv * .5;
			batchSamplingData[offset++] = ou + su - du * .5;
			batchSamplingData[offset++] = ov + sv - dv * .5;
			batchSamplingData[offset++] = du * source.scale;
			batchSamplingData[offset++] = dv * source.scale;
		}
	}
	private function clearBatchVertexAlpha(targetVertexID:Int, vertexCount:Int, format:VertexDataFormat):Void
	{
		if (vertexCount <= 0) return;
		var resolvedFormat = format != null ? format : VertexDataFormat.STANDARD;
		var color = resolvedFormat.requireAttribute(VertexDataFormat.ATTRIBUTE_COLOR);
		if (color.size < 4) return;
		var stride = resolvedFormat.stride;
		var offset = targetVertexID * stride + color.offset + 3;
		var out = new FloatPointer(batchVertices);
		for (_ in 0...vertexCount)
		{
			out[offset] = 0.0;
			offset += stride;
		}
	}

	private static inline function hasRenderableTexture(texture:Texture):Bool
	{
		if (texture == null) return true;
		return texture.data != null && !texture.data.disposed;
	}

	private inline function getMultiBatchPriority(texture:Texture):Int
	{
		return texture != null && texture.data != null ? texture.data.multiBatchPriority : 0;
	}

	private inline function sharesTextureArrayFamily(left:Texture, right:Texture):Bool
	{
		var leftFamily = left != null && left.data != null ? left.data.arrayFamily : null;
		return leftFamily != null
			&& right != null
			&& right.data != null
			&& right.data.arrayFamily == leftFamily;
	}

	// Mainstream priority hint: keep different priority bands from auto-mixing unless they are
	// already part of the same texture-array family.
	private inline function shouldSplitForMultiBatchPriority(currentTexture:Texture, incomingTexture:Texture):Bool
	{
		if (currentTexture == null || incomingTexture == null) return false;
		var currentPriority = getMultiBatchPriority(currentTexture);
		var incomingPriority = getMultiBatchPriority(incomingTexture);
		if (currentPriority == incomingPriority) return false;
		if (currentPriority <= 0 && incomingPriority <= 0) return false;
		return !sharesTextureArrayFamily(currentTexture, incomingTexture);
	}

	private inline function shouldSplitCurrentMultiSamplerBatchForPriority(incomingTexture:Texture):Bool
	{
		if (incomingTexture == null) return false;
		if (findTextureSlot(incomingTexture) >= 0) return false;
		return shouldSplitForMultiBatchPriority(currentTexture, incomingTexture);
	}
}
