package gx.text._internal;

import gx.display.Image;
import gx.display.Mesh;
import gx.display.MeshBatch;
import gx.display.Sprite;
import gx.rendering.IndexData;
import gx.rendering.Material;
import gx.rendering.VertexData;
import gx.textures.Texture;
import gx.textures.TextureData;
import gx.textures.TextureSmoothing;
import haxe.ds.ObjectMap;

@:access(gx.display.MeshBatch)
class GraphaxeTextMeshRenderer extends Sprite
{
	public var batchable(get, set):Bool;
	public var contentMaterial(get, set):Material;
	public var contentSmoothing(get, set):TextureSmoothing;
	public var primaryContentBatch(get, never):MeshBatch;
	public var contentQuadCount(get, never):Int;

	private var _backgroundLayer:TextMeshBatchGroup;
	private var _selectionLayer:TextMeshBatchGroup;
	private var _contentLayer:TextMeshBatchGroup;
	private var _overlayLayer:TextMeshBatchGroup;
	private var _batchable:Bool = true;
	private var _contentMaterial:Material;
	private var _contentMaterialOwner:TextMaterialProxyMesh;
	private var _contentSmoothing:TextureSmoothing = TextureSmoothing.NONE;

	public function new()
	{
		super();

		_backgroundLayer = new TextMeshBatchGroup();
		_selectionLayer = new TextMeshBatchGroup();
		_contentLayer = new TextMeshBatchGroup();
		_overlayLayer = new TextMeshBatchGroup();
		_contentMaterialOwner = new TextMaterialProxyMesh(onContentMaterialChanged);
		_contentMaterial = new Material();
		_contentLayer.templateMaterial = _contentMaterial;
		_contentMaterialOwner.material = _contentMaterial;

		addChild(_backgroundLayer.container);
		addChild(_selectionLayer.container);
		addChild(_contentLayer.container);
		addChild(_overlayLayer.container);
	}

	public override function dispose():Void
	{
		_backgroundLayer.dispose();
		_selectionLayer.dispose();
		_contentLayer.dispose();
		_overlayLayer.dispose();
		if (_contentMaterialOwner != null) _contentMaterialOwner.dispose();
		_contentMaterial = null;
		_contentMaterialOwner = null;
		super.dispose();
	}

	public function clear():Void
	{
		_backgroundLayer.clear();
		_selectionLayer.clear();
		_contentLayer.clear();
		_overlayLayer.clear();
	}

	public function addBackgroundRect(x:Float, y:Float, width:Float, height:Float, color:Int, alpha:Float = 1.0):Void
	{
		_backgroundLayer.addRect(x, y, width, height, color, alpha);
	}

	public function addSelectionRect(x:Float, y:Float, width:Float, height:Float, color:Int, alpha:Float = 1.0):Void
	{
		_selectionLayer.addRect(x, y, width, height, color, alpha);
	}

	public function addGlyph(texture:Texture, x:Float, y:Float, scaleX:Float = 1.0, scaleY:Float = 1.0, color:Int = 0xFFFFFF, alpha:Float = 1.0, smoothing:String = null):Void
	{
		_contentLayer.addGlyph(texture, x, y, scaleX, scaleY, color, alpha, smoothing != null ? smoothing : _contentSmoothing);
	}

	/**
	 * Adds a glyph quad drawn through `material` rather than the content material: an outline from a distance field,
	 * say. The material is borrowed (its texture and smoothing are set for the quad); batches bind copies of it.
	 */
	public function addGlyphWithMaterial(material:Material, texture:Texture, x:Float, y:Float, scaleX:Float = 1.0, scaleY:Float = 1.0, color:Int = 0xFFFFFF,
			alpha:Float = 1.0, smoothing:String = null):Void
	{
		if (material == null) {
			addGlyph(texture, x, y, scaleX, scaleY, color, alpha, smoothing);
			return;
		}
		_contentLayer.addGlyphWithMaterial(material, texture, x, y, scaleX, scaleY, color, alpha, smoothing != null ? smoothing : _contentSmoothing);
	}

	public function usesContentTexture(texture:Texture):Bool
	{
		return _contentLayer.usesTexture(texture);
	}

