package gx.display;

import gx._internal.lime.rendering.StandaloneMeshBatchHandle;
import gx.math.Matrix;
import gx.rendering.BatchProcessor;
import gx.rendering.IndexData;
import gx.rendering.Material;
import gx.rendering.Projection3D;
import gx.rendering.RenderContext;
import gx.rendering.VertexData;
import gx.rendering.VertexDataFormat;
import gx.textures.Texture;
import gx.errors.RangeError;
import gx.errors.StateError;

/**
 * Batchable mesh that merges multiple meshes into one or more render packets.
 *
 * What is added is copied, but the batch keeps to its textures: where one is moved to other storage
 * (`Texture.placementRevision`), what was added with it is drawn from there. It no longer does once {@link addMeshAt} has
 * written over a part of it or its `texture` was set by hand, until it is cleared.
 */
class MeshBatch extends Mesh
{
	/** Whether the batch can be consumed by higher-level batch processors. */
	public var batchable(get, set):Bool;
	private var activePacketCount:Int = 0;
	private var _batchable:Bool = true;
	private var canonicalQuadIndices:Bool = true;
	/** Whether its indices may have been written from outside since `canonicalQuadIndices` was last right. */
	private var indicesUnread:Bool = true;
	private var packetMeshes:Array<Mesh> = [];
	private var packetPresentationDirty:Bool = false;
	/** What its vertices were added with, in order: only `activeTextureRuns` of them, and none if none of it can be moved. */
	private var textureRuns:Array<MeshBatchTextureRun> = [];
	private var activeTextureRuns:Int = 0;
	/** `Texture.__moves` as the textures were last followed. */
	private var seenTextureMoves:Int = 0;
	/** What a vertex was added with is not known any more. */
	private var overwritten:Bool = false;
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	private var _standaloneHandle:StandaloneMeshBatchHandle;

	/**
	 * Creates an empty mesh batch.
	 *
	 * @param material Optional base material for the batch.
	 */
	public function new(?material:Material)
	{
		var resolvedMaterial = material != null ? material : new Material();
		super(new VertexData(0, resolvedMaterial.getVertexFormat()), new IndexData(), resolvedMaterial);
		_meshKind = Mesh.KIND_BATCH;
	}

	/** Disposes packet meshes and clears standalone renderer state. */
	public override function dispose():Void
	{
		for (packet in packetMeshes)
		{
			if (packet != null) packet.dispose();
		}
		packetMeshes.resize(0);
		activePacketCount = 0;
		textureRuns.resize(0);
		activeTextureRuns = 0;

		if (_standaloneHandle != null)
		{
			_standaloneHandle.dispose();
			_standaloneHandle = null;
		}

		super.dispose();
	}

	private inline function get_batchable():Bool
	{
		return _batchable;
	}

	private function set_batchable(value:Bool):Bool
	{
		if (_batchable == value) return value;
		_batchable = value;
		setMaterialChanged();
		return value;
	}

	/**
	 * Adds a mesh to the end of the batch.
	 *
	 * @param mesh Mesh to append.
	 * @param transform Optional transform applied while copying vertices.
	 * @param alpha Additional alpha multiplier applied while copying vertices.
	 * @return `true` when the mesh was added.
	 */
	public function addMesh(mesh:Mesh, ?transform:Matrix, alpha:Float = 1.0):Bool
	{
		// Its UVs are copied now: a texture moved to other storage since they were built rebuilds them first
		if (mesh != null) mesh.__syncTexturePlacement();
		__followTextures();
		if (!canAddMesh(mesh)) return false;

		noteTextures(mesh);
		appendMesh(mesh, transform, alpha);
		super.__setGeometryChanged(true, true);
		return true;
	}

	/** Adds a mesh at the end: a batch with several textures a texture at a time, as each has a packet of its own. */
	private function appendMesh(mesh:Mesh, transform:Matrix, alpha:Float):Void
	{
		var batch:MeshBatch = mesh._meshKind == Mesh.KIND_BATCH ? cast mesh : null;
		if (batch != null && batch.activePacketCount > 1)
		{
			var empty = numVertices == 0;
			batch.syncPacketPresentation();
			for (index in 0...batch.activePacketCount) appendMesh(batch.packetMeshes[index], transform, alpha);
			if (empty) blendMode = batch.blendMode;
			return;
		}
		var vertexOffset = vertexData.numVertices;
		var indexOffset = indexData.numIndices;

		readIndices(vertexOffset == 0);
		if (vertexOffset == 0)
		{
			material = mesh.material.clone();
			if (!vertexData.format.matches(material.getVertexFormat()))
			{
				vertexData = new VertexData(0, material.getVertexFormat());
			}
			blendMode = mesh.blendMode;
		}
		else if (activePacketCount == 0 && !material.canBatchWith(mesh.material))
		{
			activatePacketizationFromMergedBatch();
		}

		material.copyVertexDataToTarget(mesh.vertexData, vertexData, vertexOffset, transform, alpha);
		vertexData.setNumVertices(vertexOffset + mesh.numVertices);
		indexData.setNumIndices(indexOffset + mesh.numIndices);
		mesh.material.copyIndexDataToRaw(mesh.indexData, indexData.rawData, indexOffset, vertexOffset);
		canonicalQuadIndices = canonicalQuadIndices
			&& (vertexOffset & 3) == 0
			&& (indexOffset % 6) == 0
			&& mesh.usesCanonicalQuadIndices();
		if (activePacketCount > 0)
		{
			appendPacketMesh(mesh, transform, alpha);
		}
	}

