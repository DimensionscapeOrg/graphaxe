package cases.text;

import gx.display.BitmapData;
import gx.display.Image;
import gx.display.MeshBatch;
import gx.text.RichTextFormat;
import gx.text._internal.GraphaxeTextMeshRenderer;
import gx.text._internal.TextTileset;
import gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer;
import gx.text.engine.GlyphRun;
import gx.text.engine.TextEngine;
import gx.text.engine.TextInlineAttachment;
import gx.text.layout.LayoutRun;
import gx.text.layout.LineBox;
import gx.text.layout.TextLayout;
import gx.textures.Texture;
import utest.Assert;
import utest.Test;

@:access(gx.display.MeshBatch)
@:access(gx.text._internal.GraphaxeTextMeshRenderer)
@:access(gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer)
@:access(gx.text.engine.TextInlineAttachment)
@:access(gx.text.engine.TextEngine)
@:access(gx.text.TextField)
@:access(gx.text._internal.renderer.TilemapTextRenderer)
class TextIncrementalTest extends Test {
	public function testPacketSafeQuadTrimmingAndReappend():Void {
		var bits = [new BitmapData(8,8,true,0xFFFFFFFF), new BitmapData(8,8,true,0xFFFFFFFF)];
		var textures = [for (bitmap in bits) Texture.fromBitmapData(bitmap)];
		var a = new Image(textures[0]), b = new Image(textures[1]), batch = new MeshBatch();
		a.x=3; b.x=15;
		batch.addMeshAt(a); batch.addMeshAt(b); batch.addMeshAt(b); batch.addMeshAt(a);
		var vertices=batch.vertexData, indices=batch.indexData, packets=batch.packetMeshes.copy(), raw=vertices.rawData;
		var original=[for (i in 0...vertices.rawData.length) vertices.rawData[i]];
		Assert.equals(3,batch.activePacketCount);
		batch.trimToQuadCount(3);
		Assert.equals(2,batch.activePacketCount); Assert.equals(12,batch.numVertices); Assert.equals(18,batch.numIndices);
		Assert.isTrue(vertices == batch.vertexData && indices == batch.indexData && packets[0] == batch.packetMeshes[0]);
		Assert.isTrue(raw == batch.vertexData.rawData);
		for (i in 0...12*vertices.format.stride) Assert.equals(original[i],vertices.rawData[i]);
		Assert.equals(4,packets[0].numVertices); Assert.equals(8,packets[1].numVertices); Assert.equals(0,packets[2].numVertices);
		batch.trimToQuadCount(2); Assert.equals(4,packets[1].numVertices);
		batch.addMeshAt(b); Assert.equals(2,batch.activePacketCount); Assert.equals(8,packets[1].numVertices);
		batch.trimToQuadCount(1); batch.addMeshAt(a);
		Assert.equals(1,batch.activePacketCount); Assert.equals(8,packets[0].numVertices);
		var before=batch.numVertices;
		Assert.raises(function() batch.trimToQuadCount(-1),gx.errors.RangeError);
		Assert.raises(function() batch.trimToQuadCount(2147483647),gx.errors.RangeError);
		Assert.equals(before,batch.numVertices);
		batch.trimToQuadCount(0); Assert.equals(0,batch.numVertices); Assert.equals(0,batch.activePacketCount);
		batch.addMeshAt(b); Assert.equals(textures[1],batch.texture); Assert.isTrue(batch.usesCanonicalQuadIndices());
		batch.indexData.rawData[0]=2; batch.setIndexDataChanged();
		// External geometry edits cannot be treated as canonical quad prefixes.
		@:privateAccess batch.canonicalQuadIndices=false;
		Assert.raises(function() batch.trimToQuadCount(1),gx.errors.StateError);
		batch.dispose(); a.dispose(); b.dispose(); for (texture in textures) texture.dispose(); for (bitmap in bits) bitmap.dispose();
	}

	public function testRetainedGeometryReleasesOnlyDiscardedTextureHandles():Void {
		var bitmap=new BitmapData(8,8,true,0xFFFFFFFF), base=Texture.fromBitmapData(bitmap);
		var first=Texture.fromTexture(base), second=Texture.fromTexture(base);
		var renderer=new GraphaxeTextMeshRenderer();
		renderer.addGlyph(first,0,0); renderer.addGlyph(second,10,0); renderer.addGlyph(first,20,0);
		renderer.retainContentQuads(1);
		Assert.equals(1,renderer.contentQuadCount); Assert.isTrue(renderer.usesContentTexture(first)); Assert.isFalse(renderer.usesContentTexture(second));
		renderer.addGlyph(second,30,0); Assert.equals(2,renderer.contentQuadCount); Assert.isTrue(renderer.usesContentTexture(second));
		renderer.retainContentQuads(0); Assert.isFalse(renderer.usesContentTexture(first)); Assert.isFalse(renderer.usesContentTexture(second));
		renderer.dispose(); first.dispose(); second.dispose(); base.dispose(); bitmap.dispose();
	}

