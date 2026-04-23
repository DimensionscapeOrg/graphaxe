package support;

import gx._internal.lime.rendering.GLRenderContext;
import gx.display.Quad;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.display.BlendMode;
import gx.rendering.Painter;
import gx.gpu.GPUBackend;
import gx.runtime.Viewport;
import gx.runtime.GraphaxeRuntime;
import gx.textures.RenderTexture;
import lime.graphics.opengl.GL;

/** Initialized native OpenGL regression: sample resolution, nested external views and readback. */
@:access(gx._internal.lime.rendering.GLRenderContext)
@:access(gx.runtime.GraphaxeRuntime)
class MultisampleOracle {
    public static function run(runtime:GraphaxeRuntime):Dynamic {
        if (runtime.getGPUBackend() != GPUBackend.OPENGL) throw 'Multisample oracle requires native OpenGL';
        var checks=0, errors:Array<String>=[], cases:Array<Dynamic>=[];
        function check(value:Bool,label:String):Void { checks++; if (!value && errors.length < 16) errors.push(label); }
        check(GL.getError() == GL.NO_ERROR,'application GL error state before oracle');
        var context=new GLRenderContext(lime.app.Application.current.window), painter=new Painter();
        for (depth in [false,true]) for (samples in [1,2,4,8,16]) {
            var label='sample '+samples+' depth '+depth;
            var target=new RenderTexture(runtime,64,64,true,depth,1,samples), root=new Sprite();
            root.addChild(new Quad(64,64,0xCC3311));
            try {
                painter.renderToTarget(root,context,target.renderTarget,64,64,new Matrix(),1,0,1,true);
                var image=context.captureRenderTarget(target.renderTarget);
                var first=image.getPixel32(32,32); image.dispose();
                check(first == 0xFFCC3311,label+' ordinary target resolve');
                // A direct external view borrows the current target but changes its viewport.
                context.beginFrame(new Viewport(0,0,64,64,1),new Matrix(),0x2266CC,1,true,target.renderTarget);
                context.beginExternalDraw(new Viewport(8,8,16,16,1),true);
                context.beginExternalDraw(new Viewport(10,10,8,8,1),true);
                context.endExternalDraw(true);
                context.endExternalDraw(true);
                context.endFrame();
                image=context.captureRenderTarget(target.renderTarget);
                var corner=image.getPixel32(60,60); image.dispose();
                check(corner == 0xFF2266CC,label+' external viewport does not crop resolve');
                // Mid-pass readback under a clip must copy the complete attachment,
                // restore drawing state, and not hide later 2D or external writes.
                context.beginFrame(new Viewport(0,0,64,64,1),new Matrix(),0x2266CC,1,true,target.renderTarget);
                context.pushClipRect(new Rectangle(0,0,4,4));
                image=context.captureRenderTarget(target.renderTarget);
                for (y in 0...64) for (x in 0...64) check(image.getPixel32(x,y) == 0xFF2266CC,label+' clipped capture '+x+','+y);
                image.dispose();
                check(GL.isEnabled(GL.SCISSOR_TEST),label+' capture restores scissor');
                context.drawTexturedQuad(new Matrix(),64,64,1,BlendMode.NORMAL,null);
                image=context.captureRenderTarget(target.renderTarget);
                check(image.getPixel32(1,1) == 0xFFFFFFFF,label+' post-capture 2D write');
                check(image.getPixel32(32,32) == 0xFF2266CC,label+' post-capture 2D clip');
                image.dispose(); context.popClipRect();
                context.beginExternalDraw(new Viewport(32,32,16,16,1),true);
                GL.clearColor(0,1,0,1); GL.clear(GL.COLOR_BUFFER_BIT);
                context.endExternalDraw(true); context.endFrame();
                image=context.captureRenderTarget(target.renderTarget);
                check(image.getPixel32(40,24) == 0xFF00FF00,label+' post-capture external write');
                image.dispose();
                var handle=context.renderTargetHandles.get(target.renderTarget);
                var actual=1;
                if (handle.colorBuffer != null) {
                    GL.bindRenderbuffer(GL.RENDERBUFFER,handle.colorBuffer);
                    actual=Std.int(GL.getRenderbufferParameter(GL.RENDERBUFFER,GL.RENDERBUFFER_SAMPLES));
                    GL.bindRenderbuffer(GL.RENDERBUFFER,null);
                }
                if (samples > 1) check(context.getMaxRenderTargetSamples() >= 2 ? actual >= 2 : actual == 1,
                    label+' native multisample storage or unsupported fallback');
                root.getChildAt(0).removeFromParent(true);
                var edge=new Quad(14,42,0xFFFFFF); edge.x=25; edge.y=5; edge.rotation=0.37; root.addChild(edge);
                painter.renderToTarget(root,context,target.renderTarget,64,64,new Matrix(),1,0,1,true);
                image=context.captureRenderTarget(target.renderTarget);
                var coveragePixels=0;
                for (y in 0...64) for (x in 0...64) {
                    var color=image.getPixel32(x,y);
                    if (color != 0xFF000000 && color != 0xFFFFFFFF) coveragePixels++;
                }
                image.dispose();
                check(actual > 1 ? coveragePixels > 0 : coveragePixels == 0,label+' real multisample edge coverage');
                var error=GL.getError(); check(error == GL.NO_ERROR,label+' GL error '+error);
                cases.push({requested:samples,actual:actual,depthStencil:depth,ordinaryPixel:first,externalCorner:corner,
                    coveragePixels:coveragePixels,glError:error});
            } catch (error:Dynamic) { errors.push(Std.string(error)); }
            root.dispose(); target.dispose();
        }
        context.dispose(); runtime.context.invalidateRenderStateCache();
        return {success:errors.length == 0,assertions:checks,details:errors,cases:cases};
    }
}