	/**
	 * Adds a mesh at explicit vertex and index offsets.
	 *
	 * @param mesh Mesh to add.
	 * @param indexID Destination index offset, or `-1` to append.
	 * @param vertexID Destination vertex offset, or `-1` to append.
	 * @param transform Optional transform applied while copying vertices.
	 * @param alpha Additional alpha multiplier applied while copying vertices.
	 * @param ignoreTransformations If `true`, ignores the supplied transform and the mesh's local transform.
	 * @return `true` when the mesh was added.
	 */
	public function addMeshAt(mesh:Mesh, indexID:Int = -1, vertexID:Int = -1, ?transform:Matrix, alpha:Float = 1.0,
			ignoreTransformations:Bool = false):Bool
	{
		if (mesh == null) return false;
		mesh.__syncTexturePlacement();
		__followTextures();
		if (!canAddMesh(mesh)) return false;

		var oldVertexCount = vertexData.numVertices;
		var oldIndexCount = indexData.numIndices;
		var targetVertexID = vertexID >= 0 ? vertexID : oldVertexCount;
		var targetIndexID = indexID >= 0 ? indexID : oldIndexCount;
		var resolvedTransform = ignoreTransformations ? null : transform;
		var appending = targetVertexID == oldVertexCount && targetIndexID == oldIndexCount;

		if (!appending && activePacketCount > 0)
		{
			return false;
		}

		if (!ignoreTransformations && resolvedTransform == null)
		{
			resolvedTransform = mesh.getLocalMatrix();
		}

		if (appending)
		{
			if (oldVertexCount + mesh.numVertices > IndexData.MAX_VERTICES) return false;
			noteTextures(mesh);
			appendMesh(mesh, resolvedTransform, alpha);
			super.__setGeometryChanged(true, true);
			return true;
		}

		if (oldVertexCount == 0)
		{
			material = mesh.material.clone();
			if (!vertexData.format.matches(material.getVertexFormat()))
			{
				vertexData = new VertexData(0, material.getVertexFormat());
			}
			blendMode = mesh.blendMode;
		}

		var requiredVertices = targetVertexID + mesh.numVertices;
		var requiredIndices = targetIndexID + mesh.numIndices;
		if (requiredVertices > IndexData.MAX_VERTICES) return false;
		overwritten = true;
		activeTextureRuns = 0;
		if (requiredVertices > vertexData.numVertices) vertexData.setNumVertices(requiredVertices);
		if (requiredIndices > indexData.numIndices) indexData.setNumIndices(requiredIndices);

		material.copyVertexDataToTarget(mesh.vertexData, vertexData, targetVertexID, resolvedTransform, alpha);
		mesh.material.copyIndexDataToRaw(mesh.indexData, indexData.rawData, targetIndexID, targetVertexID);

		canonicalQuadIndices = false;
		indicesUnread = false;
		super.__setGeometryChanged(true, true);
		return true;
	}

	/**
	 * Checks whether a mesh can be added without violating batching rules.
	 *
	 * @param mesh Mesh to test.
	 * @return `true` when the mesh can be added.
	 */
	public function canAddMesh(mesh:Mesh):Bool
	{
		if (mesh == null) return false;
		if (vertexData.numVertices == 0) return true;

		return vertexData.numVertices + mesh.numVertices <= IndexData.MAX_VERTICES
			&& blendMode == mesh.blendMode
			&& material.canShareBatchMaterialWith(mesh.material);
	}

	/** Tests a direct textured-quad append without mutating geometry or material state. */
	public function canAddTexturedQuad(quadMaterial:Material, quadBlendMode:BlendMode = BlendMode.NORMAL):Bool
	{
		if (quadMaterial == null || quadMaterial.texture == null || quadMaterial.texture.data == null || quadMaterial.texture.region == null
			|| !quadMaterial.supportsDirectQuadWriting() || !quadMaterial.getVertexFormat().isStandard()
			|| !BlendMode.isValid(quadBlendMode)) return false;
		return numVertices == 0 || (numVertices + 4 <= IndexData.MAX_VERTICES
			&& blendMode == quadBlendMode && material.canShareBatchMaterialWith(quadMaterial));
	}