	/** Keeps previously emitted content before a dirty line, without rebuilding its geometry. */
	public function retainContentQuads(count:Int):Void { _contentLayer.retainQuads(count); }
	/** Copies a retained tail to reusable scratch storage before a localized rebuild. */
	public function copyContentTailTo(target:GraphaxeTextMeshRenderer, firstQuad:Int, dy:Float = 0.0):Bool {
		return _contentLayer.copyTailTo(target._contentLayer, firstQuad, dy);
	}
	private function get_contentQuadCount():Int { return _contentLayer.quadCount; }

	/** Page identity avoids scanning every cached glyph when a field releases unused atlas leases. */
	public function usesContentTextureData(data:TextureData):Bool
	{
		return _contentLayer.usesTextureData(data);
	}

	public function addOverlayRect(x:Float, y:Float, width:Float, height:Float, color:Int, alpha:Float = 1.0):Void
	{
		_overlayLayer.addRect(x, y, width, height, color, alpha);
	}

	/** Clears decoration geometry without discarding glyphs or their texture handles. */
	public function clearOverlayRects():Void { _overlayLayer.clear(); }

	/** Plain-field color changes preserve glyph positions, UVs, indices and texture ownership. */
	public function setTextColor(color:Int):Void
	{
		_contentLayer.setColor(color);
		_overlayLayer.setColor(color);
	}
	public function setContentQuadColor(index:Int, color:Int):Void { _contentLayer.setQuadColor(index,color); }
	public function setContentQuadColors(first:Int, count:Int, color:Int):Void { _contentLayer.setQuadColors(first,count,color); }

	private function get_batchable():Bool
	{
		return _batchable;
	}

	private function set_batchable(value:Bool):Bool
	{
		if (_batchable == value) return value;
		_batchable = value;
		_backgroundLayer.batchable = value;
		_selectionLayer.batchable = value;
		_contentLayer.batchable = value;
		_overlayLayer.batchable = value;
		return value;
	}

	private function get_contentMaterial():Material
	{
		return _contentMaterial;
	}

	private function set_contentMaterial(value:Material):Material
	{
		if (value == null) value = new Material();
		_contentMaterial = value.clone();
		_contentLayer.templateMaterial = _contentMaterial;
		_contentMaterialOwner.material = _contentMaterial;
		return _contentMaterial;
	}

	private function get_primaryContentBatch():MeshBatch
	{
		return _contentLayer.primaryBatch;
	}

	private function get_contentSmoothing():TextureSmoothing
	{
		return _contentSmoothing;
	}

	private function set_contentSmoothing(value:TextureSmoothing):TextureSmoothing
	{
		var resolved = TextureSmoothing.resolve(value);
		if (_contentSmoothing == resolved) return resolved;
		_contentSmoothing = resolved;
		_contentLayer.setSmoothing(resolved);
		return _contentSmoothing;
	}

	private function onContentMaterialChanged():Void
	{
		_contentLayer.syncTemplateMaterialToBatches();
	}

}

@:access(gx.display.MeshBatch)
private final class TextMeshBatchGroup
{
	public var batchable(get, set):Bool;
	public var container(default, null):Sprite;
	public var primaryBatch(get, never):MeshBatch;
	public var templateMaterial:Material;

	private var activeBatchCount:Int = 0;
	private var batches:Array<MeshBatch> = [];
	private var batchableValue:Bool = true;
	private var glyphHelper:Image;
	private var glyphMaterial:Material;
	private var glyphMaterialTemplate:Material;
	private var rectHelper:Image;
	private var usedGlyphTextures:ObjectMap<Texture, Int> = new ObjectMap();
	private var quadTextures:Array<Texture> = [];
	public var quadCount(default, null):Int = 0;

	public function new()
	{
		container = new Sprite();
		container.interactive = false;
	}

	public function clear():Void
	{
		activeBatchCount = 0;
		quadCount = 0;
		usedGlyphTextures = new ObjectMap();
		quadTextures.resize(0);
		for (batch in batches)
		{
			batch.clear();
			batch.visible = false;
		}
	}