	public function testLineGeometryReuseAndConservativeInvalidation():Void {
		var bitmap=new BitmapData(8,8,true,0xFFFFFFFF), tileset=new TextTileset(bitmap,[new gx.math.Rectangle(0,0,8,8)]);
		var id='incremental-attachment-test'; TextInlineAttachment._tilesetCache.set(id,tileset);
		var format=new RichTextFormat('Arial',12,0x66AACC,false,false,true);
		var layout=new TextLayout(new TextEngine(),200,100), renderer=new GraphaxeTextRenderer(200,100);
		function line(index:Int):LineBox {
			var attachment=new TextInlineAttachment('image',id,id,8,8);
			var run=new GlyphRun('\uFFFC',format,[],[],[],false,true,null,attachment);
			var result=new LineBox([LayoutRun.fromGlyphRun(run)],8,8,index,1,1,'\uFFFC',20,14,6,0,index,1);
			result.setPosition(2,index*20+2,index*20+16); return result;
		}
		layout.lineBoxes=[line(0),line(1),line(2)]; renderer.drawTextLayout(layout);
		Assert.equals(3,renderer._textMeshLayer.contentQuadCount); Assert.equals(3,renderer._lastEmittedQuadCount);
		var batch=renderer._textMeshLayer.primaryContentBatch, vertices=batch.vertexData, original=[for (i in 0...vertices.rawData.length) vertices.rawData[i]];
		var underline=renderer._underlineQuads[0];
		layout.lineBoxes[2]=line(2); renderer.drawTextLayout(layout,2);
		Assert.equals(2,renderer._lastReusedLineCount); Assert.equals(1,renderer._lastEmittedQuadCount);
		Assert.isTrue(batch == renderer._textMeshLayer.primaryContentBatch && vertices == batch.vertexData && underline == renderer._underlineQuads[0]);
		for (i in 0...8*vertices.format.stride) Assert.equals(original[i],vertices.rawData[i]);
		layout.lineBoxes[0].y++; renderer.drawTextLayout(layout,2); Assert.equals(0,renderer._lastReusedLineCount);
		renderer.setViewportSize(220,100); renderer.drawTextLayout(layout,2); Assert.equals(0,renderer._lastReusedLineCount);
		renderer.contentOffsetX=3; renderer.drawTextLayout(layout,2); Assert.equals(0,renderer._lastReusedLineCount);
		renderer.pixelSnapping=true; renderer.drawTextLayout(layout,2); Assert.equals(0,renderer._lastReusedLineCount);
		renderer.setTextureSmoothing(gx.textures.TextureSmoothing.BILINEAR); renderer.drawTextLayout(layout,2); Assert.equals(0,renderer._lastReusedLineCount);
		renderer.setEmbeddedFontRenderMode(gx.text.EmbeddedFontRenderMode.ATLAS_MSDF); renderer.drawTextLayout(layout,2); Assert.equals(0,renderer._lastReusedLineCount);
		var source:gx.text.engine.GlyphRun.GlyphRunStruct=cast layout.lineBoxes[0].runs[0].source;
		source.version++;
		renderer.drawTextLayout(layout,2); Assert.equals(0,renderer._lastReusedLineCount);
		renderer.clearUnderlineTiles(); renderer.drawTextLayout(layout,2); Assert.equals(0,renderer._lastReusedLineCount);
		layout.lineBoxes.pop(); renderer.drawTextLayout(layout,2); Assert.equals(2,renderer._lastReusedLineCount); Assert.equals(2,renderer._textMeshLayer.contentQuadCount);
		renderer.clearTextTiles(); renderer.drawTextLayout(layout,2); Assert.equals(0,renderer._lastReusedLineCount);
		layout.lineBoxes=[]; renderer.drawTextLayout(layout,2); Assert.equals(0,renderer._textMeshLayer.contentQuadCount);
		renderer.disposeOwnedResources(); TextInlineAttachment._tilesetCache.remove(id); bitmap.dispose();
	}

	#if cpp
	public function testNativePlainIncrementalAssignmentsMatchFreshFields():Void {
		var result=support.TextIncrementalOracle.run();
		Assert.isTrue(result.success,Std.string(result.details)); Assert.isTrue(result.assertions > 1000);
	}
	#end
}
