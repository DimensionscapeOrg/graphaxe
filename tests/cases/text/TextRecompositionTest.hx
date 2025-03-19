package cases.text;

import gx.display.BitmapData;
import gx.events.Event;
import gx.text.BitmapFont;
import gx.text.BitmapCharLocation;
import gx.text.TextField;
import gx.text.TextFormat;
import gx.textures.Texture;
import gx.rendering.VertexDataFormat;
import gx.utils.Align;
import utest.Assert;
import utest.Test;

class TextRecompositionTest extends Test {
    public function testEquivalentCopiesDoNotNotifyButEveryChangedPropertyDoes():Void {
        var source=new TextFormat('Body',12,0x112233,Align.LEFT,Align.TOP), target=source.clone(), count=0;
        target.addEventListener(Event.CHANGE,function(_) count++);
        target.copyFrom(target); target.copyFrom(source); Assert.equals(0,count);
        var mutations:Array<TextFormat->Void> = [f -> f.font='Other', f -> f.size=16, f -> f.color=0x223344,
            f -> f.bold=true, f -> f.italic=true, f -> f.underline=true, f -> f.kerning=false,
            f -> f.leading=3, f -> f.letterSpacing=1.25, f -> f.horizontalAlign=Align.RIGHT,
            f -> f.verticalAlign=Align.BOTTOM];
        for (mutation in mutations) {
            var before=count; mutation(source); target.copyFrom(source);
            Assert.equals(before+1,count); Assert.isTrue(target.matches(source));
            target.copyFrom(source); Assert.equals(before+1,count);
        }
        var before=count; source.bold=null; target.copyFrom(source); Assert.equals(before+1,count); Assert.isNull(target.bold);
    }
    public function testEquivalentSetToUsesNormalizedValuesAndPreservesOtherProperties():Void {
        var format=new TextFormat('Body',12,0x112233,Align.LEFT,Align.TOP), count=0;
        format.bold=true; format.letterSpacing=2;
        format.addEventListener(Event.CHANGE,function(_) count++);
        format.setTo('Body',12.1,0x112233,'left','top'); Assert.equals(0,count);
        format.setTo('Body',12.6,0x112233,Align.LEFT,Align.TOP); Assert.equals(1,count); Assert.equals(13,format.size);
        Assert.isTrue(format.bold); Assert.equals(2.0,format.letterSpacing);
        format.setTo('Body',13,0x112233,Align.LEFT,Align.TOP); Assert.equals(1,count);
        format.setTo('Body',13,0x112233,Align.RIGHT,Align.TOP); Assert.equals(2,count);
        format.setTo('Body',13,0x112233,Align.RIGHT,Align.BOTTOM); Assert.equals(3,count);
    }
    public function testEquivalentFormatsDoNotRebuildFieldGeometry():Void {
        var bitmap=new BitmapData(8,8,true,0xFFFFFFFF), texture=Texture.fromBitmapData(bitmap);
        var font=new CountingBitmapFont(texture);
        TextField.registerBitmapFont(font,'recomposition-test');
        var field:TextField=null;
        try {
            field=new TextField(200,80,'AAA',new TextFormat('recomposition-test',8,0x112233,Align.LEFT,Align.TOP));
            var before=font.compositions, bounds=field.textBounds.clone();
            field.format=field.format.clone(); field.format.copyFrom(field.format.clone());
            field.format.setTo('recomposition-test',8,0x112233,'left','top');
            field.text=field.text; field.width=field.width; field.height=field.height;
            Assert.equals(before,font.compositions);
            Assert.equals(bounds.x,field.textBounds.x); Assert.equals(bounds.width,field.textBounds.width);
            field.format.color=0x223344; Assert.equals(before,font.compositions);
            field.format.color=0x223344; Assert.equals(before,font.compositions);
            field.text='AA'; Assert.equals(before+1,font.compositions);
            field.width=180; Assert.equals(before+2,font.compositions);
            Assert.isTrue(field.textBounds.width > 0);
        } catch (error:Dynamic) {
            if (field != null) field.dispose(); TextField.unregisterBitmapFont('recomposition-test');
            texture.dispose(); bitmap.dispose(); throw error;
        }
        field.dispose(); TextField.unregisterBitmapFont('recomposition-test'); texture.dispose(); bitmap.dispose();
    }
    public function testInvalidSetToDoesNotPartiallyChangeTheFormat():Void {
        var format=new TextFormat('Body',12,0x112233,Align.LEFT,Align.TOP), before=format.clone(), count=0;
        format.addEventListener(Event.CHANGE,function(_) count++);
        Assert.raises(function() format.setTo('Other',24,0x223344,'right','left'),gx.errors.ArgumentError);
        Assert.isTrue(format.matches(before)); Assert.equals(0,count);
    }
    public function testGroupedFormatUpdatesAreNestedAndNotifyOnlyNetChanges():Void {
        var format=new TextFormat('Body',12,0x112233,Align.LEFT,Align.TOP), count=0;
        format.addEventListener(Event.CHANGE,function(event) { count++; Assert.isNull(event.data); });
        format.beginUpdate(); format.size=16; format.bold=true;
        format.beginUpdate(); format.color=0xFFFFFF; format.endUpdate(); Assert.equals(0,count);
        format.endUpdate(); Assert.equals(1,count);
        format.update(function(f) { f.size=24; f.color=0; f.size=16; f.color=0xFFFFFF; });
        Assert.equals(1,count);
        var copy=format.clone(); copy.size=20; copy.italic=true;
        format.update(function(f) { f.copyFrom(copy); f.setTo('Body',18,0xAABBCC,'right','bottom'); });
        Assert.equals(2,count); Assert.equals(18,format.size); Assert.isTrue(format.italic);
        Assert.raises(function() format.endUpdate(),gx.errors.StateError);
        Assert.raises(function() format.update(null),gx.errors.ArgumentError);
        format.color=0x445566; Assert.equals(3,count);
    }
    public function testThrowingGroupedEditsCommitOnceAndDoNotLeaveNotificationsLocked():Void {
        var format=new TextFormat('Body',12,0), count=0;
        format.addEventListener(Event.CHANGE,function(_) count++);
        Assert.raises(function() format.update(function(f) { f.size=18; f.bold=true; throw new gx.errors.ArgumentError('probe'); }),gx.errors.ArgumentError);
        Assert.equals(1,count); Assert.equals(18,format.size); Assert.isTrue(format.bold);
        format.size=20; Assert.equals(2,count);
        format.beginUpdate();
        Assert.raises(function() format.update(function(f) { f.color=0xFFFFFF; throw new gx.errors.ArgumentError('probe'); }),gx.errors.ArgumentError);
        Assert.equals(2,count); format.endUpdate(); Assert.equals(3,count);
        var reentrant=0;
        format.addEventListener(Event.CHANGE,function(_) {
            if (reentrant++ == 0) format.update(function(f) f.italic=true);
        });
        format.update(function(f) f.size=22); Assert.equals(5,count); Assert.isTrue(format.italic);
    }
    public function testGroupedGeometryChangesArrangeOnceAndRestoredGeometryRecolorsOnly():Void {
        withField(function(field,font) {
            var before=font.compositions;
            field.format.update(function(f) { f.size=16; f.letterSpacing=2; f.leading=3; f.horizontalAlign=Align.RIGHT; f.color=0xFFFFFF; });
            Assert.equals(before+1,font.compositions);
            var bounds=field.textBounds.clone();
            field.format.update(function(f) { f.size=24; f.size=16; f.color=0x112233; });
            Assert.equals(before+1,font.compositions);
            Assert.equals(bounds.x,field.textBounds.x); Assert.equals(bounds.width,field.textBounds.width);
            field.format.update(function(f) { f.color=0; f.color=0x112233; }); Assert.equals(before+1,font.compositions);
            field.setRequiresRecomposition(); Assert.equals(before+2,font.compositions);
        });
    }
    public function testColorChangesKeepBuffersPositionsUvsIndicesAndBorderGeometry():Void {
        withField(function(field,font) {
            field.border=true;
            @:privateAccess var renderer=field._renderer;
            var batch=renderer.primaryContentBatch, vertices=batch.vertexData, indices=batch.indexData;
            var original=[for (i in 0...vertices.rawData.length) vertices.rawData[i]];
            var topology=[for (i in 0...indices.rawData.length) indices.rawData[i]], bounds=field.textBounds.clone();
            var colorOffset=vertices.format.requireAttribute(VertexDataFormat.ATTRIBUTE_COLOR).offset;
            var stride=vertices.format.stride, before=font.compositions;
            @:privateAccess var overlay=renderer._overlayLayer.primaryBatch;
            var borderVertices=overlay.numVertices;
            for (i in 0...500) field.format.color=i % 2 == 0 ? 0 : 0xAABBCC;
            Assert.equals(before,font.compositions);
            Assert.isTrue(batch == renderer.primaryContentBatch && vertices == batch.vertexData && indices == batch.indexData);
            Assert.equals(bounds.x,field.textBounds.x); Assert.equals(bounds.width,field.textBounds.width);
            for (vertex in 0...batch.numVertices) for (offset in 0...stride) {
                var at=vertex*stride+offset;
                if (offset >= colorOffset && offset < colorOffset+3) {
                    var channel=[0xAA,0xBB,0xCC][offset-colorOffset]/255.0;
                    Assert.floatEquals(channel,vertices.rawData[at]);
                } else Assert.equals(original[at],vertices.rawData[at]);
            }
            for (index in 0...indices.numIndices) Assert.equals(topology[index],indices.rawData[index]);
            Assert.equals(borderVertices,overlay.numVertices);
            field.format.color=null; Assert.equals(before,font.compositions);
            Assert.equals(0.0,vertices.rawData[colorOffset]);
            var copy=field.format.clone(); copy.color=0x112233; field.format=copy;
            Assert.equals(before,font.compositions); Assert.floatEquals(0x11/255.0,vertices.rawData[colorOffset]);
            field.format.setTo(copy.font,copy.size,0x223344,copy.horizontalAlign,copy.verticalAlign);
            Assert.equals(before,font.compositions); Assert.floatEquals(0x22/255.0,vertices.rawData[colorOffset]);
        });
    }
    public function testFieldChangesDuringBatchNeverComposeTemporaryStyles():Void {
        withField(function(field,font) {
            var original=field.textBounds.width;
            field.format.beginUpdate(); field.format.size=32;
            field.width=180; Assert.equals(original,field.textBounds.width);
            field.format.size=8; field.format.endUpdate();
            Assert.equals(original,field.textBounds.width);
            field.format.beginUpdate(); field.format.size=16;
            field.text='AA'; var committed=field.textBounds.width;
            field.format.endUpdate(); Assert.equals(committed*2,field.textBounds.width);
            field.format.beginUpdate(); field.format.size=32; field.width=160; field.format.size=16; field.format.color=0xFFFFFF;
            var before=font.compositions; field.format.endUpdate(); Assert.equals(before,font.compositions);
        });
    }
    public function testUiLabelsKeepColorOnlyValidationOffTheLayoutPath():Void {
        withField(function(_,font) {
            var label=new gx.ui.Label('AAA',false);
            label.textFormat=new TextFormat('recomposition-group-test',8,0x112233,Align.LEFT,Align.TOP);
            label.validate();
            var before=font.compositions, width=label.width, height=label.height;
            label.textFormat.color=0xFFFFFF; label.validate(); label.invalidate(); label.validate();
            Assert.equals(before,font.compositions); Assert.equals(width,label.width); Assert.equals(height,label.height);
            label.text='AA'; label.validate(); Assert.equals(before+1,font.compositions); Assert.isTrue(label.width < width);
            label.setSize(160,40); label.validate(); before=font.compositions;
            label.textFormat.color=0x112233; label.validate(); Assert.equals(before,font.compositions);
            Assert.equals(160.0,label.width); Assert.equals(40.0,label.height);
            label.textFormat.update(function(f) { f.size=16; f.leading=3; f.letterSpacing=2; }); label.validate();
            Assert.equals(before+1,font.compositions);
            label.resetSize(); label.validate(); var measured=label.width; Assert.isTrue(measured > 0);
            label.textFormat.color=0; label.validate(); Assert.equals(measured,label.width);
            label.autoSize=gx.text.TextFieldAutoSize.NONE; label.validate(); Assert.equals(1.0,label.width); Assert.equals(1.0,label.height);
            label.dispose();
        });
    }
    private function withField(test:TextField->CountingBitmapFont->Void):Void {
        var bitmap=new BitmapData(8,8,true,0xFFFFFFFF), texture=Texture.fromBitmapData(bitmap), font=new CountingBitmapFont(texture);
        TextField.registerBitmapFont(font,'recomposition-group-test');
        var field:TextField=null;
        try {
            field=new TextField(200,80,'AAA',new TextFormat('recomposition-group-test',8,0x112233,Align.LEFT,Align.TOP));
            test(field,font);
        } catch (error:Dynamic) {
            if (field != null) field.dispose(); TextField.unregisterBitmapFont('recomposition-group-test');
            texture.dispose(); bitmap.dispose(); throw error;
        }
        field.dispose(); TextField.unregisterBitmapFont('recomposition-group-test'); texture.dispose(); bitmap.dispose();
    }
}

private class CountingBitmapFont extends BitmapFont {
    public var compositions:Int=0;
    public function new(texture:Texture) {
        super(texture,Xml.parse('<font><info face="Recomposition" size="8"/><common lineHeight="8" base="8"/><chars count="1"><char id="65" x="0" y="0" width="8" height="8" xoffset="0" yoffset="0" xadvance="8"/></chars></font>').firstElement());
    }
    override public function arrangeChars(width:Float,height:Float,text:String,format:TextFormat,?options:Dynamic):Array<BitmapCharLocation> {
        compositions++; return super.arrangeChars(width,height,text,format,options);
    }
}