	public function dispose():Void
	{
		clear();

		if (glyphHelper != null)
		{
			glyphHelper.removeFromParent(true);
			glyphHelper = null;
		}

		if (rectHelper != null)
		{
			rectHelper.removeFromParent(true);
			rectHelper = null;
		}

		for (batch in batches)
		{
			batch.removeFromParent(true);
		}
		batches.resize(0);

		if (container != null)
		{
			container.removeFromParent(true);
			container = null;
		}

		templateMaterial = null;
		glyphMaterial = null;
		glyphMaterialTemplate = null;
	}

	public function addRect(x:Float, y:Float, width:Float, height:Float, color:Int, alpha:Float = 1.0):Void
	{
		if (width <= 0.0 || height <= 0.0 || alpha <= 0.0) return;

		var helper = getRectHelper();
		helper.x = x;
		helper.y = y;
		helper.width = width;
		helper.height = height;
		helper.color = color;
		helper.alpha = alpha;

		acquireBatchFor(helper).addMeshAt(helper);
		quadTextures.push(null);
		quadCount++;
	}

	public function addGlyph(texture:Texture, x:Float, y:Float, scaleX:Float = 1.0, scaleY:Float = 1.0, color:Int = 0xFFFFFF, alpha:Float = 1.0,
			smoothing:String = null):Void
	{
		if (texture == null || texture.data == null || texture.region == null || alpha <= 0.0) return;
		recordTexture(texture);

		var sourceMaterial = getGlyphMaterial(texture, smoothing);
		if (sourceMaterial.supportsDirectQuadWriting() && sourceMaterial.getVertexFormat().isStandard()) {
			acquireBatchForMaterial(sourceMaterial).addTexturedQuad(sourceMaterial, x, y, scaleX, scaleY, color, alpha);
			quadCount++;
			return;
		}

		var helper = getGlyphHelper(texture);
		if (templateMaterial != null)
		{
			if (helper.material == null || !helper.material.hasSameMaterialType(templateMaterial))
			{
				helper.material = templateMaterial.clone();
			}
			else
			{
				helper.material.copyFrom(templateMaterial);
			}

			helper.texture = texture;
		}

		helper.x = x;
		helper.y = y;
		helper.scaleX = scaleX;
		helper.scaleY = scaleY;
		helper.color = color;
		helper.alpha = alpha;
		if (smoothing != null) helper.textureSmoothing = smoothing;

		acquireBatchFor(helper).addMeshAt(helper, -1, -1, null, helper.alpha);
		quadCount++;
	}

	public function addGlyphWithMaterial(material:Material, texture:Texture, x:Float, y:Float, scaleX:Float, scaleY:Float, color:Int, alpha:Float,
			smoothing:String):Void
	{
		if (texture == null || texture.data == null || texture.region == null || alpha <= 0.0) return;
		recordTexture(texture);
		material.texture = texture;
		if (smoothing != null) material.textureSmoothing = smoothing;
		if (material.supportsDirectQuadWriting() && material.getVertexFormat().isStandard()) {
			acquireBatchForMaterial(material).addTexturedQuad(material, x, y, scaleX, scaleY, color, alpha);
			quadCount++;
			return;
		}

		var helper = getGlyphHelper(texture);
		if (helper.material == null || !helper.material.hasSameMaterialType(material)) helper.material = material.clone();
		else helper.material.copyFrom(material);
		helper.texture = texture;
		helper.x = x;
		helper.y = y;
		helper.scaleX = scaleX;
		helper.scaleY = scaleY;
		helper.color = color;
		helper.alpha = alpha;
		if (smoothing != null) helper.textureSmoothing = smoothing;
		acquireBatchFor(helper).addMeshAt(helper, -1, -1, null, helper.alpha);
		quadCount++;
	}

	public function retainQuads(count:Int):Void
	{
		if (count < 0 || count > quadCount) throw new gx.errors.RangeError();
		if (count == quadCount) return;
		var remaining = count, keepBatches = 0;
		for (index in 0...activeBatchCount) {
			var batch = batches[index], quads = Std.int(batch.numVertices / 4);
			var keep = remaining < quads ? remaining : quads;
			remaining -= keep;
			batch.trimToQuadCount(keep);
			batch.visible = keep > 0;
			if (keep > 0) keepBatches++;
		}
		activeBatchCount = keepBatches;
		for (index in count...quadCount) {
			var texture = quadTextures[index];
			if (texture != null) {
				var uses = usedGlyphTextures.get(texture) - 1;
				if (uses == 0) usedGlyphTextures.remove(texture); else usedGlyphTextures.set(texture, uses);
			}
		}
		quadTextures.resize(count);
		quadCount = count;
	}