	/**
	 * Appends an axis-aligned textured quad directly, without an Image or temporary vertex buffer.
	 * Texture framing/rotation and signed logical scales match an ungridded Image. Alpha is clamped
	 * like DisplayObject.alpha; RGB stays straight in CPU storage. The source material is borrowed
	 * during this call and cloned only for new batch/packet bindings. Custom copy hooks are bypassed
	 * only with supportsDirectQuadWriting opt-in. Returns false without mutation on incompatibility.
	 */
	public function addTexturedQuad(quadMaterial:Material, x:Float, y:Float, scaleX:Float = 1.0, scaleY:Float = 1.0,
			color:Int = 0xFFFFFF, alpha:Float = 1.0, quadBlendMode:BlendMode = BlendMode.NORMAL):Bool
	{
		__followTextures();
		if (!canAddTexturedQuad(quadMaterial, quadBlendMode)) return false;
		var texture = quadMaterial.texture;
		noteTexture(texture, 4, 6);
		var vertexOffset = numVertices, indexOffset = numIndices;
		readIndices(vertexOffset == 0);
		if (vertexOffset == 0) {
			material = quadMaterial.clone();
			if (!vertexData.format.isStandard()) vertexData = new VertexData();
			blendMode = quadBlendMode;
		} else if (activePacketCount == 0 && !material.canBatchWith(quadMaterial)) {
			activatePacketizationFromMergedBatch();
		}
		alpha = alpha < 0.0 ? 0.0 : alpha > 1.0 ? 1.0 : alpha;
		writeTexturedQuad(this, texture, vertexOffset, indexOffset, x, y, scaleX, scaleY, color, alpha);
		canonicalQuadIndices = canonicalQuadIndices && (vertexOffset & 3) == 0 && indexOffset % 6 == 0;
		if (activePacketCount > 0) {
			var packet = packetMeshes[activePacketCount - 1];
			if (packet.numVertices + 4 > IndexData.MAX_VERTICES || !packet.material.canBatchWith(quadMaterial)) {
				packet = acquirePacketFromMaterial(quadMaterial);
				if (activePacketCount > 1) material.texture = null;
			}
			writeTexturedQuad(packet, texture, packet.numVertices, packet.numIndices, x, y, scaleX, scaleY, color, alpha);
			packet.__setGeometryChanged(true, true);
			packetPresentationDirty = false;
		}
		super.__setGeometryChanged(true, true);
		return true;
	}

	private static function writeTexturedQuad(target:Mesh, texture:Texture, vertexOffset:Int, indexOffset:Int,
			x:Float, y:Float, scaleX:Float, scaleY:Float, color:Int, alpha:Float):Void
	{
		var vertices = target.vertexData, indices = target.indexData;
		vertices.setNumVertices(vertexOffset + 4); indices.setNumIndices(indexOffset + 6);
		var left = -texture.frameX, top = -texture.frameY;
		var right = left + texture.trimmedWidth, bottom = top + texture.trimmedHeight;
		var u1 = texture.u1, v1 = texture.v1, u2 = texture.u2, v2 = texture.v2;
		// Round local positions/RGB through Float32 storage before applying scale, matching Image.
		var raw = vertices.rawData, base = vertexOffset * VertexData.ELEMENTS_PER_VERTEX;
		raw[base] = left; raw[base + 1] = top;
		raw[base + 8] = right; raw[base + 9] = top;
		raw[base + 16] = right; raw[base + 17] = bottom;
		raw[base + 24] = left; raw[base + 25] = bottom;
		for (vertex in 0...4) {
			var offset = base + vertex * VertexData.ELEMENTS_PER_VERTEX;
			raw[offset] = scaleX * raw[offset] + x; raw[offset + 1] = scaleY * raw[offset + 1] + y;
			raw[offset + 4] = ((color >> 16) & 255) / 255.0;
			raw[offset + 5] = ((color >> 8) & 255) / 255.0;
			raw[offset + 6] = (color & 255) / 255.0; raw[offset + 7] = alpha;
		}
		if (texture.rotated) {
			raw[base + 2] = u2; raw[base + 3] = v1;
			raw[base + 10] = u2; raw[base + 11] = v2;
			raw[base + 18] = u1; raw[base + 19] = v2;
			raw[base + 26] = u1; raw[base + 27] = v1;
		} else {
			raw[base + 2] = u1; raw[base + 3] = v1;
			raw[base + 10] = u2; raw[base + 11] = v1;
			raw[base + 18] = u2; raw[base + 19] = v2;
			raw[base + 26] = u1; raw[base + 27] = v2;
		}
		var data = indices.rawData;
		data[indexOffset] = vertexOffset; data[indexOffset + 1] = vertexOffset + 1;
		data[indexOffset + 2] = vertexOffset + 2; data[indexOffset + 3] = vertexOffset;
		data[indexOffset + 4] = vertexOffset + 2; data[indexOffset + 5] = vertexOffset + 3;
	}

