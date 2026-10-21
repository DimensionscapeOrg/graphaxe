package cases.text;

import gx.display.BitmapData;
import gx.text.BitmapCharLocation;
import gx.text.BitmapFont;
import gx.text.RichTextFormat;
import gx.text.TextField;
import gx.text.TextFormat;
import gx.text.TextOptions;
import gx.text._internal.GraphaxeTextMeshRenderer;
import gx.text.engine.GlyphRun;
import gx.text.engine.TextEngine;
import gx.text.engine.TextInlineAttachment;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureSmoothing;
import gx.utils.Align;
import utest.Assert;
import utest.Test;

@:access(gx.text.TextField)
@:access(gx.text.engine.TextEngine)
@:access(gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer)
@:access(gx.text._internal.GraphaxeTextMeshRenderer)
@:access(gx.display.MeshBatch)
class TextPresentationTest extends Test {
    public function testVectorGlyphsSampleBilinearUnlessSmoothingIsSet():Void {
        // Nearest sampling of a glyph quad at a fractional device position splits glyph rows.
        var field=new TextField(200,40,'folder passed',new TextFormat('_sans',14,0xFFFFFF,Align.LEFT,Align.TOP));
        Assert.equals(TextureSmoothing.NONE,field.textureSmoothing);
        Assert.equals(TextureSmoothing.BILINEAR,field.__vectorTextureSmoothing());
        field.textureSmoothing=TextureSmoothing.NONE;
        Assert.equals(TextureSmoothing.NONE,field.__vectorTextureSmoothing());
        field.textureSmoothing=TextureSmoothing.TRILINEAR;
        Assert.equals(TextureSmoothing.TRILINEAR,field.__vectorTextureSmoothing());
        field.dispose();
    }

