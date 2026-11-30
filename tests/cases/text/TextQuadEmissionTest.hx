package cases.text;

import gx.display.BitmapData;
import gx.display.BlendMode;
import gx.display.Image;
import gx.display.MeshBatch;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.rendering.Material;
import gx.rendering.SDFMaterial;
import gx.rendering.VertexData;
import gx.rendering.VertexDataFormat;
import gx.text._internal.GraphaxeTextMeshRenderer;
import gx.textures.Texture;
import gx.textures.TextureOptions;
import gx.textures.TextureSmoothing;
import utest.Assert;
import utest.Test;

@:access(gx.display.MeshBatch)
@:access(gx.text._internal.GraphaxeTextMeshRenderer)
class TextQuadEmissionTest extends Test {
	public function testQuadRangePreservesPacketsAttributesAndAtomicRejection():Void {
		var a=Texture.fromColor(8,8,0xFFFFFF,1), b=Texture.fromColor(8,8,0xFFFFFF,1);
		var source=new MeshBatch(), actual=new MeshBatch(), expected=new MeshBatch(), material=new SDFMaterial();
		material.setupOutline(0.2,0x123456,0.7);
		material.textureSmoothing=TextureSmoothing.NONE;
		for (i in 0...6) {
			material.texture=i%2 == 0 ? a : b;
			source.addTexturedQuad(material,i*12,4,0.5,0.75,0xABCDEF,0.4);
			if (i >= 1 && i < 5) expected.addTexturedQuad(material,i*12+3,11,0.5,0.75,0xABCDEF,0.4);
		}
		var sourceRevision=source._vertexDataRevision;
		Assert.isTrue(actual.addQuadRange(source,1,4,3,7)); compare(expected,actual);
		Assert.equals(sourceRevision,source._vertexDataRevision);
		var vertices=actual.numVertices, packets=actual.activePacketCount, revision=actual._vertexDataRevision;
		Assert.isFalse(actual.addQuadRange(source,-1,2)); Assert.isFalse(actual.addQuadRange(source,5,2));
		Assert.isFalse(actual.addQuadRange(source,2147483600,100));
		Assert.isFalse(actual.addQuadRange(actual,0,1)); Assert.equals(vertices,actual.numVertices);
		Assert.equals(packets,actual.activePacketCount); Assert.equals(revision,actual._vertexDataRevision);
		actual.trimToQuadCount(2); expected.trimToQuadCount(2); compare(expected,actual);
		actual.clear(); Assert.isTrue(actual.addQuadRange(source,0,6)); compare(source,actual);
		source.textureSmoothing=TextureSmoothing.BILINEAR;
		Assert.isFalse(actual.addQuadRange(source,0,1)); Assert.equals(24,actual.numVertices);
		actual.clear(); Assert.isTrue(actual.addQuadRange(source,0,6));
		for (i in 0...actual.activePacketCount) Assert.equals(TextureSmoothing.BILINEAR,actual.packetMeshes[i].textureSmoothing);
		actual.dispose(); expected.dispose(); source.dispose(); a.dispose(); b.dispose();
	}