	/** Checks a canonical quad-range copy without changing either batch. Self-copy is unsupported. */
	public function canAddQuadRange(source:MeshBatch, firstQuad:Int, count:Int):Bool
	{
		if (source == null || source == this || firstQuad < 0 || count < 0
			|| (firstQuad * 1.0 + count) * 4.0 > source.numVertices || numVertices + count * 4.0 > IndexData.MAX_VERTICES) return false;
		if (count == 0) return true;
		if (!source.usesCanonicalQuadIndices() || !source.vertexData.format.isStandard()) return false;
		if (numVertices > 0 && (!usesCanonicalQuadIndices() || !vertexData.format.isStandard() || blendMode != source.blendMode)) return false;
		var offset = 0;
		for (i in 0...(source.activePacketCount > 0 ? source.activePacketCount : 1)) {
			var mesh:Mesh = source.activePacketCount > 0 ? source.packetMeshes[i] : source;
			var end = offset + Std.int(mesh.numVertices / 4);
			if (end > firstQuad && offset < firstQuad + count) {
				var binding = source.packetPresentationDirty ? source.material : mesh.material;
				if (!binding.supportsDirectQuadWriting() || !mesh.vertexData.format.isStandard()
					|| (numVertices > 0 && !material.canShareBatchMaterialWith(binding))) return false;
			}
			offset = end;
		}
		return true;
	}

	/**
	 * Appends already-baked canonical quads, retaining packet bindings and all vertex attributes.
	 * Only standard direct-writing materials opt in; arbitrary material copy hooks are not bypassed.
	 * Translation is applied to positions only. Rejection is atomic; the source remains unchanged.
	 */
	public function addQuadRange(source:MeshBatch, firstQuad:Int, count:Int, dx:Float = 0.0, dy:Float = 0.0):Bool
	{
		__followTextures();
		if (source != null) source.__followTextures();
		if (!canAddQuadRange(source, firstQuad, count)) return false;
		if (count == 0) return true;
		source.syncPacketPresentation();
		var offset = 0;
		for (i in 0...(source.activePacketCount > 0 ? source.activePacketCount : 1)) {
			var mesh:Mesh = source.activePacketCount > 0 ? source.packetMeshes[i] : source;
			var end = offset + Std.int(mesh.numVertices / 4);
			var start = Std.int(Math.max(firstQuad, offset)), stop = Std.int(Math.min(firstQuad + count, end));
			if (stop > start) {
				noteQuads(source, mesh.material.texture, start, stop);
				if (numVertices == 0) {
					material = mesh.material.clone(); blendMode = source.blendMode;
					if (!vertexData.format.isStandard()) vertexData = new VertexData();
					readIndices(true);
				}
				else if (activePacketCount == 0 && !material.canBatchWith(mesh.material)) activatePacketizationFromMergedBatch();
				copyQuadBlock(mesh, this, start - offset, stop - start, dx, dy);
				if (activePacketCount > 0) {
					var packet = packetMeshes[activePacketCount - 1];
					if (!packet.material.canBatchWith(mesh.material)) {
						packet = acquirePacketFromMaterial(mesh.material);
						if (activePacketCount > 1) material.texture = null;
					}
					copyQuadBlock(mesh, packet, start - offset, stop - start, dx, dy);
					packet.__setGeometryChanged(true, true);
				}
			}
			offset = end;
		}
		packetPresentationDirty = false;
		super.__setGeometryChanged(true, true);
		return true;
	}

	private static function copyQuadBlock(source:Mesh, target:Mesh, firstQuad:Int, count:Int, dx:Float, dy:Float):Void
	{
		var vertexOffset = target.numVertices, indexOffset = target.numIndices;
		target.vertexData.setNumVertices(vertexOffset + count * 4);
		target.indexData.setNumIndices(indexOffset + count * 6);
		var input = source.vertexData.rawData, output = target.vertexData.rawData;
		for (vertex in 0...count * 4) {
			var from = (firstQuad * 4 + vertex) * 8, to = (vertexOffset + vertex) * 8;
			for (attribute in 0...8) output[to + attribute] = input[from + attribute];
			if (dx != 0.0) output[to] += dx;
			if (dy != 0.0) output[to + 1] += dy;
		}
		var indices = target.indexData.rawData;
		for (quad in 0...count) {
			var v = vertexOffset + quad * 4, i = indexOffset + quad * 6;
			indices[i] = v; indices[i + 1] = v + 1; indices[i + 2] = v + 2;
			indices[i + 3] = v; indices[i + 4] = v + 2; indices[i + 5] = v + 3;
		}
	}

