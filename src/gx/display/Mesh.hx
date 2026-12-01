package gx.display;

import gx.math.Point;
import gx.math.Rectangle;
import gx.errors.NotSupportedError;
import gx.rendering.Material;
import gx.rendering.IndexData;
import gx.rendering.ShaderEffect;
import gx.rendering.ShaderMaterial;
import gx.rendering.VertexData;
import gx.textures.TextureSmoothing;

/**
 * Renderable geometry built from vertex and index buffers plus a material.
 */
class Mesh extends DisplayObject
{
	@:allow(gx.display)
	@:allow(gx.rendering.Painter)
	private static inline final KIND_STANDARD:Int = 0;
	@:allow(gx.display)
	@:allow(gx.rendering.Painter)
	private static inline final KIND_BATCH:Int = 1;
	/** A mesh of more vertices than this takes long to measure. */
	private static inline final EXTENT_MANY_VERTICES:Int = 256;

	/** Triangle index data used by the mesh. */
	public var indexData(default, null):IndexData;
	/** Number of indices currently stored in {@link indexData}. */
	public var numIndices(get, never):Int;
	/** Number of vertices currently stored in {@link vertexData}. */
	public var numVertices(get, never):Int;
	/** Material used when rendering the mesh. */
	public var material(get, set):Material;
	/** Convenience alias for `material.texture`. */
	public var texture(get, set):gx.textures.Texture;
	/** Convenience alias for `material.textureRepeat`. */
	public var textureRepeat(get, set):Bool;
	/** Convenience alias for `material.textureSmoothing`. */
	public var textureSmoothing(get, set):TextureSmoothing;
	/** Vertex data used by the mesh. */
	public var vertexData(default, null):VertexData;

	private var _boundsCache:Rectangle;
	private var _boundsDirty:Bool = true;
	private var _hitTestPoint:Point;
	@:allow(gx.display)
	@:allow(gx.rendering.Painter)
	private var _meshKind:Int = KIND_STANDARD;
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	private var _indexDataRevision:Int = 1;
	private var _quadCountEstimate:Int = 0;
	private var _material:Material;
	private var _supportsFastQuadRendering:Bool = false;
	private var _topologyDirty:Bool = true;
	private var _usesCanonicalQuadIndices:Bool = false;
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	private var _vertexDataRevision:Int = 1;
	/** The texture's `placementRevision` the geometry was last checked against. **/
	private var _seenTexturePlacement:Int = 0;

	/**
	 * Creates a mesh from vertex data, index data, and an optional material.
	 *
	 * @param vertexData Vertex data to render. `null` creates an empty buffer.
	 * @param indexData Index data to render. `null` creates an empty buffer.
	 * @param material Material used for rendering. `null` creates a default material.
	 */
	public function new(vertexData:VertexData, indexData:IndexData, ?material:Material)
	{
		super();
		_renderKind = DisplayObject.KIND_MESH;
		this.vertexData = vertexData != null ? vertexData : new VertexData();
		this.indexData = indexData != null ? indexData : new IndexData();
		_boundsCache = new Rectangle();
		_hitTestPoint = new Point();
		this.material = material != null ? material : new Material();
	}

	/** Detaches the material owner and disposes the display object. */
	public override function dispose():Void
	{
		if (_material != null)
		{
			_material.__setOwnerMaterialInvalidation(null);
			_material = null;
		}

		super.dispose();
	}

	/**
	 * Returns an estimated number of quads represented by the mesh topology.
	 *
	 * @return Estimated quad count.
	 */
	public function getQuadCountEstimate():Int
	{
		updateTopologyCache();
		return _quadCountEstimate;
	}

	/**
	 * Checks whether the mesh uses the canonical two-triangle quad index order.
	 *
	 * @return `true` when the mesh index data matches `0,1,2,0,2,3`.
	 */
	public function usesCanonicalQuadIndices():Bool
	{
		updateTopologyCache();
		return _usesCanonicalQuadIndices;
	}

	/**
	 * Checks whether the mesh can use Graphaxe's fast quad rendering path.
	 *
	 * @return `true` when the mesh is a canonical axis-aligned quad.
	 */
	public function supportsFastQuadRendering():Bool
	{
		updateTopologyCache();
		return _supportsFastQuadRendering;
	}

	/**
	 * Called as the mesh is drawn: when its texture was moved to other storage since the last check
	 * (`Texture.placementRevision`), geometry built from its UVs is rebuilt (`__onTexturePlacementChanged`). One integer
	 * compare when nothing moved.
	 */
	@:allow(gx.rendering) @:allow(gx.display)
	private inline function __syncTexturePlacement():Void
	{
		if (_meshKind == KIND_BATCH) (cast this : MeshBatch).__followTextures();
		var texture = _material != null ? _material.texture : null;
		if (texture != null && texture.placementRevision != _seenTexturePlacement)
		{
			_seenTexturePlacement = texture.placementRevision;
			__onTexturePlacementChanged();
		}
	}

