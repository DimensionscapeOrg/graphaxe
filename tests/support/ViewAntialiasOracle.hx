package support;

import gx.display.Quad;
import gx.display.RenderView;
import gx.display.RenderViewMode;
import gx.display.Sprite;
import gx.math.Matrix;
import gx.rendering.AntialiasMode;
import gx.runtime.GraphaxeRuntime;
import gx.gpu.GPUBackend;
import lime.graphics.opengl.GL;

/** Native regression for transparent per-view AA and surrounding 2D content. */
@:access(gx.runtime.GraphaxeRuntime)
class ViewAntialiasOracle {
    public static function run(runtime:GraphaxeRuntime):Dynamic {
        if (runtime.getGPUBackend() != GPUBackend.OPENGL) throw 'View antialias oracle requires native OpenGL';
        var checks=0, errors:Array<String>=[], cases:Array<Dynamic>=[];
        function check(ok:Bool,label:String):Void { checks++; if (!ok && errors.length < 24) errors.push(label); }
        var root=new Sprite(), target=runtime.createRenderTexture(96,96,true,false,1);
        root.addChild(new Quad(96,96,0x123456));
        var view=new ProbeView(64,64,function(gpu) {
            GL.enable(GL.SCISSOR_TEST); GL.scissor(16,16,32,32);
            GL.clearColor(0.4,0.1,0.05,0.5); GL.clear(GL.COLOR_BUFFER_BIT);
            GL.disable(GL.SCISSOR_TEST);
        });
        view.x=16; view.y=16; view.renderViewMode=RenderViewMode.DIRECT;
        root.addChild(view);
        var hud=new Quad(8,8,0x33CC66); hud.x=4; hud.y=4; root.addChild(hud);
        runtime.stage.addChild(root);
        try {
            for (mode in [AntialiasMode.OFF,AntialiasMode.FXAA(HIGH),AntialiasMode.SMAA(HIGH),AntialiasMode.MSAA(2),
                AntialiasMode.MSAA(4),AntialiasMode.MSAA(8),AntialiasMode.MSAA(16)]) {
                view.antialiasMode=mode;
                // Force the texture fallback here so both alpha and presentation can be read back.
                view.renderViewMode=RenderViewMode.OFFSCREEN;
                for (frame in 0...6) {
                    var previousFramebuffer=GL.getParameter(GL.FRAMEBUFFER_BINDING);
                    view.invalidate();
                    if (frame < 3) view.sync(); // Remaining cases synchronize lazily inside capture.
                    check(GL.getParameter(GL.FRAMEBUFFER_BINDING) == previousFramebuffer,Std.string(mode)+' restores enclosing target');
                    runtime.renderToTexture(target,root,new Matrix(),1,true,0,0);
                    var image=runtime.context.captureRenderTarget(target.renderTarget);
                    var name=Std.string(mode)+' frame '+frame;
                    check(view.targetRestored,name+' lazy sync preserves enclosing framebuffer');
                    check(view.viewport[2] == 96 && view.viewport[3] == 96,name+' lazy sync preserves enclosing viewport');
                    check(image.getPixel32(6,6) == 0xFF33CC66,name+' HUD sentinel');
                    check(image.getPixel32(20,20) == 0xFF123456,name+' transparent view corner');
                    check(image.getPixel32(90,90) == 0xFF123456,name+' outside view');
                    var pixel=image.getPixel32(48,48);
                    var r=(pixel>>>16)&255, g=(pixel>>>8)&255, b=pixel&255;
                    check(Math.abs(r-111)<=2 && Math.abs(g-52)<=2 && Math.abs(b-56)<=2,name+' premultiplied center '+StringTools.hex(pixel,8));
                    check(GL.getError() == GL.NO_ERROR,name+' GL error');
                    cases.push({mode:Std.string(mode),frame:frame,center:StringTools.hex(pixel,8),
                        viewport:view.viewport,
                        targetRestored:view.targetRestored});
                    image.dispose();
                    @:privateAccess var source=view.sourceTexture;
                    image=runtime.context.captureRenderTarget(source.renderTarget);
                    check(image.getPixel32(4,4) == 0,name+' source remains transparent after HUD draw');
                    check((image.getPixel32(32,32) >>> 24) >= 127 && (image.getPixel32(32,32) >>> 24) <= 129,
                        name+' source retains vessel coverage, not HUD');
                    image.dispose();
                    @:privateAccess var presented=view.aaPresentationTexture;
                    if (presented != null) {
                        image=runtime.context.captureRenderTarget(presented.renderTarget);
                        check(image.getPixel32(4,4) == 0,name+' presentation remains transparent after HUD draw');
                        check((image.getPixel32(32,32) >>> 24) >= 127 && (image.getPixel32(32,32) >>> 24) <= 129,
                            name+' presentation retains vessel coverage, not HUD');
                        image.dispose();
                    }
                }
            }
        } catch (error:Dynamic) { errors.push(Std.string(error)); }
        root.removeFromParent(true); target.dispose(); runtime.context.invalidateRenderStateCache();
        return {success:errors.length == 0,assertions:checks,details:errors,cases:cases};
    }
}

private class ProbeView extends RenderView {
    public var viewport:Array<Int>;
    public var targetRestored:Bool;
    override private function __render(context:gx.rendering.RenderContext,world:Matrix,alpha:Float,?vp:gx.runtime.Viewport):Void {
        var previous=GL.getParameter(GL.FRAMEBUFFER_BINDING);
        super.__render(context,world,alpha,vp);
        targetRestored=GL.getParameter(GL.FRAMEBUFFER_BINDING) == previous;
        var v:lime.utils.Int32Array=cast GL.getParameter(GL.VIEWPORT);
        viewport=[for (i in 0...4) Std.int(v[i])];
    }
}
