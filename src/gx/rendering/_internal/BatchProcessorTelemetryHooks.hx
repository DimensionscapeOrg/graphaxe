package gx.rendering._internal;

import gx.display.BlendMode;
import gx.display.Mesh;
import gx.rendering.BatchTextureInfo;
import gx.rendering.Material;
import gx.rendering.TextureBatchMode;
import gx.rendering._internal.RenderBatchSourceTelemetry;
import gx.rendering._internal.RenderBatchTextureTelemetry;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;

@:dox(hide)
#if telemetry
class BatchProcessorTelemetryHooks
{
	private var pendingSingleTelemetrySource:RenderBatchSourceTelemetry;
	private var telemetryBatchKind:String;
	private var telemetryBatchProjected:Bool = false;
	private var telemetryBatchSourceItems:Array<RenderBatchSourceTelemetry>;
	private var telemetryBatchSources:Map<String, RenderBatchSourceTelemetry>;
	private var telemetryBatchSplitReason:String;
	private var telemetryCapture:gx.rendering.RenderTelemetryCapture;
	private var telemetryParticleSourceItems:Array<RenderBatchSourceTelemetry>;
	private var telemetryParticleSources:Map<String, RenderBatchSourceTelemetry>;
	private var telemetryParticleSplitReason:String;

	public function new()
	{
		resetState();
	}

	public inline function beginCapture(capture:gx.rendering.RenderTelemetryCapture):Void
	{
		telemetryCapture = capture;
		resetState();
	}

	public inline function endCapture():Void
	{
		resetState();
		telemetryCapture = null;
	}

	public inline function resetState():Void
	{
		telemetryBatchKind = null;
		telemetryBatchProjected = false;
		telemetryBatchSources = null;
		telemetryBatchSourceItems = [];
		telemetryBatchSplitReason = null;
		telemetryParticleSources = null;
		telemetryParticleSourceItems = [];
		telemetryParticleSplitReason = null;
		pendingSingleTelemetrySource = null;
	}

	public inline function capturePendingSingleSource():Void
	{
		pendingSingleTelemetrySource = telemetryCapture != null ? telemetryCapture.snapshotCurrentSource() : null;
	}

	public inline function clearPendingSingleSource():Void
	{
		pendingSingleTelemetrySource = null;
	}

	public inline function beginBufferedBatch(kind:String, projected:Bool):Void
	{
		if (telemetryCapture == null) return;
		telemetryBatchKind = kind;
		telemetryBatchProjected = projected;
		telemetryBatchSources = telemetryCapture.createContributionMap();
		telemetryBatchSourceItems = [];
		telemetryBatchSplitReason = null;
	}

	public inline function noteBufferedSplit(reason:String):Void
	{
		if (telemetryCapture == null || reason == null) return;
		telemetryBatchSplitReason = reason;
	}

	public inline function setBufferedBatchProjected(value:Bool):Void
	{
		if (telemetryCapture == null || !value) return;
		telemetryBatchProjected = true;
	}

	public inline function noteBatchContribution(quads:Int, vertices:Int, indices:Int):Void
	{
		if (telemetryCapture == null) return;
		if (telemetryBatchSources == null) beginBufferedBatch("mesh_batch", false);
		telemetryCapture.addContribution(telemetryBatchSources, telemetryBatchSourceItems, quads, vertices, indices);
	}

	public inline function commitBufferedBatch(currentBatchMode:TextureBatchMode, currentBlendMode:BlendMode, batchQuadCount:Int, batchVertexCount:Int,
			batchIndexCount:Int, currentMaterial:Material, currentArrayFamily:TextureArrayFamily, currentTexture:Texture, currentTextures:Array<Texture>,
			textureSlotCapacity:Int):Void
	{
		if (telemetryCapture != null && telemetryBatchKind != null)
		{
			telemetryCapture.commitBufferedGroup(telemetryBatchKind, currentBatchMode, currentBlendMode, batchQuadCount, batchVertexCount, batchIndexCount,
				telemetryBatchProjected, gx.rendering.RenderTelemetryCapture.describeMaterial(currentMaterial),
				resolveTextureSlotCount(currentBatchMode, currentTexture, currentTextures, currentArrayFamily), textureSlotCapacity, telemetryBatchSplitReason,
				resolveCurrentTextureItems(currentBatchMode, currentArrayFamily, currentTexture, currentTextures), telemetryBatchSourceItems);
		}
		telemetryBatchKind = null;
		telemetryBatchProjected = false;
		telemetryBatchSources = null;
		telemetryBatchSourceItems = [];
		telemetryBatchSplitReason = null;
	}

