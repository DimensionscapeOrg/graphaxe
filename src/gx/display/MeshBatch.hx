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
 */
class MeshBatch extends Mesh
{
	private static inline var MAX_INDEXABLE_VERTICES:Int = 65536;
	/** Whether the batch can be consumed by higher-level batch processors. */
	public var batchable(get, set):Bool;
	private var activePacketCount:Int = 0;
	private var _batchable:Bool = true;
	private var canonicalQuadIndices:Bool = true;
	private var packetMeshes:Array<Mesh> = [];
	private var packetPresentationDirty:Bool = false;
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
		if (!canAddMesh(mesh)) return false;

		var vertexOffset = vertexData.numVertices;
		var indexOffset = indexData.numIndices;

		if (vertexOffset == 0)
		{
			material = mesh.material.clone();
			if (!vertexData.format.matches(material.getVertexFormat()))
			{
				vertexData = new VertexData(0, material.getVertexFormat());
			}
			blendMode = mesh.blendMode;
			canonicalQuadIndices = true;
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
		super.__setGeometryChanged(true, true);
		return true;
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
		if (!canAddMesh(mesh)) return false;

		var oldVertexCount = vertexData.numVertices;
		var oldIndexCount = indexData.numIndices;
		var targetVertexID = vertexID >= 0 ? vertexID : oldVertexCount;
		var targetIndexID = indexID >= 0 ? indexID : oldIndexCount;
		var resolvedTransform = ignoreTransformations ? null : transform;
		var appending = targetVertexID == oldVertexCount && targetIndexID == oldIndexCount;
		var packetized = activePacketCount > 0;

		if (!appending && packetized)
		{
			return false;
		}

		if (!ignoreTransformations && resolvedTransform == null)
		{
			resolvedTransform = mesh.getLocalMatrix();
		}

		if (oldVertexCount == 0)
		{
			material = mesh.material.clone();
			if (!vertexData.format.matches(material.getVertexFormat()))
			{
				vertexData = new VertexData(0, material.getVertexFormat());
			}
			blendMode = mesh.blendMode;
			canonicalQuadIndices = true;
		}
		else if (appending && !packetized && !material.canBatchWith(mesh.material))
		{
			activatePacketizationFromMergedBatch();
			packetized = true;
		}

		var requiredVertices = targetVertexID + mesh.numVertices;
		var requiredIndices = targetIndexID + mesh.numIndices;
		if (requiredVertices > MAX_INDEXABLE_VERTICES) return false;
		if (requiredVertices > vertexData.numVertices) vertexData.setNumVertices(requiredVertices);
		if (requiredIndices > indexData.numIndices) indexData.setNumIndices(requiredIndices);

		material.copyVertexDataToTarget(mesh.vertexData, vertexData, targetVertexID, resolvedTransform, alpha);
		mesh.material.copyIndexDataToRaw(mesh.indexData, indexData.rawData, targetIndexID, targetVertexID);

		canonicalQuadIndices = canonicalQuadIndices
			&& appending
			&& (targetVertexID & 3) == 0
			&& (targetIndexID % 6) == 0
			&& mesh.usesCanonicalQuadIndices();
		if (packetized)
		{
			appendPacketMesh(mesh, resolvedTransform, alpha);
		}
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

		return vertexData.numVertices + mesh.numVertices <= MAX_INDEXABLE_VERTICES
			&& blendMode == mesh.blendMode
			&& material.canShareBatchMaterialWith(mesh.material);
	}

	/** Tests a direct textured-quad append without mutating geometry or material state. */
	public function canAddTexturedQuad(quadMaterial:Material, quadBlendMode:BlendMode = BlendMode.NORMAL):Bool
	{
		if (quadMaterial == null || quadMaterial.texture == null || quadMaterial.texture.data == null || quadMaterial.texture.region == null
			|| !quadMaterial.supportsDirectQuadWriting() || !quadMaterial.getVertexFormat().isStandard()
			|| !BlendMode.isValid(quadBlendMode)) return false;
		return numVertices == 0 || (numVertices + 4 <= MAX_INDEXABLE_VERTICES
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
		if (!canAddTexturedQuad(quadMaterial, quadBlendMode)) return false;
		var texture = quadMaterial.texture;
		var vertexOffset = numVertices, indexOffset = numIndices;
		if (vertexOffset == 0) {
			material = quadMaterial.clone();
			if (!vertexData.format.isStandard()) vertexData = new VertexData();
			blendMode = quadBlendMode;
			canonicalQuadIndices = true;
		} else if (activePacketCount == 0 && !material.canBatchWith(quadMaterial)) {
			activatePacketizationFromMergedBatch();
		}
		alpha = alpha < 0.0 ? 0.0 : alpha > 1.0 ? 1.0 : alpha;
		writeTexturedQuad(this, texture, vertexOffset, indexOffset, x, y, scaleX, scaleY, color, alpha);
		canonicalQuadIndices = canonicalQuadIndices && (vertexOffset & 3) == 0 && indexOffset % 6 == 0;
		if (activePacketCount > 0) {
			var packet = packetMeshes[activePacketCount - 1];
			if (packet.numVertices + 4 > MAX_INDEXABLE_VERTICES || !packet.material.canBatchWith(quadMaterial)) {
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
			|| (firstQuad * 1.0 + count) * 4.0 > source.numVertices || numVertices + count * 4.0 > MAX_INDEXABLE_VERTICES) return false;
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
		if (!canAddQuadRange(source, firstQuad, count)) return false;
		if (count == 0) return true;
		source.syncPacketPresentation();
		var offset = 0;
		for (i in 0...(source.activePacketCount > 0 ? source.activePacketCount : 1)) {
			var mesh:Mesh = source.activePacketCount > 0 ? source.packetMeshes[i] : source;
			var end = offset + Std.int(mesh.numVertices / 4);
			var start = Std.int(Math.max(firstQuad, offset)), stop = Std.int(Math.min(firstQuad + count, end));
			if (stop > start) {
				if (numVertices == 0) {
					material = mesh.material.clone(); blendMode = source.blendMode;
					if (!vertexData.format.isStandard()) vertexData = new VertexData();
					canonicalQuadIndices = true;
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

	/** Removes all merged geometry and packet state. */
	/** Brings the vertex data up to date before the painter draws this batch as is, outside the batcher. */
	@:allow(gx.rendering.Painter)
	private function __prepareStandaloneDraw():Void {}

	public function clear():Void
	{
		vertexData.setNumVertices(0);
		indexData.setNumIndices(0);
		canonicalQuadIndices = true;
		resetPackets();
		packetPresentationDirty = false;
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
		return canonicalQuadIndices && numVertices > 0 && (numVertices & 3) == 0 && numIndices == Std.int(numVertices / 4) * 6;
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
			&& packet.numVertices + mesh.numVertices <= MAX_INDEXABLE_VERTICES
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