    public function testRangeColorPreservesOtherPacketsAndAlpha():Void {
        var first=Texture.fromColor(8,8,0xFFFFFF,1), second=Texture.fromColor(8,8,0xFFFFFF,1);
        var renderer=new GraphaxeTextMeshRenderer();
        renderer.addGlyph(first,0,0,1,1,0x112233,0.5);
        renderer.addGlyph(second,8,0,1,1,0x445566,0.75);
        renderer.addGlyph(first,16,0,1,1,0x778899,1);
        var batch=renderer.primaryContentBatch;
        function color(data:gx.rendering.VertexData,vertex:Int):Int {
            var at=vertex*8+4;
            return Math.round(data.rawData[at]*255)<<16 | Math.round(data.rawData[at+1]*255)<<8 | Math.round(data.rawData[at+2]*255);
        }
        batch.setVertexColors(0xABCDEF,4,4);
        Assert.equals(0x112233,color(batch.vertexData,0));
        Assert.equals(0xABCDEF,color(batch.vertexData,4));
        Assert.equals(0x778899,color(batch.vertexData,8));
        Assert.floatEquals(0.75,batch.vertexData.getAlpha(4));
        Assert.equals(0x112233,color(batch.packetMeshes[0].vertexData,0));
        Assert.equals(0xABCDEF,color(batch.packetMeshes[1].vertexData,0));
        Assert.equals(0x778899,color(batch.packetMeshes[2].vertexData,0));
        Assert.raises(function() batch.setVertexColors(0,-1,4));
        Assert.raises(function() batch.setVertexColors(0,9,4));
        renderer.dispose(); first.dispose(); second.dispose();
    }
    public function testBitmapContentRetainsUnaffectedQuads():Void {
        var texture=Texture.fromColor(8,8,0xFFFFFF,1), font=new PresentationBitmapFont(texture), id='bitmap-reuse-test';
        TextField.registerBitmapFont(font,id);
        var field=new TextField(200,60,'AAAAA',new TextFormat(id,8,0x112233,Align.LEFT,Align.TOP));
        var batch=field._renderer.primaryContentBatch, vertices=batch.vertexData;
        field.text='AAAAAA';
        Assert.equals(5,field._bitmapGeometry.retainedQuads);
        Assert.isTrue(vertices == batch.vertexData);
        var reference=new TextField(200,60,'AAAAAA',new TextFormat(id,8,0x112233,Align.LEFT,Align.TOP));
        for (i in 0...batch.numVertices*8) Assert.equals(reference._renderer.primaryContentBatch.vertexData.rawData[i],batch.vertexData.rawData[i]);
        field.text=''; Assert.equals(0,field._renderer.contentQuadCount);
        field.text='AAA'; Assert.equals(0,field._bitmapGeometry.retainedQuads);
        reference.dispose(); field.dispose(); TextField.unregisterBitmapFont(id); texture.dispose();
    }
	public function testAttachmentSamplerUsesRedrawAndUniformTintAvoidsArtwork():Void {
		var engine=new TextEngine(), format=new RichTextFormat('Arial',12,0x112233);
		var attachment=new TextInlineAttachment('image','presentation-art','presentation-art',8,8), unit='\uFFFC'.length;
		engine.setFormattedText('\uFFFC',[new gx.text.engine.TextFormattedSlice('\uFFFC',format,attachment)]);
		engine.consumeContentDirtyInfo();
		engine.setSpan(new RichTextFormat(null,null,0x445566),0,unit);
		Assert.isNull(engine.__consumeUniformColorChange()); Assert.notNull(engine.consumeContentDirtyInfo());
		var renderer=new gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer(80,30);
		var texture=Texture.fromColor(8,8,0xFFFFFF,1);
		renderer._textMeshLayer.addGlyph(texture,0,0,1,1,0xFFFFFF,1,TextureSmoothing.BILINEAR);
		renderer._hasAttachments=true;
		var batch=renderer._textMeshLayer.primaryContentBatch;
		renderer.setTextureSmoothing(TextureSmoothing.BILINEAR); renderer.setTextureSmoothing(TextureSmoothing.NONE);
		Assert.isTrue(renderer.textureSmoothingRequiresRedraw);
		Assert.equals(TextureSmoothing.BILINEAR,batch.textureSmoothing);
		renderer.clearTextTiles(); Assert.isFalse(renderer.textureSmoothingRequiresRedraw);
		renderer.disposeOwnedResources(); texture.dispose();
	}
    public function testWholeDocumentColorKeepsShapedRunsAndInsertionDefault():Void {
        var engine=new TextEngine(), format=engine.getDefaultFormat().cloneResolved();
        format.color=0x112233;
        var run=new GlyphRun('abc',format,[],[],[],false,false);
        engine._text='abc'; engine._replaceDocumentRootRuns(format,[run],3); engine._markContentDirty();
        var paragraphs=engine.getParagraphs(), defaultColor=engine.getDefaultFormat().color, version=run.version;
        engine.consumeContentDirtyInfo(); engine.setSelection(0,2);
        for (i in 0...50) engine.setSpan(new RichTextFormat(null,null,i%2 == 0 ? 0 : 0x445566),0,3);
        Assert.equals(0x445566,run.format.color); Assert.equals(version,run.version);
        Assert.isTrue(paragraphs == engine.getParagraphs()); Assert.isTrue(run == engine.spanTree.last.lastSegment.runs[0]);
        Assert.equals(defaultColor,engine.getDefaultFormat().color); Assert.isNull(engine.consumeContentDirtyInfo());
        Assert.equals(0,engine.getSelectionBeginIndex()); Assert.equals(2,engine.getSelectionEndIndex());
        Assert.equals(0x445566,engine.__consumeUniformColorChange()); Assert.isNull(engine.__consumeUniformColorChange());
    }

    public function testMsdfFilteringOverrideIsPreservedWithoutGeometryRebuild():Void {
        var bitmap=new BitmapData(8,8,true,0xFFFFFFFF), texture=Texture.fromBitmapData(bitmap);
        var renderer=new gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer(80,30);
        renderer._textMeshLayer.addGlyph(texture,0,0,1,1,0xFFFFFF,1,TextureSmoothing.BILINEAR);
        renderer._embeddedMsdfRenderingActive=true;
        var batch=renderer._textMeshLayer.primaryContentBatch, vertices=batch.vertexData;
        renderer.setTextureSmoothing(TextureSmoothing.BILINEAR); renderer.setTextureSmoothing(TextureSmoothing.NONE);
        Assert.equals(TextureSmoothing.BILINEAR,batch.textureSmoothing); Assert.isTrue(vertices == batch.vertexData);
        renderer.disposeOwnedResources(); texture.dispose(); bitmap.dispose();
    }