	public inline function beginParticleBatch():Void
	{
		if (telemetryCapture == null) return;
		telemetryParticleSources = telemetryCapture.createContributionMap();
		telemetryParticleSourceItems = [];
		telemetryParticleSplitReason = null;
	}

	public inline function noteParticleSplit(reason:String):Void
	{
		if (telemetryCapture == null || reason == null) return;
		telemetryParticleSplitReason = reason;
	}

	public inline function noteParticleContribution(count:Int):Void
	{
		if (telemetryCapture == null) return;
		if (telemetryParticleSources == null) beginParticleBatch();
		telemetryCapture.addContribution(telemetryParticleSources, telemetryParticleSourceItems, count, count * 4, count * 6);
	}

	public inline function commitParticleBatch(currentParticleBatchMode:TextureBatchMode, currentParticleBlendMode:BlendMode, particleInstanceCount:Int,
			currentParticleMaterial:Material, currentParticleArrayFamily:TextureArrayFamily, currentParticleTexture:Texture,
			currentParticleTextures:Array<Texture>, textureSlotCapacity:Int):Void
	{
		if (telemetryCapture != null && telemetryParticleSources != null)
		{
			telemetryCapture.commitBufferedGroup("particle_batch", currentParticleBatchMode, currentParticleBlendMode, particleInstanceCount,
				particleInstanceCount * 4, particleInstanceCount * 6, false, gx.rendering.RenderTelemetryCapture.describeMaterial(currentParticleMaterial),
				resolveTextureSlotCount(currentParticleBatchMode, currentParticleTexture, currentParticleTextures, currentParticleArrayFamily), textureSlotCapacity,
				telemetryParticleSplitReason,
				resolveParticleTextureItems(currentParticleBatchMode, currentParticleArrayFamily, currentParticleTexture, currentParticleTextures),
				telemetryParticleSourceItems);
		}
		telemetryParticleSources = null;
		telemetryParticleSourceItems = [];
		telemetryParticleSplitReason = null;
	}

	public inline function notePendingSingleContribution(mesh:Mesh):Void
	{
		if (telemetryCapture == null || mesh == null) return;
		if (telemetryBatchSources == null) beginBufferedBatch("mesh_batch", false);
		telemetryCapture.addContributionFromSource(telemetryBatchSources, telemetryBatchSourceItems, pendingSingleTelemetrySource, mesh.getQuadCountEstimate(),
			mesh.numVertices, mesh.numIndices);
	}

	public inline function recordPendingSingleFastDraw(pendingSingleMesh:Mesh, reason:String):Void
	{
		if (telemetryCapture == null || pendingSingleMesh == null) return;
		telemetryCapture.recordDirectGroup("fast_quad", "SINGLE", pendingSingleMesh.__getRenderBlendMode(), pendingSingleMesh.getQuadCountEstimate(),
			pendingSingleMesh.numVertices, pendingSingleMesh.numIndices, false,
			gx.rendering.RenderTelemetryCapture.describeMaterial(pendingSingleMesh.material), 1, 1, reason,
			resolveTextureItemsFromSingle(pendingSingleMesh.material != null ? pendingSingleMesh.material.texture : null), "fast quad mesh",
			pendingSingleTelemetrySource);
	}

	/** Lists a draw that something made by itself. */
	public function recordDirectDraw(reason:String, blendMode:BlendMode, quads:Int, vertices:Int, indices:Int, textureInfo:BatchTextureInfo):Void
	{
		if (telemetryCapture == null) return;
		var items = textureInfo == null ? [] : textureInfo.arrayFamily != null ? resolveTextureItemsFromArrayFamily(textureInfo.arrayFamily)
			: textureInfo.textures != null ? resolveTextureItemsFromMany(textureInfo.textures) : resolveTextureItemsFromSingle(textureInfo.texture);
		telemetryCapture.recordDirectGroup(reason, "DIRECT", blendMode, quads, vertices, indices, false, "none", items.length, items.length, reason, items, null,
			telemetryCapture.snapshotCurrentSource());
	}