	/** Brings the vertex data up to date before the painter draws this batch as is, outside the batcher. */
	@:allow(gx.rendering.Painter)
	private function __prepareStandaloneDraw():Void {}

	/** Removes all merged geometry and packet state. */
	public function clear():Void
	{
		vertexData.setNumVertices(0);
		indexData.setNumIndices(0);
		indicesUnread = true;
		resetPackets();
		packetPresentationDirty = false;
		forgetTextures();
		super.__setGeometryChanged(true, true);
	}

	/** Retains a prefix of canonical quads, including packet bindings; never copies retained vertices. */
	public function trimToQuadCount(count:Int):Void
	{
		if (count < 0 || count * 4.0 > numVertices) throw new RangeError();
		if (count == 0) { clear(); return; }
		if (!usesCanonicalQuadIndices()) throw new StateError('Quad trimming requires canonical quad geometry.');
		if (count * 4 == numVertices) return;
		var remaining = count;
		var keepPackets = 0;
		for (index in 0...activePacketCount) {
			var packet = packetMeshes[index];
			var packetQuads = Std.int(packet.numVertices / 4);
			var keep = remaining < packetQuads ? remaining : packetQuads;
			remaining -= keep;
			if (keep > 0) keepPackets++;
			if (keep != packetQuads) {
				packet.vertexData.setNumVertices(keep * 4);
				packet.indexData.setNumIndices(keep * 6);
				packet.__setGeometryChanged(true, true);
			}
		}
		activePacketCount = keepPackets;
		while (activeTextureRuns > 0 && textureRuns[activeTextureRuns - 1].firstVertex >= count * 4) textureRuns[--activeTextureRuns].texture = null;
		if (activeTextureRuns > 0) textureRuns[activeTextureRuns - 1].endAt(count * 4, count * 6);
		vertexData.setNumVertices(count * 4);
		indexData.setNumIndices(count * 6);
		super.__setGeometryChanged(true, true);
	}

	/**
	 * Checks whether the merged batch still uses canonical quad indices.
	 *
	 * @return `true` when the batch is currently a sequence of canonical quads.
	 */
	public override function usesCanonicalQuadIndices():Bool
	{
		readIndices(false);
		return canonicalQuadIndices && numVertices > 0 && (numVertices & 3) == 0 && numIndices == Std.int(numVertices / 4) * 6;
	}

	/** Has `canonicalQuadIndices` be right for the indices there are, or for those to come where it has `none`. */
	private inline function readIndices(none:Bool):Void
	{
		if (none) canonicalQuadIndices = true;
		else if (indicesUnread) canonicalQuadIndices = hasCanonicalQuadIndexData(numVertices, numIndices);
		indicesUnread = false;
	}

	public override function setMaterialChanged():Void
	{
		packetPresentationDirty = activePacketCount > 0;
		super.setMaterialChanged();
	}

	public override function setVertexDataChanged():Void
	{
		resetPackets();
		packetPresentationDirty = false;
		super.setVertexDataChanged();
	}

	/** Recolors all active vertices, preserving alpha, topology, texture bindings and packet meshes. */
	public function setVertexColors(color:Int, firstVertex:Int = 0, count:Int = -1):Void
	{
		if (count < 0) count = numVertices - firstVertex;
		if (firstVertex < 0 || count < 0 || firstVertex > numVertices - count) throw new gx.errors.RangeError('Invalid vertex color range.');
		if (count == 0) return;
		for (vertex in firstVertex...firstVertex+count) vertexData.setColor(vertex, color);
		var offset = 0;
		for (packetIndex in 0...activePacketCount) {
			var packet = packetMeshes[packetIndex];
			var start = Std.int(Math.max(0, firstVertex-offset));
			var end = Std.int(Math.min(packet.numVertices, firstVertex+count-offset));
			if (end > start) {
				for (vertex in start...end) packet.vertexData.setColor(vertex, color);
				packet.__setVertexAppearanceChanged();
			}
			offset += packet.numVertices;
		}
		// The generic external-edit notification resets packetization. These edits are synchronized.
		super.__setVertexAppearanceChanged();
	}

	public override function setIndexDataChanged():Void
	{
		resetPackets();
		packetPresentationDirty = false;
		indicesUnread = true;
		super.setIndexDataChanged();
	}

	@:allow(gx.rendering.Painter)
	private inline function __usesPacketMeshes():Bool
	{
		return activePacketCount > 0;
	}