    public function testBitmapBorderAndSamplerChangesPreserveArrangementAndGeometry():Void {
        var bitmap=new BitmapData(8,8,true,0xFFFFFFFF), texture=Texture.fromBitmapData(bitmap);
        var font=new PresentationBitmapFont(texture), id='presentation-test';
        TextField.registerBitmapFont(font,id);
        var field=new TextField(200,60,'AAA',new TextFormat(id,8,0x112233,Align.LEFT,Align.TOP));
        var renderer=field._renderer, batch=renderer.primaryContentBatch;
        var original=[for (i in 0...batch.vertexData.rawData.length) batch.vertexData.rawData[i]], indices=[for (i in 0...batch.indexData.rawData.length) batch.indexData.rawData[i]];
        var bounds=field.textBounds.clone(), before=font.arrangements, revision=batch._vertexDataRevision;
        for (i in 0...100) {
            field.border=i % 2 == 0;
            field.textureSmoothing=i % 2 == 0 ? TextureSmoothing.BILINEAR : TextureSmoothing.NONE;
        }
        Assert.equals(before,font.arrangements); Assert.equals(revision,batch._vertexDataRevision);
        Assert.isTrue(batch == renderer.primaryContentBatch);
        Assert.same(original,[for (i in 0...batch.vertexData.rawData.length) batch.vertexData.rawData[i]]); Assert.same(indices,[for (i in 0...batch.indexData.rawData.length) batch.indexData.rawData[i]]);
        Assert.equals(bounds.x,field.textBounds.x); Assert.equals(bounds.width,field.textBounds.width);
        Assert.equals(0,renderer._overlayLayer.quadCount);
        field.border=true; Assert.equals(4,renderer._overlayLayer.quadCount);
        field.border=true; Assert.equals(4,renderer._overlayLayer.quadCount);
        field.width=220; Assert.equals(before+1,font.arrangements); Assert.equals(4,renderer._overlayLayer.quadCount);
        field.format.size=16; Assert.equals(before+2,font.arrangements);
        field.dispose(); TextField.unregisterBitmapFont(id); texture.dispose(); bitmap.dispose();
    }

    public function testSamplerChangesPreservePacketsTexturesAndSdfParameters():Void {
        var bits=[new BitmapData(8,8,true,0xFFFFFFFF),new BitmapData(8,8,true,0xFFFFFFFF)];
        var textures=[for (bit in bits) Texture.fromBitmapData(bit)];
        var renderer=new GraphaxeTextMeshRenderer(), sdf=new gx.rendering.SDFMaterial(0.2,0.4);
        sdf.mode=gx.rendering.SDFMaterial.MODE_OUTLINE; sdf.outerColor=0x223344;
        renderer.contentMaterial=sdf;
        renderer.addGlyph(textures[0],0,0); renderer.addGlyph(textures[1],12,0);
        var batch=renderer.primaryContentBatch, vertices=batch.vertexData, indices=batch.indexData, packets=batch.packetMeshes.copy();
        var raw=[for (i in 0...vertices.rawData.length) vertices.rawData[i]], revision=batch._vertexDataRevision;
        Assert.equals(2,batch.activePacketCount);
        renderer.contentSmoothing=TextureSmoothing.BILINEAR;
        batch.syncPacketPresentation();
        Assert.isTrue(vertices == batch.vertexData && indices == batch.indexData);
        Assert.equals(revision,batch._vertexDataRevision); Assert.same(raw,[for (i in 0...vertices.rawData.length) vertices.rawData[i]]);
        for (i in 0...2) {
            Assert.isTrue(packets[i] == batch.packetMeshes[i]); Assert.isTrue(textures[i] == packets[i].texture);
            Assert.equals(TextureSmoothing.BILINEAR,packets[i].textureSmoothing);
            var material:gx.rendering.SDFMaterial=cast packets[i].material;
            Assert.floatEquals(0.2,material.softness); Assert.floatEquals(0.4,material.threshold);
            Assert.equals(0x223344,material.outerColor); Assert.equals(gx.rendering.SDFMaterial.MODE_OUTLINE,material.mode);
        }
        renderer.addGlyph(textures[1],24,0); Assert.equals(2,batch.activePacketCount);
        renderer.dispose(); for (texture in textures) texture.dispose(); for (bit in bits) bit.dispose();
    }

