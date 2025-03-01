package cases.text;

import gx.display.BitmapData;
import gx.display.Image;
import gx.display.MeshBatch;
import gx.text._internal.GraphaxeTextMeshRenderer;
import gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer;
import gx.textures.Texture;
import gx.rendering.VertexDataFormat;
import utest.Assert;
import utest.Test;

@:access(gx.display.MeshBatch)
@:access(gx.text._internal.GraphaxeTextMeshRenderer)
@:access(gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer)
class TextAppearanceTest extends Test {
    public function testRecolorKeepsMultiTexturePacketsAndAlpha():Void {
        var firstBitmap=new BitmapData(8,8,true,0xFFFFFFFF), secondBitmap=new BitmapData(8,8,true,0xFFFFFFFF);
        var first=Texture.fromBitmapData(firstBitmap), second=Texture.fromBitmapData(secondBitmap);
        var a=new Image(first), b=new Image(second), batch=new MeshBatch();
        a.alpha=0.25; b.alpha=0.75; b.x=20;
        batch.addMeshAt(a); batch.addMeshAt(b);
        Assert.equals(2,batch.activePacketCount);
        var packets=batch.packetMeshes.copy(), textureA=packets[0].texture, textureB=packets[1].texture;
        var indices=batch.indexData, vertices=batch.vertexData;
        var original=[for (i in 0...vertices.rawData.length) vertices.rawData[i]];
        var originalIndices=[for (i in 0...indices.numIndices) indices.rawData[i]];
        @:privateAccess var indexRevision=batch._indexDataRevision;
        batch.getLocalBounds(); batch.usesCanonicalQuadIndices();
        // Warm Mesh's own topology cache, not just MeshBatch's topology shortcut.
        batch.supportsFastQuadRendering();
        batch.setVertexColors(0x66AACC);
        @:privateAccess Assert.isFalse(batch._boundsDirty);
        @:privateAccess Assert.isFalse(batch._topologyDirty);
        Assert.equals(2,batch.activePacketCount); Assert.isTrue(packets[0] == batch.packetMeshes[0] && packets[1] == batch.packetMeshes[1]);
        Assert.isTrue(textureA == packets[0].texture && textureB == packets[1].texture);
        Assert.isTrue(indices == batch.indexData && vertices == batch.vertexData);
        @:privateAccess Assert.equals(indexRevision,batch._indexDataRevision);
        assertColor(batch,0x66AACC); for (packet in packets) assertColor(packet,0x66AACC);
        var colorOffset=vertices.format.requireAttribute(VertexDataFormat.ATTRIBUTE_COLOR).offset;
        for (v in 0...batch.numVertices) for (offset in 0...vertices.format.stride)
            if (offset < colorOffset || offset >= colorOffset+3) Assert.equals(original[v*vertices.format.stride+offset],vertices.rawData[v*vertices.format.stride+offset]);
        for (i in 0...indices.numIndices) Assert.equals(originalIndices[i],indices.rawData[i]);
        batch.setVertexColors(0); batch.setVertexColors(0xFFFFFF); assertColor(batch,0xFFFFFF);
        for (packet in packets) assertColor(packet,0xFFFFFF);
        batch.clear(); batch.setVertexColors(0x112233); Assert.equals(0,batch.activePacketCount);
        batch.addMeshAt(a); batch.addMeshAt(b); Assert.equals(2,batch.activePacketCount);
        assertColor(batch,0xFFFFFF); for (packet in batch.packetMeshes) assertColor(packet,0xFFFFFF);
        batch.dispose(); a.dispose(); b.dispose(); first.dispose(); second.dispose(); firstBitmap.dispose(); secondBitmap.dispose();
    }
    public function testSingleColorRendererLeavesSelectionAndBackgroundUntouched():Void {
        var bitmap=new BitmapData(8,8,true,0xFFFFFFFF), texture=Texture.fromBitmapData(bitmap);
        var renderer=new GraphaxeTextMeshRenderer();
        renderer.addGlyph(texture,2,3,1,1,0xFF0000,0.6);
        renderer.addOverlayRect(0,12,40,1,0xFF0000);
        renderer.addSelectionRect(0,0,40,16,0x112233,0.4);
        renderer.addBackgroundRect(0,0,40,16,0x334455);
        var selection=renderer._selectionLayer.primaryBatch, background=renderer._backgroundLayer.primaryBatch;
        renderer.setTextColor(0xAABBCC);
        assertColor(renderer.primaryContentBatch,0xAABBCC); assertColor(renderer._overlayLayer.primaryBatch,0xAABBCC);
        assertColor(selection,0x112233); assertColor(background,0x334455);
        renderer.dispose(); texture.dispose(); bitmap.dispose();
    }
    public function testRasterRendererRecolorsImagesUnderlinesAndMeshWithoutRetiringPages():Void {
        var bitmap=new BitmapData(8,8,true,0xFFFFFFFF), texture=Texture.fromBitmapData(bitmap);
        var renderer=new GraphaxeTextRenderer(100,40);
        renderer._textMeshLayer.addGlyph(texture,1,1);
        var image=new Image(texture), underline=new Image(texture);
        renderer._textImages.push(image); renderer._textLayer.addChild(image);
        renderer._underlineQuads.push(underline); renderer._underlineLayer.addChild(underline);
        renderer.showBorder(100,40,0xFF0000); renderer.showBackground(100,40,0x334455);
        renderer.recolorText(0xAABBCC);
        assertColor(renderer._textMeshLayer.primaryContentBatch,0xAABBCC);
        Assert.equals(0xAABBCC,image.color); Assert.equals(0xAABBCC,underline.color);
        Assert.equals(0x334455,renderer._backgroundQuad.color);
        Assert.equals(0xFF0000,renderer._borderQuads[0].color);
        Assert.isFalse(texture.data.disposed);
        renderer.disposeOwnedResources(); texture.dispose(); bitmap.dispose();
    }
    public function testRecolorPreservesSdfMaterialAndShaderParameters():Void {
        var bitmap=new BitmapData(8,8,true,0xFFFFFFFF), texture=Texture.fromBitmapData(bitmap);
        var renderer=new GraphaxeTextMeshRenderer(), sdf=new gx.rendering.SDFMaterial(0.2,0.4);
        sdf.multiChannel=true; sdf.mode=gx.rendering.SDFMaterial.MODE_OUTLINE; sdf.outerColor=0x223344;
        renderer.contentMaterial=sdf; renderer.addGlyph(texture,1,1);
        var batch=renderer.primaryContentBatch, material=batch.material, identity=batch.texture;
        renderer.setTextColor(0xAABBCC);
        Assert.isTrue(material == batch.material && identity == batch.texture);
        Assert.isOfType(material,gx.rendering.SDFMaterial);
        var actual:gx.rendering.SDFMaterial=cast material;
        Assert.floatEquals(0.2,actual.softness); Assert.floatEquals(0.4,actual.threshold);
        Assert.isTrue(actual.multiChannel); Assert.equals(gx.rendering.SDFMaterial.MODE_OUTLINE,actual.mode);
        Assert.equals(0x223344,actual.outerColor); assertColor(batch,0xAABBCC);
        renderer.dispose(); texture.dispose(); bitmap.dispose();
    }
    private function assertColor(mesh:gx.display.Mesh,color:Int):Void {
        var data=mesh.vertexData, offset=data.format.requireAttribute(VertexDataFormat.ATTRIBUTE_COLOR).offset;
        for (v in 0...mesh.numVertices) for (channel in 0...3)
            Assert.floatEquals(((color >> ((2-channel)*8)) & 255)/255.0,data.rawData[v*data.format.stride+offset+channel]);
    }
}