	@:allow(gx.rendering.Painter)
	private function __enqueuePackets(processor:BatchProcessor, transform:Matrix, alpha:Float, ?projection:Projection3D, ?context:RenderContext):Void
	{
		if (processor == null || activePacketCount == 0 || context == null) return;
		syncPacketPresentation();

		for (packetIndex in 0...activePacketCount)
		{
			var packet = packetMeshes[packetIndex];
			packet.blendMode = __getRenderBlendMode();
			if (projection != null) processor.addMeshProjected(packet, transform, alpha, projection, context);
			else processor.addMesh(packet, transform, alpha, context);
		}
	}

	/** Has what was added with a texture that was moved since be drawn from where it is now. One integer compare when none was. */
	@:allow(gx.rendering.Painter)
	@:allow(gx.display.Mesh)
	private inline function __followTextures():Void
	{
		if (activeTextureRuns > 0 && Texture.__moves != seenTextureMoves) followTextures();
	}

	private function followTextures():Void
	{
		seenTextureMoves = Texture.__moves;
		var moved = false;
		for (index in 0...activeTextureRuns) if (textureRuns[index].isMoved()) moved = true;
		if (!moved) return;

		var last = textureRuns[activeTextureRuns - 1];
		if (last.firstVertex + last.vertexCount != numVertices || last.firstIndex + last.indexCount != numIndices
			|| (activePacketCount == 0 && textureToFollow(material.texture) != textureRuns[0].texture))
		{
			// It holds something else by now
			forgetTextures();
			overwritten = true;
			return;
		}
		for (index in 0...activeTextureRuns) textureRuns[index].follow(vertexData);
		packAgain();
		super.__setGeometryChanged(true, true);
	}

	/** Makes the packets again: what was on one page may be on several now, or the other way round. */
	private function packAgain():Void
	{
		var alike = true;
		for (index in 1...activeTextureRuns) if (textureRuns[index].getData() != textureRuns[0].getData()) alike = false;
		resetPackets();
		if (alike)
		{
			if (material.texture == null) material.texture = textureRuns[0].texture;
			packetPresentationDirty = false;
			return;
		}

		var first = 0;
		while (first < activeTextureRuns)
		{
			var run = textureRuns[first], end = first + 1;
			while (end < activeTextureRuns && textureRuns[end].getData() == run.getData()) end++;
			var last = textureRuns[end - 1];
			var packet = acquirePacketFromMaterial(material);
			packet.material.texture = run.texture;
			var stride = vertexData.format.stride, firstFloat = run.firstVertex * stride;
			var vertexCount = last.firstVertex + last.vertexCount - run.firstVertex;
			packet.vertexData.setNumVertices(vertexCount);
			var from = vertexData.rawData, to = packet.vertexData.rawData;
			for (index in 0...vertexCount * stride) to[index] = from[firstFloat + index];
			var indexCount = last.firstIndex + last.indexCount - run.firstIndex;
			packet.indexData.setNumIndices(indexCount);
			var fromIndices = indexData.rawData, toIndices = packet.indexData.rawData;
			for (index in 0...indexCount) toIndices[index] = fromIndices[run.firstIndex + index] - run.firstVertex;
			packet.__setGeometryChanged(true, true);
			first = end;
		}
		material.texture = null;
		packetPresentationDirty = false;
	}

	private function forgetTextures():Void
	{
		for (index in 0...activeTextureRuns) textureRuns[index].texture = null;
		activeTextureRuns = 0;
		overwritten = false;
	}

	/** Takes down what `mesh`, which is about to be added, is drawn with. */
	private function noteTextures(mesh:Mesh):Void
	{
		var batch:MeshBatch = mesh._meshKind == Mesh.KIND_BATCH ? cast mesh : null;
		if (batch == null || (batch.activeTextureRuns == 0 && batch.activePacketCount <= 1))
		{
			noteTexture(mesh.texture, mesh.numVertices, mesh.numIndices);
			return;
		}
		if (!startNoting(batch.activeTextureRuns > 0)) return;
		for (index in 0...batch.activeTextureRuns)
		{
			var run = batch.textureRuns[index];
			addTextureRun(run.texture, run.vertexCount, run.indexCount);
		}
		if (batch.activeTextureRuns == 0) addPacketRuns(batch);
	}

	/** The same for some of the quads of `source`, which are all in one packet of `texture`. */
	private function noteQuads(source:MeshBatch, texture:Texture, start:Int, stop:Int):Void
	{
		if (source.activeTextureRuns == 0)
		{
			noteTexture(texture, (stop - start) * 4, (stop - start) * 6);
			return;
		}
		if (!startNoting(true)) return;
		for (index in 0...source.activeTextureRuns)
		{
			var run = source.textureRuns[index];
			var from = Std.int(run.firstVertex / 4), to = Std.int((run.firstVertex + run.vertexCount) / 4);
			if (from < start) from = start;
			if (to > stop) to = stop;
			if (to > from) addTextureRun(run.texture, (to - from) * 4, (to - from) * 6);
		}
	}