	private function recordTexture(texture:Texture):Void {
		quadTextures.push(texture);
		if (texture != null) usedGlyphTextures.set(texture, usedGlyphTextures.exists(texture) ? usedGlyphTextures.get(texture) + 1 : 1);
	}

	public function copyTailTo(target:TextMeshBatchGroup, firstQuad:Int, dy:Float):Bool {
		if (target == this || firstQuad < 0 || firstQuad > quadCount) return false;
		// Validate before mutation. Scratch/batch capacity is reused; texture handles stay borrowed.
		for (index in 0...activeBatchCount) {
			var batch = batches[index];
			if (!batch.usesCanonicalQuadIndices() || !batch.vertexData.format.isStandard()) return false;
			for (p in 0...(batch.activePacketCount > 0 ? batch.activePacketCount : 1)) {
				var mesh:Mesh = batch.activePacketCount > 0 ? batch.packetMeshes[p] : batch;
				if (!(batch.packetPresentationDirty ? batch.material : mesh.material).supportsDirectQuadWriting()) return false;
			}
		}
		var offset = 0;
		for (index in 0...activeBatchCount) {
			var batch = batches[index], end = offset + Std.int(batch.numVertices / 4);
			var start = Std.int(Math.max(firstQuad, offset));
			if (end > start) {
				var destination = target.activeBatchCount > 0 ? target.batches[target.activeBatchCount - 1] : null;
				if (destination == null || !destination.canAddQuadRange(batch, start - offset, end - start)) {
					destination = target.activeBatchCount < target.batches.length ? target.batches[target.activeBatchCount] : target.createBatch();
					destination.clear(); destination.visible = true; destination.batchable = target.batchableValue;
					target.activeBatchCount++;
				}
				if (!destination.addQuadRange(batch, start - offset, end - start, 0.0, dy)) throw new gx.errors.StateError('Validated quad range rejected');
			}
			offset = end;
		}
		for (index in firstQuad...quadCount) { target.recordTexture(quadTextures[index]); target.quadCount++; }
		return true;
	}

	public function usesTexture(texture:Texture):Bool
	{
		if (texture == null) return false;
		if (usedGlyphTextures.exists(texture)) return true;

		for (batchIndex in 0...activeBatchCount)
		{
			var batch = batches[batchIndex];
			if (batch == null) continue;

			if (batch.material != null && batch.material.texture == texture) return true;

			for (packetIndex in 0...batch.activePacketCount)
			{
				var packet = batch.packetMeshes[packetIndex];
				if (packet != null && packet.material != null && packet.material.texture == texture)
				{
					return true;
				}
			}
		}

		return false;
	}

	public function setColor(color:Int):Void
	{
		for (index in 0...activeBatchCount) batches[index].setVertexColors(color);
	}
	public function setQuadColor(index:Int, color:Int):Void {
		setQuadColors(index,1,color);
	}
	public function setQuadColors(first:Int, count:Int, color:Int):Void {
		for (i in 0...activeBatchCount) {
			var batch = batches[i], quads = Std.int(batch.numVertices / 4);
			if (first < quads) {
				var take = Std.int(Math.min(count,quads-first));
				if (take > 0) batch.setVertexColors(color,first*4,take*4);
				count -= take; first = 0;
				if (count <= 0) return;
			} else first -= quads;
		}
	}

	public function setSmoothing(smoothing:TextureSmoothing):Void
	{
		// Sampler state is presentation, not geometry. MeshBatch preserves each packet's
		// texture while synchronizing changed material state before its next submission.
		for (batch in batches) batch.textureSmoothing = smoothing;
		if (glyphHelper != null) glyphHelper.textureSmoothing = smoothing;
		if (glyphMaterial != null) glyphMaterial.textureSmoothing = smoothing;
	}