    public function testEquivalentRichOverlaysPreserveSpansRunsParagraphsAndSelection():Void {
        var engine=new TextEngine(), format=new RichTextFormat('Arial',12,0x112233);
        var a=new TextInlineAttachment('image','a','a',8,8), b=new TextInlineAttachment('image','b','b',8,8);
        engine.setFormattedText('\uFFFC\uFFFC',[
            new gx.text.engine.TextFormattedSlice('\uFFFC',format,a), new gx.text.engine.TextFormattedSlice('\uFFFC',format,b)
        ]);
        var unit='\uFFFC'.length, total=unit*2;
        engine.setSelection(0,total); var paragraphs=engine.getParagraphs(); engine.consumeContentDirtyInfo();
        var spans=[for (i in 0...engine.spanTree.length) engine.spanTree.get(i)];
        var runs=[for (span in spans) for (segment in span.segments) for (run in segment.runs) run];
        var updates=0; engine.onUpdate.add(function() updates++);
        for (i in 0...100) engine.setSpan(new RichTextFormat(null,null,0x112233),0,total);
        engine.setSpan(new RichTextFormat(null,null,0x112233),unit,total);
        Assert.equals(0,updates); Assert.isNull(engine.consumeContentDirtyInfo());
        Assert.isTrue(paragraphs == engine.getParagraphs()); Assert.equals(spans.length,engine.spanTree.length);
        var at=0;
        for (i in 0...spans.length) {
            Assert.isTrue(spans[i] == engine.spanTree.get(i));
            for (segment in spans[i].segments) for (run in segment.runs) Assert.isTrue(runs[at++] == run);
        }
        Assert.equals(0,engine.getSelectionBeginIndex()); Assert.equals(total,engine.getSelectionEndIndex());
        engine.setSpan(new RichTextFormat(null,null,0x445566),unit,total);
        Assert.equals(1,updates); Assert.notNull(engine.consumeContentDirtyInfo());
        Assert.equals(0x112233,engine.getTextFormatRange(0,unit).color);
        Assert.equals(0x445566,engine.getTextFormatRange(unit,total).color);
    }

    public function testEquivalentOptionsAndDefaultFormatsDoNotInvalidate():Void {
        var options=new TextOptions(), changes=0;
        options.addEventListener(gx.events.Event.CHANGE,function(_) changes++);
        for (i in 0...100) options.copyFrom(options.clone());
        Assert.equals(0,changes); var changed=options.clone(); changed.wordWrap=false; options.copyFrom(changed); Assert.equals(1,changes);
        var engine=new TextEngine(), format=engine.getDefaultFormat().cloneResolved();
        var root=engine.spanTree.last, original=engine._defaultFormat;
        engine.setDefaultFormat(format); Assert.isTrue(original == engine._defaultFormat && root == engine.spanTree.last);
        format.color=0xFFFFFF; engine.setDefaultFormat(format); Assert.equals(0xFFFFFF,engine.getDefaultFormat().color);
    }

    public function testExplicitArrayTailTrimNeverMovesLiveLayersOrInteriorHoles():Void {
        var bits=[for (i in 0...4) new BitmapData(8,8,true,0xFFFFFFFF)];
        var textures=[for (bit in bits) Texture.fromBitmapData(bit)], family=new TextureArrayFamily('tail-trim-test');
        family.addTexture(textures[0],0); family.addTexture(textures[1],2); family.addTexture(textures[2],7);
        Assert.equals(0,family.trimEmptyTail());
        family.removeTexture(textures[2]); Assert.equals(8,family.layerCount);
        Assert.equals(5,family.trimEmptyTail()); Assert.equals(3,family.layerCount);
        Assert.equals(2,textures[1].data.arrayFamilyLayer); Assert.isNull(family.getTextureDataAt(1));
        Assert.equals(1,family.addTexture(textures[3]));
        family.removeTexture(textures[1]); Assert.equals(1,family.trimEmptyTail());
        Assert.equals(1,textures[3].data.arrayFamilyLayer); Assert.equals(0,family.trimEmptyTail());
        family.removeTexture(textures[3]); family.removeTexture(textures[0]); Assert.equals(2,family.trimEmptyTail());
        Assert.equals(0,family.layerCount); Assert.isFalse(textures[0].data.disposed);
        Assert.equals(0,family.addTexture(textures[0]));
        family.dispose(); for (texture in textures) texture.dispose(); for (bit in bits) bit.dispose();
    }
}

private class PresentationBitmapFont extends BitmapFont {
    public var arrangements=0;
    public function new(texture:Texture) {
        super(texture,Xml.parse('<font><info face="Presentation" size="8"/><common lineHeight="8" base="8"/><chars count="1"><char id="65" x="0" y="0" width="8" height="8" xoffset="0" yoffset="0" xadvance="8"/></chars></font>').firstElement());
    }
    override public function arrangeChars(width:Float,height:Float,text:String,format:TextFormat,?options:Dynamic):Array<BitmapCharLocation> {
        arrangements++; return super.arrangeChars(width,height,text,format,options);
    }
}