	/** Rebuilds geometry that holds the texture's UVs; meshes whose UVs don't come from their texture keep theirs. */
	private function __onTexturePlacementChanged():Void {}

	public override function getLocalBoundsHeight():Float
	{
		return getMeshBounds().height;
	}

	public override function getLocalBounds(?out:Rectangle):Rectangle
	{
		if (out == null) out = new Rectangle();
		return out.copyFrom(getMeshBounds());
	}

	public override function getLocalBoundsWidth():Float
	{
		return getMeshBounds().width;
	}

	/**
	 * Performs a simple bounds hit test against the mesh.
	 *
	 * @param stageX Stage x-coordinate.
	 * @param stageY Stage y-coordinate.
	 * @return The mesh when the point hits its measured bounds, otherwise `null`.
	 */
	public override function hitTest(stageX:Float, stageY:Float):DisplayObject
	{
		if (!visible || !interactive) return null;

		var local = globalToLocal(stageX, stageY, _hitTestPoint);
		return getMeshBounds().contains(local.x, local.y) ? this : null;
	}

	/** Marks the material state dirty so the mesh will be redrawn with updated render state. */
	public function setMaterialChanged():Void
	{
		invalidateRenderState();
	}

	/** Marks the vertex buffer dirty after external edits. */
	public function setVertexDataChanged():Void
	{
		__setGeometryChanged(true, false);
	}

	/** Attribute-only edits do not change positions, measured bounds or topology. */
	@:allow(gx.display.MeshBatch)
	private function __setVertexAppearanceChanged():Void
	{
		_vertexDataRevision++;
		invalidateAppearance();
	}

	/** Marks the index buffer dirty after external edits. */
	public function setIndexDataChanged():Void
	{
		__setGeometryChanged(false, true);
	}

	/**
	 * Installs a shader effect on the mesh, promoting the material to {@link ShaderMaterial} when needed.
	 *
	 * @param effect Shader effect to use.
	 * @return The resulting shader material.
	 * @throws NotSupportedError If the current material class cannot be promoted automatically.
	 */
	public function useShaderEffect(effect:ShaderEffect):ShaderMaterial
	{
		if (_material == null || _material.hasExactMaterialClass(Material))
		{
			var shaderMaterial = new ShaderMaterial();
			if (_material != null) shaderMaterial.copyFrom(_material);
			shaderMaterial.effect = effect;
			material = shaderMaterial;
			return shaderMaterial;
		}

		if (_material.hasExactMaterialClass(ShaderMaterial))
		{
			var currentShaderMaterial:ShaderMaterial = cast _material;
			currentShaderMaterial.effect = effect;
			setMaterialChanged();
			return currentShaderMaterial;
		}

		throw new NotSupportedError("Mesh.useShaderEffect() only supports Material or ShaderMaterial. Assign a ShaderMaterial directly for specialized materials.");
	}

	/**
	 * Removes a shader effect by replacing a shader material with a plain material copy.
	 *
	 * @return The resulting material instance.
	 */
	public function clearShaderEffect():Material
	{
		if (_material == null || !_material.hasExactMaterialClass(ShaderMaterial))
		{
			return _material;
		}

		var clearedMaterial = new Material();
		clearedMaterial.copyFrom(_material);
		material = clearedMaterial;
		return clearedMaterial;
	}

	private function get_numIndices():Int
	{
		return indexData != null ? indexData.numIndices : 0;
	}

	private function get_numVertices():Int
	{
		return vertexData != null ? vertexData.numVertices : 0;
	}

	private function get_texture():gx.textures.Texture
	{
		return _material != null ? _material.texture : null;
	}

	private function set_texture(value:gx.textures.Texture):gx.textures.Texture
	{
		if (_material != null) _material.texture = value;
		return value;
	}

	private function get_textureRepeat():Bool
	{
		return _material != null ? _material.textureRepeat : false;
	}

	private function set_textureRepeat(value:Bool):Bool
	{
		if (_material != null) _material.textureRepeat = value;
		return value;
	}

	private function get_textureSmoothing():TextureSmoothing
	{
		return _material != null ? _material.textureSmoothing : null;
	}

	private function set_textureSmoothing(value:TextureSmoothing):TextureSmoothing
	{
		if (_material != null) _material.textureSmoothing = value;
		return value;
	}

	private inline function get_material():Material
	{
		return _material;
	}

	private function set_material(value:Material):Material
	{
		if (value == null) value = new Material();
		if (_material == value) return value;

		if (_material != null) _material.__setOwnerMaterialInvalidation(null);
		_material = value;
		_material.__setOwnerMaterialInvalidation(setMaterialChanged);
		setMaterialChanged();
		return value;
	}