	/** Takes down that the next so many vertices and indices are drawn with `texture`. */
	private function noteTexture(texture:Texture, vertexCount:Int, indexCount:Int):Void
	{
		if (startNoting(texture != null && texture.__movable)) addTextureRun(texture, vertexCount, indexCount);
	}

	/** @return Whether what is added next is to be taken down, which it is from the first texture on that is `movable`. */
	private function startNoting(movable:Bool):Bool
	{
		if (numVertices == 0) forgetTextures();
		if (activeTextureRuns > 0) return true;
		if (overwritten || !movable) return false;
		seenTextureMoves = Texture.__moves;
		if (activePacketCount > 0) addPacketRuns(this);
		else if (numVertices > 0) addTextureRun(material.texture, numVertices, numIndices);
		return true;
	}

	private function addPacketRuns(batch:MeshBatch):Void
	{
		for (index in 0...batch.activePacketCount)
		{
			var packet = batch.packetMeshes[index];
			addTextureRun(packet.material.texture, packet.numVertices, packet.numIndices);
		}
	}

	/** Textures cut from one that can be moved go where it goes, so they are followed as one: a page of letters, say. */
	private static inline function textureToFollow(texture:Texture):Texture
	{
		return texture != null && texture.__movable ? texture.__getRoot() : texture;
	}

	private function addTextureRun(texture:Texture, vertexCount:Int, indexCount:Int):Void
	{
		texture = textureToFollow(texture);
		var last = activeTextureRuns > 0 ? textureRuns[activeTextureRuns - 1] : null;
		if (last != null && last.texture == texture)
		{
			last.vertexCount += vertexCount;
			last.indexCount += indexCount;
			return;
		}
		if (activeTextureRuns == textureRuns.length) textureRuns.push(new MeshBatchTextureRun());
		textureRuns[activeTextureRuns++].begin(texture, last != null ? last.firstVertex + last.vertexCount : 0,
			last != null ? last.firstIndex + last.indexCount : 0, vertexCount, indexCount);
	}

	private function appendPacketMesh(mesh:Mesh, ?transform:Matrix, alpha:Float = 1.0):Void
	{
		var packet = activePacketCount > 0 ? packetMeshes[activePacketCount - 1] : null;
		if (packet == null || !canAppendToPacket(packet, mesh))
		{
			packet = acquirePacket(mesh);
			if (activePacketCount > 1) material.texture = null;
		}

		appendToPacket(packet, mesh, transform, alpha);
		packetPresentationDirty = false;
	}

	private function canAppendToPacket(packet:Mesh, mesh:Mesh):Bool
	{
		return packet != null
			&& packet.numVertices + mesh.numVertices <= IndexData.MAX_VERTICES
			&& packet.__getRenderBlendMode() == mesh.__getRenderBlendMode()
			&& packet.material.canBatchWith(mesh.material);
	}

	private function appendToPacket(packet:Mesh, mesh:Mesh, ?transform:Matrix, alpha:Float = 1.0):Void
	{
		var vertexOffset = packet.vertexData.numVertices;
		var indexOffset = packet.indexData.numIndices;

		packet.material.copyVertexDataToTarget(mesh.vertexData, packet.vertexData, vertexOffset, transform, alpha);
		packet.vertexData.setNumVertices(vertexOffset + mesh.numVertices);
		packet.indexData.setNumIndices(indexOffset + mesh.numIndices);
		mesh.material.copyIndexDataToRaw(mesh.indexData, packet.indexData.rawData, indexOffset, vertexOffset);
		packet.setVertexDataChanged();
	}

	private function syncPacketPresentation():Void
	{
		if (!packetPresentationDirty || activePacketCount == 0) return;

		if (activePacketCount == 1)
		{
			packetMeshes[0].material.copyFrom(material);
		}
		else
		{
			for (packetIndex in 0...activePacketCount)
			{
				var packet = packetMeshes[packetIndex];
				var packetTexture = packet.material.texture;
				packet.material.copyFrom(material);
				packet.material.texture = packetTexture;
			}
		}

		packetPresentationDirty = false;
	}

	private function activatePacketizationFromMergedBatch():Void
	{
		if (vertexData.numVertices == 0 || activePacketCount > 0) return;

		// Preserve the already-merged geometry as the first packet only when we actually
		// encounter a mesh that needs per-texture replay. Same-texture-source batches stay
		// on the cheaper single-mesh path.
		var packet = acquirePacketFromMaterial(material);
		vertexData.copyTo(packet.vertexData, 0);
		indexData.copyTo(packet.indexData, 0, 0);
		packet.setVertexDataChanged();
		packet.setIndexDataChanged();
	}

	private function acquirePacket(mesh:Mesh):Mesh
	{
		return acquirePacketFromMaterial(mesh.material);
	}

