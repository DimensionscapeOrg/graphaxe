package support;

import gx.text.BitmapFont;
import gx.text.RichTextField;
import gx.text.RichTextFormat;
import gx.text.TextField;
import gx.text.TextFormat;
import gx.textures.TextureSmoothing;
import gx.display.Sprite;

/** Initialized app tests; synthetic probes do not participate in rendering or account state. */
@:access(gx.text.TextField)
@:access(gx.text.RichTextField)
@:access(gx.text.engine.TextEngine)
@:access(gx.text._internal.GraphaxeTextMeshRenderer)
@:access(gx.text._internal.renderer.TilemapTextRenderer)
@:access(gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer)
class TextPresentationOracle {
    var assertions=0;
    var failures:Array<String>=[];
    function new() {}
    function check(value:Bool,label:String):Void { assertions++; if (!value && failures.length < 20) failures.push(label); }
    function geometry(field:RichTextField):Array<Float> {
        var batch=field._tilemapTextRenderer._renderer._textMeshLayer.primaryContentBatch;
        return [for (i in 0...batch.numVertices*batch.vertexData.format.stride) batch.vertexData.rawData[i]];
    }
    function checkGeometry(actual:Array<Float>,expected:Array<Float>,colorOnly:Bool):Void {
        check(actual.length == expected.length,'geometry length');
        for (i in 0...Std.int(Math.min(actual.length,expected.length))) {
            // Standard vertices: x/y/u/v/r/g/b/a. Uniform RGB edits do not change alpha.
            if (colorOnly && i%8 >= 4 && i%8 < 7) continue;
            check(actual[i] == expected[i],'geometry '+i+' expected '+expected[i]+' actual '+actual[i]);
        }
    }
    public static function run():Dynamic {
        var oracle=new TextPresentationOracle();
        var rich:RichTextField=null, plain:TextField=null, bitmap:TextField=null;
        var timings:Array<Dynamic>=[];
        try {
            rich=new RichTextField(); rich.width=420; rich.height=140;
            rich.defaultTextFormat=new RichTextFormat('Arial',20,0x89CFE5,false,false,true);
            rich.wordWrap=true;
            rich.text='AVATAR fi ffi e\u0301\nMixed bold and italic glyphs / שלום مرحبا';
            rich.setTextFormat(new RichTextFormat(null,null,0xFFAA99,true),0,6);
            rich.setTextFormat(new RichTextFormat(null,null,0xCC99FF,null,true),20,28);
            rich.__flushVisualUpdate();
            var lines=rich._textLayout.lineBoxes, firstLine=lines[0], initial=oracle.geometry(rich);
            var firstRun=rich._textEngine.spanTree.get(0).segments[0].runs[0], version=firstRun.version;
            var defaultColor=rich._textEngine.getDefaultFormat().color;
            rich.setSelection(1,5);
            for (i in 0...100) rich.setTextFormat(new RichTextFormat(null,null,i%2 == 0 ? 0x112233 : 0x65E5B0));
            oracle.check(!rich._layoutDirty && !rich._textVisualDirty,'uniform color does not invalidate layout/geometry');
            oracle.check(lines == rich._textLayout.lineBoxes && firstLine == rich._textLayout.lineBoxes[0],'line identity');
            oracle.check(firstRun == rich._textEngine.spanTree.get(0).segments[0].runs[0] && version == firstRun.version,'shaped run identity/version');
            oracle.check(defaultColor == rich._textEngine.getDefaultFormat().color,'insertion default preserved');
            oracle.check(rich.selectionBeginIndex == 1 && rich.selectionEndIndex == 5,'selection preserved');
            oracle.checkGeometry(oracle.geometry(rich),initial,true);
            var recolored=oracle.geometry(rich);
            rich.__invalidateLayout(); rich.__flushVisualUpdate();
            oracle.checkGeometry(oracle.geometry(rich),recolored,false);
            firstLine=rich._textLayout.lineBoxes[0];
            for (i in 0...100) rich.setTextFormat(new RichTextFormat(null,null,0x65E5B0),2,9);
            oracle.check(!rich._layoutDirty && !rich._textVisualDirty,'equivalent partial overlay does not split/reshape');
            oracle.check(firstLine == rich._textLayout.lineBoxes[0],'partial no-op line identity');
            rich.textureSmoothing=TextureSmoothing.BILINEAR;
            oracle.check(!rich._layoutDirty && !rich._textVisualDirty,'ordinary rich sampler does not rebuild');
            oracle.checkGeometry(oracle.geometry(rich),recolored,false);
            rich.setTextFormat(new RichTextFormat(null,null,0xFF0000),2,4); rich.__flushVisualUpdate();
            oracle.check(rich.getTextFormat(2,4).color == 0xFF0000 && rich.getTextFormat(4,9).color == 0x65E5B0,'real partial color changes isolated');
            var partialLines=rich._textLayout.lineBoxes;
            var partialGeometry=oracle.geometry(rich);
            for (i in 0...100) rich.setTextFormat(new RichTextFormat(null,null,i%2 == 0 ? 0xFFAA33 : 0x3366FF),2,4);
            oracle.check(partialLines == rich._textLayout.lineBoxes,'existing partial paint span retains layout');
            oracle.check(rich._tilemapTextRenderer._renderer._lastEmittedQuadCount == 0,'partial paint emits no new glyph quads');
            oracle.checkGeometry(oracle.geometry(rich),partialGeometry,true);
            var partialColored=oracle.geometry(rich);
            rich.__invalidateLayout(); rich.__flushVisualUpdate();
            oracle.checkGeometry(oracle.geometry(rich),partialColored,false);
            rich.setTextFormat(new RichTextFormat(null,null,0xABCDEF),0,2); rich.__flushVisualUpdate();
            oracle.check(rich.getTextFormat(4,6).color == 0x65E5B0,'unselected sibling span paint ownership');
            for (line in rich._textLayout.lineBoxes) for (run in line.runs) {
                var source=run.source;
                if (source != null && source.parent != null) oracle.check(source.format.color == source.parent.parent.format.color,'shaped view uses owning span paint');
            }
            rich.setTextFormat(new RichTextFormat(null,24),0,6); rich.__flushVisualUpdate();
            oracle.check(rich.getTextFormat(0,6).size == 24,'real geometry change applied');
			// Model subscriptions follow the field's lifetime, not its stage/input lifetime.
			var host=new Sprite(); host.addChild(rich); rich.removeFromParent();
			rich.setTextFormat(new RichTextFormat(null,null,0x65E5B0));
			oracle.check(!rich._layoutDirty && !rich._textVisualDirty,'offstage model observer remains active');
			host.dispose();

            plain=new TextField(420,120,'Runtime text / AVATAR fi e\u0301\nSecond paragraph',new TextFormat('Arial',20,0x89CFE5,'left','top'));
            bitmap=new TextField(420,80,'BITMAP TEXT / MULTILINE\nSECOND LINE',new TextFormat(BitmapFont.MINI,16,0x89CFE5,'left','top'));
            for (field in [plain,bitmap]) {
                var bounds=field.textBounds.clone();
                var batch=field._usingSharedTextRenderer ? field._sharedTextRenderer._renderer._textMeshLayer.primaryContentBatch : field._renderer.primaryContentBatch;
                var data=batch.vertexData, indices=batch.indexData;
                for (i in 0...100) { field.border=i%2 == 0; field.textureSmoothing=i%2 == 0 ? TextureSmoothing.BILINEAR : TextureSmoothing.NONE; }
                oracle.check(data == batch.vertexData && indices == batch.indexData,'plain/bitmap buffer identity');
                oracle.check(bounds.equals(field.textBounds),'plain/bitmap measured bounds');
            }
            for (text in ['BITMAP TEXT / MULTILINE\nSECOND LINE','BITMAP EDIT / MULTILINE\nSECOND LINE','BITMAP EDIT / MULTILINE\nSECOND LINE!','SHORT','', 'AVATAR 123']) {
                bitmap.text=text;
                var fresh=new TextField(420,80,text,new TextFormat(BitmapFont.MINI,16,0x89CFE5,'left','top'));
                var a=bitmap._renderer.primaryContentBatch, b=fresh._renderer.primaryContentBatch;
                var aCount=a != null ? a.numVertices : 0, bCount=b != null ? b.numVertices : 0;
                oracle.check(aCount == bCount,'bitmap edit vertex count');
                for (i in 0...aCount*8) oracle.check(b != null && a.vertexData.rawData[i] == b.vertexData.rawData[i],'bitmap edit float '+i);
                oracle.check(bitmap.textBounds.equals(fresh.textBounds),'bitmap edit bounds');
                fresh.dispose();
            }

            // Paired warm CPU samples: optimized updates vs explicit full-rebuild reference.
            // This is not a frame, GPU-upload or allocation-rate benchmark.
            var color=new RichTextFormat(null,null,0);
            function measure(rebuild:Bool):Float {
                var start=haxe.Timer.stamp();
                for (i in 0...2048) {
                    color.color=i%2 == 0 ? 0x112233 : 0x65E5B0;
                    rich.setTextFormat(color);
                    if (rebuild) { rich.__invalidateLayout(); rich.__flushVisualUpdate(); }
                }
                return (haxe.Timer.stamp()-start)*1000000/2048;
            }
            measure(false); measure(true);
            for (i in 0...7) {
                var fast:Float, full:Float;
                if (i%2 == 0) { fast=measure(false); full=measure(true); }
                else { full=measure(true); fast=measure(false); }
                timings.push({uniformColorMicroseconds:fast,fullRebuildMicroseconds:full});
            }
        } catch (error:Dynamic) { oracle.failures.push(Std.string(error)); }
		var observedEngine=rich != null ? rich._textEngine : null;
        if (rich != null) rich.dispose(); if (plain != null) plain.dispose(); if (bitmap != null) bitmap.dispose();
		if (observedEngine != null) try { observedEngine.onUpdate.dispatch(); oracle.check(true,'disposed model observer detached'); }
		catch (error:Dynamic) { oracle.check(false,'disposed observer: '+Std.string(error)); }
        return {success:oracle.failures.length == 0,assertions:oracle.assertions,details:oracle.failures,samples:timings};
    }
}