	private static inline function resolveTextureSlotCount(batchMode:TextureBatchMode, currentTexture:Texture, currentTextures:Array<Texture>,
			currentArrayFamily:TextureArrayFamily):Int
	{
		return switch (batchMode)
		{
			case TextureBatchMode.MULTI_SAMPLER:
				currentTextures != null ? currentTextures.length : 0;
			case TextureBatchMode.MULTI_ARRAY_SAMPLER:
				currentTextures != null ? currentTextures.length : 0;
			case TextureBatchMode.TEXTURE_ARRAY:
				currentArrayFamily != null ? 1 : 0;
			default:
				currentTexture != null ? 1 : 0;
		}
	}

	private static inline function resolveCurrentTextureItems(currentBatchMode:TextureBatchMode, currentArrayFamily:TextureArrayFamily, currentTexture:Texture,
			currentTextures:Array<Texture>):Array<RenderBatchTextureTelemetry>
	{
		return switch (currentBatchMode)
		{
			case TextureBatchMode.MULTI_SAMPLER:
				resolveTextureItemsFromMany(currentTextures);
			case TextureBatchMode.MULTI_ARRAY_SAMPLER:
				resolveTextureItemsFromMany(currentTextures);
			case TextureBatchMode.TEXTURE_ARRAY:
				resolveTextureItemsFromArrayFamily(currentArrayFamily);
			default:
				resolveTextureItemsFromSingle(currentTexture);
		}
	}

	private static inline function resolveParticleTextureItems(currentParticleBatchMode:TextureBatchMode, currentParticleArrayFamily:TextureArrayFamily,
			currentParticleTexture:Texture, currentParticleTextures:Array<Texture>):Array<RenderBatchTextureTelemetry>
	{
		return switch (currentParticleBatchMode)
		{
			case TextureBatchMode.MULTI_SAMPLER:
				resolveTextureItemsFromMany(currentParticleTextures);
			case TextureBatchMode.TEXTURE_ARRAY:
				resolveTextureItemsFromArrayFamily(currentParticleArrayFamily);
			default:
				resolveTextureItemsFromSingle(currentParticleTexture);
		}
	}

	private static inline function resolveTextureItemsFromSingle(texture:Texture):Array<RenderBatchTextureTelemetry>
	{
		var info = gx.rendering.RenderTelemetryCapture.captureTexture(texture);
		return info != null ? [info] : [];
	}

	private static function resolveTextureItemsFromMany(textures:Array<Texture>):Array<RenderBatchTextureTelemetry>
	{
		var items:Array<RenderBatchTextureTelemetry> = [];
		if (textures == null) return items;
		for (texture in textures)
		{
			var info = gx.rendering.RenderTelemetryCapture.captureTexture(texture);
			if (info != null) items.push(info);
		}
		return items;
	}

	private static inline function resolveTextureItemsFromArrayFamily(family:TextureArrayFamily):Array<RenderBatchTextureTelemetry>
	{
		var info = gx.rendering.RenderTelemetryCapture.captureArrayFamily(family);
		return info != null ? [info] : [];
	}
}
#else
class BatchProcessorTelemetryHooks
{
	public function new() {}

	public inline function resetState():Void {}
	public inline function capturePendingSingleSource():Void {}
	public inline function clearPendingSingleSource():Void {}
	public inline function beginBufferedBatch(kind:String, projected:Bool):Void {}
	public inline function noteBufferedSplit(reason:String):Void {}
	public inline function setBufferedBatchProjected(value:Bool):Void {}
	public inline function noteBatchContribution(quads:Int, vertices:Int, indices:Int):Void {}
	public inline function commitBufferedBatch(currentBatchMode:TextureBatchMode, currentBlendMode:BlendMode, batchQuadCount:Int, batchVertexCount:Int,
			batchIndexCount:Int, currentMaterial:Material, currentArrayFamily:TextureArrayFamily, currentTexture:Texture, currentTextures:Array<Texture>,
			textureSlotCapacity:Int):Void {}
	public inline function beginParticleBatch():Void {}
	public inline function noteParticleSplit(reason:String):Void {}
	public inline function noteParticleContribution(count:Int):Void {}
	public inline function commitParticleBatch(currentParticleBatchMode:TextureBatchMode, currentParticleBlendMode:BlendMode, particleInstanceCount:Int,
			currentParticleMaterial:Material, currentParticleArrayFamily:TextureArrayFamily, currentParticleTexture:Texture,
			currentParticleTextures:Array<Texture>, textureSlotCapacity:Int):Void {}
	public inline function notePendingSingleContribution(mesh:Mesh):Void {}
	public inline function recordPendingSingleFastDraw(pendingSingleMesh:Mesh, reason:String):Void {}
}
#end