	public function testContentTailTracksRepeatedGlyphOwnershipAndReusesStorage():Void {
		var a=Texture.fromColor(8,8,0xFFFFFF,1), b=Texture.fromColor(8,8,0xFFFFFF,1);
		var source=new GraphaxeTextMeshRenderer(), scratch=new GraphaxeTextMeshRenderer();
		source.addGlyph(a,0,0); source.addGlyph(b,10,0); source.addGlyph(a,20,0);
		Assert.isTrue(source.copyContentTailTo(scratch,2,12));
		Assert.isTrue(scratch.usesContentTexture(a)); Assert.isFalse(scratch.usesContentTexture(b));
		source.retainContentQuads(1); Assert.isFalse(source.usesContentTexture(b));
		Assert.isTrue(scratch.copyContentTailTo(source,0)); Assert.equals(2,source.contentQuadCount);
		Assert.floatEquals(12,source.primaryContentBatch.vertexData.rawData[33]);
		var data=scratch.primaryContentBatch.vertexData;
		scratch.clear(); source.copyContentTailTo(scratch,1); Assert.isTrue(data == scratch.primaryContentBatch.vertexData);
		source.retainContentQuads(0); Assert.isFalse(source.usesContentTexture(a));
		scratch.clear(); Assert.isFalse(scratch.usesContentTexture(a));
		scratch.dispose(); source.dispose(); a.dispose(); b.dispose();
	}
	static function compare(expected:MeshBatch, actual:MeshBatch):Void {
		compareMesh(expected, actual);
		Assert.equals(expected.activePacketCount, actual.activePacketCount);
		for (i in 0...expected.activePacketCount) compareMesh(expected.packetMeshes[i], actual.packetMeshes[i]);
	}
	static function compareMesh(expected:gx.display.Mesh, actual:gx.display.Mesh):Void {
		Assert.equals(expected.numVertices, actual.numVertices); Assert.equals(expected.numIndices, actual.numIndices);
		Assert.equals(expected.texture, actual.texture);
		Assert.isTrue(expected.material.canShareBatchMaterialWith(actual.material));
		for (i in 0...expected.numVertices * expected.vertexData.format.stride)
			Assert.floatEquals(expected.vertexData.rawData[i], actual.vertexData.rawData[i], 0.00001);
		for (i in 0...expected.numIndices) Assert.equals(expected.indexData.rawData[i], actual.indexData.rawData[i]);
		Assert.equals(expected.usesCanonicalQuadIndices(), actual.usesCanonicalQuadIndices());
	}
	public function testDirectQuadMatchesImageGeometryAndPackets():Void {
		var base = Texture.fromColor(64, 48, 0xFFFFFF, 1, new TextureOptions(2));
		var other = Texture.fromColor(64, 48, 0xFFFFFF, 1, new TextureOptions(2));
		var target = Texture.fromColor(64, 48, 0xFFFFFF, 1, new TextureOptions(2, false, true, false, false, true));
		var textures = [base, Texture.fromTexture(base, new Rectangle(2.1, 3.2, 8.3, 7.4), new Rectangle(-1.1, -2.2, 12, 13)),
			Texture.fromTexture(base, new Rectangle(4, 6, 5, 9), new Rectangle(-2, -3, 15, 17), true), other, target];
		var expected = new MeshBatch(), actual = new MeshBatch(), descriptor = new Material();
		var helper = new Image(base);
		for (i in 0...30) {
			var texture = textures[i % textures.length];
			descriptor.texture = texture;
			var x = i * 0.31, y = -i * 0.73, sx = i % 3 == 0 ? -0.63 : 1.13, sy = i % 4 == 0 ? 0.0 : -0.72;
			var color = 0x1256AE + i * 701, alpha = i % 2 == 0 ? 0.35 : 1.7;
			helper.texture = texture; helper.x = x; helper.y = y; helper.scaleX = sx; helper.scaleY = sy;
			helper.color = color; helper.alpha = alpha;
			Assert.isTrue(expected.addMeshAt(helper, -1, -1, null, helper.alpha));
			Assert.isTrue(actual.addTexturedQuad(descriptor, x, y, sx, sy, color, alpha));
		}
		compare(expected, actual);
		var e = expected.getLocalBounds(), a = actual.getLocalBounds();
		Assert.floatEquals(e.x, a.x); Assert.floatEquals(e.y, a.y); Assert.floatEquals(e.width, a.width); Assert.floatEquals(e.height, a.height);
		actual.trimToQuadCount(4); expected.trimToQuadCount(4); compare(expected, actual);
		actual.clear(); expected.clear(); descriptor.texture = base;
		Assert.isTrue(actual.addTexturedQuad(descriptor, 2, 3)); helper.texture = base; helper.x = 2; helper.y = 3;
		helper.scaleX = helper.scaleY = 1; helper.color = 0xFFFFFF; helper.alpha = 1; expected.addMeshAt(helper);
		compare(expected, actual);
		helper.dispose(); actual.dispose(); expected.dispose();
		for (texture in textures) texture.dispose(); target.dispose(); other.dispose();
	}
	public function testArrayViewsSdfAndMaterialBoundaries():Void {
		var a = Texture.fromColor(16,16,0xFFFFFF,1), b = Texture.fromColor(16,16,0xFFFFFF,1);
		var family = new gx.textures.TextureArrayFamily('direct-quad-test'); a.assignArrayFamily(family); b.assignArrayFamily(family);
		var expected = new MeshBatch(), actual = new MeshBatch(), material = new SDFMaterial();
		material.multiChannel = true; material.setupOutline(0.2, 0x543210, 0.7);
		material.textureSmoothing = TextureSmoothing.BILINEAR;
		var helper = new Image(a); helper.material = material.clone();
		for (i in 0...8) {
			var texture = i % 2 == 0 ? a : b;
			material.texture = texture; helper.material.copyFrom(material); helper.texture = texture;
			helper.x = i * 20; helper.y = 3; helper.color = 0x65D1BC; helper.scaleX = helper.scaleY = 0.8;
			helper.alpha = 0.4;
			expected.addMeshAt(helper, -1, -1, null, helper.alpha);
			Assert.isTrue(actual.addTexturedQuad(material, i * 20, 3, 0.8, 0.8, 0x65D1BC, 0.4));
		}
		compare(expected, actual); Assert.equals(8, actual.activePacketCount);
		material.softness = 0.31; Assert.isFalse(actual.canAddTexturedQuad(material));
		var count = actual.numVertices; Assert.isFalse(actual.addTexturedQuad(material,0,0)); Assert.equals(count,actual.numVertices);
		material.softness = 0.125; material.textureSmoothing = TextureSmoothing.NONE;
		Assert.isFalse(actual.canAddTexturedQuad(material));
		helper.dispose(); expected.dispose(); actual.dispose(); a.dispose(); b.dispose();
	}
	public function testCustomMaterialFallbackAndOpacity():Void {
		var texture = Texture.fromColor(8,8,0xFFFFFF,1), renderer = new GraphaxeTextMeshRenderer();
		renderer.addGlyph(texture, 2, 3, 1, 1, 0x66AACC, 0.4);
		@:privateAccess Assert.isNull(renderer._contentLayer.glyphHelper);
		Assert.floatEquals(0.4, renderer.primaryContentBatch.vertexData.getAlpha(0), 0.00001);
		var custom = new QuadCopyMaterial(); renderer.contentMaterial = custom;
		renderer.clear(); renderer.addGlyph(texture,4,5,1,1,0xFFFFFF,0.25);
		@:privateAccess Assert.notNull(renderer._contentLayer.glyphHelper); Assert.isTrue(QuadCopyMaterial.copies > 0);
		Assert.floatEquals(14, renderer.primaryContentBatch.vertexData.rawData[0]);
		Assert.floatEquals(0.25, renderer.primaryContentBatch.vertexData.getAlpha(0));
		renderer.contentMaterial = new SDFMaterial(); renderer.clear(); renderer.addGlyph(texture,2,3);
		var sdf:SDFMaterial = cast renderer.contentMaterial; sdf.softness = 0.42;
		renderer.clear(); renderer.addGlyph(texture,4,5);
		Assert.floatEquals(0.42, cast(renderer.primaryContentBatch.material,SDFMaterial).softness);
		renderer.clear(); texture.dispose(); renderer.addGlyph(texture,0,0);
		Assert.equals(0,renderer.contentQuadCount); Assert.isFalse(renderer.usesContentTexture(texture)); renderer.dispose();
	}
	public function testRejectionIsAtomicAndCapacityLimitIsExact():Void {
		var texture = Texture.fromColor(1,1,0xFFFFFF,1), material = new Material(texture), batch = new MeshBatch();
		Assert.isFalse(batch.addTexturedQuad(null,0,0)); Assert.isFalse(batch.addTexturedQuad(new Material(),0,0));
		Assert.isFalse(batch.addTexturedQuad(new QuadCopyMaterial(),0,0));
		Assert.isFalse(batch.addTexturedQuad(material,0,0,1,1,0xFFFFFF,1,cast 'invalid'));
		Assert.equals(0,batch.numVertices);
		var storage:lime.utils.Float32Array = null;
		for (i in 0...16383) Assert.isTrue(batch.addTexturedQuad(material,i,0));
		storage = batch.vertexData.rawData;
		Assert.equals(65532,batch.numVertices); Assert.equals(98298,batch.numIndices);
		// The number 65535 would mean "begin again" in WebGL 2
		Assert.equals(65531,batch.indexData.getIndex(batch.numIndices - 1));
		Assert.isFalse(batch.addTexturedQuad(material,0,0)); Assert.isTrue(storage == batch.vertexData.rawData);
		batch.trimToQuadCount(16382); Assert.isTrue(batch.addTexturedQuad(material,0,0));
		Assert.isFalse(batch.canAddTexturedQuad(material,BlendMode.ADD));
		batch.clear(); Assert.isTrue(batch.addTexturedQuad(material,0,0,1,1,0xFFFFFF,-0.5,BlendMode.ADD));
		Assert.equals(BlendMode.ADD,batch.blendMode); Assert.equals(0.0,batch.vertexData.getAlpha(0));
		texture.dispose(); Assert.isFalse(batch.addTexturedQuad(material,0,0)); batch.dispose();
	}