	public function usesTextureData(data:TextureData):Bool
	{
		if (data == null) return false;
		for (batchIndex in 0...activeBatchCount)
		{
			var batch = batches[batchIndex];
			if (batch == null) continue;
			if (batch.texture != null && batch.texture.data == data) return true;
			for (packetIndex in 0...batch.activePacketCount)
			{
				var packet = batch.packetMeshes[packetIndex];
				if (packet != null && packet.texture != null && packet.texture.data == data) return true;
			}
		}
		return false;
	}

	private function set_batchable(value:Bool):Bool
	{
		if (batchableValue == value) return value;
		batchableValue = value;
		for (batch in batches)
		{
			batch.batchable = value;
		}
		return value;
	}

	private function get_batchable():Bool
	{
		return batchableValue;
	}

	private function get_primaryBatch():MeshBatch
	{
		return batches.length > 0 ? batches[0] : null;
	}

	private function acquireBatchFor(mesh:Mesh):MeshBatch
	{
		if (activeBatchCount > 0)
		{
			var current = batches[activeBatchCount - 1];
			if (current.canAddMesh(mesh)) return current;
		}

		var batch = activeBatchCount < batches.length ? batches[activeBatchCount] : createBatch();
		batch.clear();
		batch.visible = true;
		batch.batchable = batchableValue;
		activeBatchCount++;
		return batch;
	}

	private function acquireBatchForMaterial(source:Material):MeshBatch
	{
		if (activeBatchCount > 0) {
			var current = batches[activeBatchCount - 1];
			if (current.canAddTexturedQuad(source)) return current;
		}
		var batch = activeBatchCount < batches.length ? batches[activeBatchCount] : createBatch();
		batch.clear(); batch.visible = true; batch.batchable = batchableValue;
		activeBatchCount++;
		return batch;
	}

	private function getGlyphMaterial(texture:Texture, smoothing:String):Material
	{
		if (glyphMaterial == null || glyphMaterialTemplate != templateMaterial) {
			glyphMaterial = templateMaterial != null ? templateMaterial.clone() : new Material();
			glyphMaterialTemplate = templateMaterial;
		}
		glyphMaterial.texture = texture;
		if (smoothing != null) glyphMaterial.textureSmoothing = smoothing;
		return glyphMaterial;
	}

	private function createBatch():MeshBatch
	{
		var batch = new MeshBatch(templateMaterial != null ? templateMaterial.clone() : null);
		batch.interactive = false;
		batch.visible = false;
		container.addChild(batch);
		batches.push(batch);
		return batch;
	}

	public function syncTemplateMaterialToBatches():Void
	{
		if (templateMaterial == null) return;
		// A cached descriptor owns no mesh callback and is refreshed only when template state changes.
		if (glyphMaterial != null && glyphMaterialTemplate == templateMaterial) glyphMaterial.copyFrom(templateMaterial);

		for (batch in batches)
		{
			if (batch == null) continue;

			var batchTexture = batch.material != null ? batch.material.texture : null;
			if (batch.material == null || !batch.material.hasSameMaterialType(templateMaterial))
			{
				batch.material = templateMaterial.clone();
			}
			else
			{
				batch.material.copyFrom(templateMaterial);
				batch.setMaterialChanged();
			}

			batch.material.texture = batchTexture;
		}
	}

	private function getGlyphHelper(texture:Texture):Image
	{
		if (glyphHelper == null)
		{
			glyphHelper = new Image(texture);
			glyphHelper.interactive = false;
		}
		else
		{
			glyphHelper.texture = texture;
		}

		return glyphHelper;
	}

	private function getRectHelper():Image
	{
		if (rectHelper == null)
		{
			rectHelper = new Image(Texture.sharedWhitePixel());
			rectHelper.interactive = false;
		}

		return rectHelper;
	}
}

private final class TextMaterialProxyMesh extends Mesh
{
	private var onMaterialChanged:Void->Void;

	public function new(onMaterialChanged:Void->Void)
	{
		super(new VertexData(), new IndexData(), new Material());
		this.onMaterialChanged = onMaterialChanged;
		interactive = false;
		visible = false;
	}

	public override function dispose():Void
	{
		onMaterialChanged = null;
		super.dispose();
	}

	public override function setMaterialChanged():Void
	{
		if (onMaterialChanged != null) onMaterialChanged();
	}
}
