package support;

import gx._internal.lime.rendering.GLRenderContext;
import gx.display.MeshBatch;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.rendering.Painter;
import gx.textures.Texture;
import gx.textures.RenderTexture;
import gx.runtime.GraphaxeRuntime;

/** Real ordinary merged batches, offscreen pixel comparison and actual GL upload metrics. */
@:access(gx._internal.lime.rendering.GLRenderContext)
class GeometryUploadOracle {
    public static function run(runtime:GraphaxeRuntime):Dynamic {
        var context=new GLRenderContext(lime.app.Application.current.window), painter=new Painter();
        context.setProfilingEnabled(true);
        var target=new RenderTexture(runtime,64,64,true,false,1), root=new Sprite();
        var texture=Texture.fromColor(1,1,0xFFFFFF,1), a=new MeshBatch(), b=new MeshBatch();
        var material=new gx.rendering.Material(texture);
        var other=Texture.fromColor(1,1,0xFFFFFF,1);
        root.addChild(a); root.addChild(b);
        var checks=0, errors:Array<String>=[], uploads:Array<Float>=[];
        function check(value:Bool,label:String):Void { checks++; if (!value && errors.length < 10) errors.push(label); }
        function fill(batch:MeshBatch,start:Int,end:Int):Void {
            batch.clear();
            for (i in start...end) batch.addTexturedQuad(material,i%8*8,Std.int(i/8)*8,8,8,0xAA0000);
        }
        function draw():Float {
            var stats=painter.renderToTarget(root,context,target.renderTarget,64,64,new Matrix(),1,0,1,true);
            check(stats.drawCalls == 1 && stats.rendererMetrics.meshBatchDrawCalls == 1,'ordinary batches remain merged');
            uploads.push(stats.rendererMetrics.vertexUploadBytes);
            return stats.rendererMetrics.vertexUploadBytes;
        }
        try {
            fill(a,0,32); fill(b,32,64);
            check(draw() == 64*4*8*4,'initial full upload');
            check(draw() == 0,'unchanged merged stream skips GPU upload');
            a.vertexData.rawData[0]=haxe.io.FPHelper.i32ToFloat(0x80000000); a.setVertexDataChanged();
            // Identity position baking adds positive zero and normalizes this -0.
            // Compare the final stream, not an untransformed source attribute.
            check(draw() == 0,'normalized position zero leaves baked stream unchanged');
            a.vertexData.rawData[2]=haxe.io.FPHelper.i32ToFloat(0x80000000); a.setVertexDataChanged();
            check(draw() == 4,'verbatim UV signed zero preserves exact shader input');
            check(haxe.io.FPHelper.floatToI32(context.geometryStreams[0].stream.data[2]) == 0x80000000,
                'final UV shadow retains negative zero');
            a.vertexData.rawData[2]=0.0; a.setVertexDataChanged();
            check(draw() == 4,'verbatim UV positive zero restores exact shader input');
            b.setVertexColors(0x66FFAA,4*18,4);
            var partial=draw(); check(partial > 0 && partial <= 128,'localized color uses regional GPU upload');
            var optimized=context.captureRenderTarget(target.renderTarget);
            for (handle in context.geometryStreams) handle.stream.invalidate();
            check(draw() == 64*4*8*4,'invalidated destination forces full upload');
            var reference=context.captureRenderTarget(target.renderTarget);
            for (y in 0...64) for (x in 0...64) check(optimized.getPixel32(x,y) == reference.getPixel32(x,y),'pixel '+x+','+y);
            optimized.dispose(); reference.dispose();
            fill(b,32,40); check(draw() < 64*4*8*4,'shrink does not upload unused tail');
            fill(b,32,64); check(draw() > 0,'regrowth uploads newly active tail');
            a.removeFromParent(false); b.batchable=false;
            check(draw() == 32*4*8*4,'standalone initial upload');
            check(draw() == 0,'standalone revision skip');
            b.setVertexColors(0xFF1122,4,4);
            check(draw() == 108,'standalone partial upload');
            b.batchable=true; root.addChildAt(a,0); b.texture=other;
            draw(); check(draw() == 0,'mixed texture bindings retain unchanged baked vertices');
            var multi=context.captureRenderTarget(target.renderTarget);
            for (handle in context.geometryStreams) handle.stream.invalidate(); draw();
            var multiFull=context.captureRenderTarget(target.renderTarget);
            for (y in 0...64) for (x in 0...64) check(multi.getPixel32(x,y) == multiFull.getPixel32(x,y),'multi pixel '+x+','+y);
            multi.dispose(); multiFull.dispose();
            check(lime.graphics.opengl.GL.getError() == lime.graphics.opengl.GL.NO_ERROR,'GL error state');
        } catch (error:Dynamic) { errors.push(Std.string(error)); }
        root.dispose(); context.dispose(); target.dispose(); texture.dispose(); other.dispose();
        // Independent test context touched native bindings; invalidate the app's cache.
        @:privateAccess runtime.context.invalidateRenderStateCache();
        return {success:errors.length == 0,assertions:checks,details:errors,vertexUploadBytes:uploads,backend:'opengl'};
    }
}