	public function testMixedMeshAppendAndTextGroupRollover():Void {
		var texture = Texture.fromColor(1,1,0xFFFFFF,1), material = new Material(texture);
		var image = new Image(texture), batch = new MeshBatch(), expected = new MeshBatch();
		batch.addMeshAt(image); expected.addMeshAt(image);
		Assert.isTrue(batch.addTexturedQuad(material,2,3)); image.x=2; image.y=3; expected.addMeshAt(image);
		image.x=4; image.y=5; batch.addMeshAt(image); expected.addMeshAt(image); compare(expected,batch);
		var group = new GraphaxeTextMeshRenderer();
		for (i in 0...16384) group.addGlyph(texture,i,0);
		@:privateAccess Assert.equals(2,group._contentLayer.activeBatchCount);
		Assert.equals(16384,group.contentQuadCount); Assert.equals(65532,group.primaryContentBatch.numVertices);
		group.retainContentQuads(16382); group.addGlyph(texture,0,0);
		@:privateAccess Assert.equals(1,group._contentLayer.activeBatchCount);
		group.addGlyph(texture,0,0);
		@:privateAccess Assert.equals(2,group._contentLayer.activeBatchCount);
		group.dispose(); batch.dispose(); expected.dispose(); image.dispose(); texture.dispose();
	}
}

private class QuadCopyMaterial extends Material {
	public static var copies = 0;
	public function new() super();
	public override function copyVertexDataToTarget(source:VertexData,target:VertexData,vertexID:Int,?transform:Matrix,alpha:Float=1):Void {
		copies++; super.copyVertexDataToTarget(source,target,vertexID,transform,alpha);
		for (i in vertexID...vertexID+source.numVertices) target.rawData[i*8] += 10;
	}
}