	private function acquirePacketFromMaterial(packetMaterial:Material):Mesh
	{
		var packet = activePacketCount < packetMeshes.length ? packetMeshes[activePacketCount] : null;
		var packetFormat = packetMaterial != null ? packetMaterial.getVertexFormat() : VertexDataFormat.STANDARD;
		if (packet == null || !packet.vertexData.format.matches(packetFormat))
		{
			packet = new Mesh(new VertexData(0, packetFormat), new IndexData(), packetMaterial.clone());
			packet.interactive = false;
			if (activePacketCount < packetMeshes.length) packetMeshes[activePacketCount] = packet;
			else packetMeshes.push(packet);
		}
		else if (!packet.material.hasSameMaterialType(packetMaterial))
		{
			packet.material = packetMaterial.clone();
		}
		else
		{
			packet.material.copyFrom(packetMaterial);
		}

		packet.vertexData.setNumVertices(0);
		packet.indexData.setNumIndices(0);
		packet.blendMode = __getRenderBlendMode();
		activePacketCount++;
		return packet;
	}

	private function resetPackets():Void
	{
		for (packetIndex in 0...activePacketCount)
		{
			var packet = packetMeshes[packetIndex];
			packet.vertexData.setNumVertices(0);
			packet.indexData.setNumIndices(0);
		}

		activePacketCount = 0;
	}
}

/** Vertices of a batch that follow each other and move with one texture, and where on its page that was. */
private class MeshBatchTextureRun
{
	public var firstIndex:Int = 0;
	public var firstVertex:Int = 0;
	public var indexCount:Int = 0;
	public var texture:Texture;
	public var vertexCount:Int = 0;

	private var bottomUp:Bool = false;
	private var pageHeight:Float = 1.0;
	private var pageWidth:Float = 1.0;
	private var placement:Int = 0;
	private var rotated:Bool = false;
	// The texture's part of its page, in pixels
	private var height:Float = 0.0;
	private var width:Float = 0.0;
	private var x:Float = 0.0;
	private var y:Float = 0.0;

	public function new() {}

	public function begin(texture:Texture, firstVertex:Int, firstIndex:Int, vertexCount:Int, indexCount:Int):Void
	{
		this.texture = texture;
		this.firstVertex = firstVertex;
		this.firstIndex = firstIndex;
		this.vertexCount = vertexCount;
		this.indexCount = indexCount;
		if (texture != null && texture.__movable) remember();
	}

	public inline function getData():gx.textures.TextureData
	{
		return texture != null ? texture.data : null;
	}

	public function endAt(vertex:Int, index:Int):Void
	{
		vertexCount = vertex - firstVertex;
		indexCount = index - firstIndex;
	}

	public inline function isMoved():Bool
	{
		return texture != null && texture.__movable && texture.placementRevision != placement;
	}

	/** Moves its vertices' UVs to the same places of the picture where that is now. */
	public function follow(vertices:VertexData):Void
	{
		if (!isMoved()) return;
		if (texture.data == null || texture.region == null)
		{
			placement = texture.placementRevision;
			return;
		}
		var oldX = x, oldY = y, oldWidth = width, oldHeight = height;
		var oldPageWidth = pageWidth, oldPageHeight = pageHeight, oldBottomUp = bottomUp, wasRotated = rotated;
		remember();

		var stride = vertices.format.stride, raw = vertices.rawData;
		var offset = firstVertex * stride + vertices.format.requireAttribute(VertexDataFormat.ATTRIBUTE_TEX_COORDS).offset;
		for (_ in 0...vertexCount)
		{
			// Across and down its part of the page, from 0 to 1
			var across = (raw[offset] * oldPageWidth - oldX) / oldWidth;
			var down = ((oldBottomUp ? 1.0 - raw[offset + 1] : raw[offset + 1]) * oldPageHeight - oldY) / oldHeight;
			if (wasRotated != rotated)
			{
				// One that is turned has the picture's left edge along its top, and its top along its right
				var turned = rotated ? 1.0 - down : down;
				down = rotated ? across : 1.0 - across;
				across = turned;
			}
			var v = (y + down * height) / pageHeight;
			raw[offset] = (x + across * width) / pageWidth;
			raw[offset + 1] = bottomUp ? 1.0 - v : v;
			offset += stride;
		}
	}

	private function remember():Void
	{
		placement = texture.placementRevision;
		var data = texture.data, region = texture.region, scale = texture.scale;
		if (data == null || region == null) return;
		pageWidth = data.width;
		pageHeight = data.height;
		bottomUp = data.isStoredBottomUp();
		rotated = texture.rotated;
		x = region.x * scale;
		y = region.y * scale;
		width = region.width * scale;
		height = region.height * scale;
	}
}