	override private function __measureExtent():Int
	{
		var count = numVertices;
		if (count == 0) return DisplayObject.EXTENT_NOWHERE;
		// One that moves its vertices as it's drawn
		if (_material == null || !_material.drawsWhereVerticesAre()) return DisplayObject.EXTENT_ANYWHERE;
		if (count > EXTENT_MANY_VERTICES && _boundsDirty && __extentSettling()) return DisplayObject.EXTENT_UNKNOWN;

		var bounds = getMeshBounds();
		_extentLeft = bounds.x;
		_extentTop = bounds.y;
		_extentRight = bounds.x + bounds.width;
		_extentBottom = bounds.y + bounds.height;
		return DisplayObject.EXTENT_KNOWN;
	}

	private function getMeshBounds():Rectangle
	{
		if (_boundsDirty)
		{
			vertexData.measureBounds(_boundsCache);
			_boundsDirty = false;
		}

		return _boundsCache;
	}

	@:allow(gx.display.MeshBatch)
	private function __setGeometryChanged(vertexDataChanged:Bool, indexDataChanged:Bool):Void
	{
		if (vertexDataChanged)
		{
			_vertexDataRevision++;
			_boundsDirty = true;
		}

		if (indexDataChanged)
		{
			_indexDataRevision++;
		}

		if (vertexDataChanged || indexDataChanged)
		{
			_topologyDirty = true;
			invalidateRenderState();
		}
	}

	private inline function updateTopologyCache():Void
	{
		if (!_topologyDirty) return;

		var vertexCount = numVertices;
		var indexCount = numIndices;
		_quadCountEstimate = vertexCount == 4 && indexCount == 6 ? 1 : Std.int(Math.ceil(indexCount / 6.0));

		if (vertexCount == 0 || indexCount == 0 || indexData == null || indexData.rawData == null)
		{
			_usesCanonicalQuadIndices = false;
			_supportsFastQuadRendering = false;
			_topologyDirty = false;
			return;
		}

		_usesCanonicalQuadIndices = hasCanonicalQuadIndexData(vertexCount, indexCount);
		_supportsFastQuadRendering = vertexCount == 4 && indexCount == 6 && _usesCanonicalQuadIndices && hasAxisAlignedQuadVertexData();
		_topologyDirty = false;
	}

	private function hasCanonicalQuadIndexData(vertexCount:Int, indexCount:Int):Bool
	{
		if ((vertexCount & 3) != 0 || indexCount != Std.int(vertexCount / 4) * 6)
		{
			return false;
		}

		var raw = indexData.rawData;
		var quadCount = Std.int(vertexCount / 4);
		var vertexOffset = 0;
		var indexOffset = 0;

		for (_ in 0...quadCount)
		{
			if (raw[indexOffset] != vertexOffset
				|| raw[indexOffset + 1] != vertexOffset + 1
				|| raw[indexOffset + 2] != vertexOffset + 2
				|| raw[indexOffset + 3] != vertexOffset
				|| raw[indexOffset + 4] != vertexOffset + 2
				|| raw[indexOffset + 5] != vertexOffset + 3)
			{
				return false;
			}

			vertexOffset += 4;
			indexOffset += 6;
		}

		return true;
	}

	private inline function hasAxisAlignedQuadVertexData():Bool
	{
		if (vertexData == null || vertexData.rawData == null || !vertexData.format.isStandard()) return false;

		var raw = vertexData.rawData;
		var stride = VertexData.ELEMENTS_PER_VERTEX;

		var x0 = raw[0];
		var y0 = raw[1];
		var u0 = raw[2];
		var v0 = raw[3];
		var r0 = raw[4];
		var g0 = raw[5];
		var b0 = raw[6];
		var a0 = raw[7];

		var offset1 = stride;
		var offset2 = stride * 2;
		var offset3 = stride * 3;

		return raw[offset1 + 1] == y0
			&& raw[offset2] == raw[offset1]
			&& raw[offset3] == x0
			&& raw[offset3 + 1] == raw[offset2 + 1]
			&& raw[offset1 + 3] == v0
			&& raw[offset2 + 2] == raw[offset1 + 2]
			&& raw[offset3 + 2] == u0
			&& raw[offset3 + 3] == raw[offset2 + 3]
			&& raw[offset1 + 4] == r0
			&& raw[offset1 + 5] == g0
			&& raw[offset1 + 6] == b0
			&& raw[offset1 + 7] == a0
			&& raw[offset2 + 4] == r0
			&& raw[offset2 + 5] == g0
			&& raw[offset2 + 6] == b0
			&& raw[offset2 + 7] == a0
			&& raw[offset3 + 4] == r0
			&& raw[offset3 + 5] == g0
			&& raw[offset3 + 6] == b0
			&& raw[offset3 + 7] == a0;
	}
}
