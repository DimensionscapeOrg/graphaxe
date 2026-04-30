package;

import gx.display.Sprite;
import gx.display.Image;
import gx.display.BlendMode;
import gx.events.Event;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.runtime.GraphaxeRuntime;
import gx.runtime.Viewport;
import gx.text.TextField;
import gx.text.TextFormat;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx._internal.lime.rendering.VulkanRenderContext;
import gx._internal.lime.rendering.vulkan.VulkanTextureResource;
import haxe.Int64;
import haxe.io.Bytes;
import lime.graphics.vulkan.VK;
import lime.graphics.vulkan.VKImage;
import lime.graphics.ImageFileFormat;

/** Isolated native Vulkan oracle. No application assets, settings, bridge tokens or gameplay. */
@:access(gx.runtime.GraphaxeRuntime)
@:access(gx.textures.TextureData)
@:access(gx._internal.lime.rendering.VulkanRenderContext)
class Main extends Sprite {
    var frame:Int=0;
    var checks:Int=0;
    var context:VulkanRenderContext;
    var report:Dynamic;
    var output:String;
    var title:TextField;
    public function new() {
        super();
        #if !graphaxe_vulkan_region_tests
        throw 'Compile the native upload oracle with graphaxe_vulkan_region_tests';
        #end
        output=Sys.getEnv('GRAPHAXE_VULKAN_TEST_OUTPUT');
        if (output == null || output.length == 0) throw 'Provide an explicit test-output directory';
        title=new TextField(1000,80,'Vulkan regional upload validation',new TextFormat('Arial',24,0xFFFFFF));
        title.x=40; title.y=40; addChild(title);
        addEventListener(Event.ENTER_FRAME,onFrame);
    }
    function check(value:Bool):Void { checks++; if (!value) throw 'Vulkan upload assertion '+checks+' failed'; }
    function onFrame(_):Void {
        frame++;
        if (frame == 3) {
            try {
                check(Std.isOfType(GraphaxeRuntime.current.context,VulkanRenderContext));
                context=cast GraphaxeRuntime.current.context;
                run();
                report={passed:true,checks:checks,backend:'Vulkan',details:report};
                title.text='PASS / '+checks+' real GPU checks';
            } catch (error:Dynamic) {
                report={passed:false,checks:checks,error:Std.string(error),stack:haxe.CallStack.toString(haxe.CallStack.exceptionStack())};
                title.text='FAILED / '+Std.string(error);
            }
            sys.io.File.saveContent(output+'/result.json',haxe.Json.stringify(report,null,'  '));
        }
        if (frame == 5) {
            var shot=GraphaxeRuntime.current.capture();
            if (shot != null) { sys.io.File.saveBytes(output+'/review.png',shot.image.encode(ImageFileFormat.PNG)); shot.dispose(); }
            stage.window.close();
        }
    }
    function pixels(w:Int,h:Int,color:Int):Bytes {
        var bytes=Bytes.alloc(w*h*4);
        for (i in 0...w*h) { bytes.set(i*4,color >>> 16 & 255); bytes.set(i*4+1,color >>> 8 & 255);
            bytes.set(i*4+2,color & 255); bytes.set(i*4+3,color >>> 24); }
        return bytes;
    }
    function equalBytes(actual:Bytes,expected:Bytes):Void {
        check(actual.length == expected.length);
        for (i in 0...actual.length) check(actual.get(i) == expected.get(i));
    }
    function rawLayer(image:VKImage,w:Int,h:Int,layer:Int):Bytes {
        context.flushCommands();
        var buffer=context.vkDevice.createBufferWithMemory(Int64.ofInt(w*h*4),VK.BUFFER_USAGE_TRANSFER_DST_BIT,
            VK.MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK.MEMORY_PROPERTY_HOST_COHERENT_BIT);
        check(buffer != null && buffer.memory != null);
        var ok=context.submitImmediateCommands(function(command) {
            return command.pipelineBarrierImage(image,VK.IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL,VK.IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL,
                VK.PIPELINE_STAGE_ALL_COMMANDS_BIT,VK.PIPELINE_STAGE_TRANSFER_BIT,VK.ACCESS_MEMORY_WRITE_BIT | VK.ACCESS_SHADER_READ_BIT,
                VK.ACCESS_TRANSFER_READ_BIT,VK.IMAGE_ASPECT_COLOR_BIT,0,1,layer,1)
                && command.copyImageToBufferRegion(image,buffer,w,h,VK.IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL,1,Int64.ofInt(0),0,0,0,0,0,0,layer,1)
                && command.pipelineBarrierImage(image,VK.IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL,VK.IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL,
                    VK.PIPELINE_STAGE_TRANSFER_BIT,VK.PIPELINE_STAGE_FRAGMENT_SHADER_BIT,VK.ACCESS_TRANSFER_READ_BIT,VK.ACCESS_SHADER_READ_BIT,
                    VK.IMAGE_ASPECT_COLOR_BIT,0,1,layer,1);
        });
        check(ok);
        var bytes=Bytes.alloc(w*h*4); check(buffer.memory.download(bytes)); buffer.dispose(true); return bytes;
    }
    function run():Void {
        var t=Texture.fromPixels(64,64,pixels(64,64,0xFFFFFFFF),false);
        var handle=context.prepareTexture(t), resource:VulkanTextureResource=cast handle.native;
        t.data.__updatePixelRegion(5,7,1,1,pixels(1,1,0x80112233));
        check(context.prepareTexture(t) == handle); check(handle.regionalUploadCount == 1 && handle.regionalUploadBytes == 4);
        equalBytes(rawLayer(resource.image,64,64,0),t.data.pixels);
        t.data.__updatePixelRegion(0,0,1,1,pixels(1,1,0));
        t.data.__updatePixelRegion(1,1,1,1,pixels(1,1,0xFFABCDEF));
        context.prepareTexture(t); check(handle.regionalUploadBytes == 20);
        equalBytes(rawLayer(resource.image,64,64,0),t.data.pixels);
        t.data.__replacePixels(64,64,pixels(64,64,0xFFFFFFFF),false);
        check(context.prepareTexture(t) == handle); check(handle.regionalUploadCount == 2);
        equalBytes(rawLayer(resource.image,64,64,0),t.data.pixels);

        var first=Texture.fromPixels(64,64,pixels(64,64,0xFF224466),false);
        var last=Texture.fromPixels(64,64,pixels(64,64,0xFF668822),false);
        var family=new TextureArrayFamily('native-regions'); first.assignArrayFamily(family,0); last.assignArrayFamily(family,2);
        var array=context.prepareTextureArrayFamilyResource(family), arrayImage=array.image, view=array.imageView;
        var scene=new Sprite(); scene.x=40; scene.y=160;
        var one=new Image(first), two=new Image(last); one.scaleX=one.scaleY=2; two.x=150; two.scaleX=two.scaleY=2;
        scene.addChild(one); scene.addChild(two); addChild(scene);
        // Initialize sampler bindings through a real array draw, not just a raw image allocation.
        var preview=GraphaxeRuntime.current.createRenderTexture(300,128,true,false,1);
        GraphaxeRuntime.current.renderToTexture(preview,scene,new Matrix(1,0,0,1,-40,-160)); context.flushCommands();
        var samplers=array.samplers;
        first.data.__updatePixelRegion(3,4,2,3,pixels(2,3,0x00123456));
        last.data.__updatePixelRegion(63,63,1,1,pixels(1,1,0xFFEFABCD));
        check(context.textureArrayResources.get(family) == array);
        check(context.prepareTextureArrayFamilyResource(family) == array);
        check(array.image == arrayImage && array.imageView == view && array.samplers == samplers);
        check(array.regionalUploadCount == 2 && array.regionalUploadBytes == 28);
        equalBytes(rawLayer(arrayImage,64,64,0),first.data.pixels);
        equalBytes(rawLayer(arrayImage,64,64,2),last.data.pixels);
        equalBytes(rawLayer(arrayImage,64,64,1),Bytes.alloc(64*64*4)); // Sparse hole remains untouched.
        check(context.prepareTextureArrayFamilyResource(family) == array && array.regionalUploadCount == 2);

        // Patch both transports inside an active offscreen pass, with an earlier draw preserved.
        var target=GraphaxeRuntime.current.createRenderTexture(128,64,true,true,1);
        context.beginFrame(new Viewport(0,0,128,64,1),new Matrix(),0,1,true,target.renderTarget);
        context.setScissorState(true,0,0,128,64);
        context.drawTexturedQuad(new Matrix(),64,64,1,BlendMode.NONE,t);
        t.data.__updatePixelRegion(3,4,1,1,pixels(1,1,0xFFFF0000));
        check(context.prepareTexture(t) == handle);
        first.data.__updatePixelRegion(20,21,1,1,pixels(1,1,0xFF22CC44));
        check(context.prepareTextureArrayFamilyResource(family) == array);
        check(context.currentScissorEnabled && context.currentScissorWidth == 128 && context.currentScissorHeight == 64);
        check(context.deferredFrameUploadBuffers.length >= 2);
        context.drawTexturedQuad(new Matrix(1,0,0,1,64,0),64,64,1,BlendMode.NONE,t);
        context.endFrame(); context.flushCommands();
        var rendered=context.captureRenderTarget(target.renderTarget);
        check(rendered.getPixel32(3,4) == 0xFFFFFFFF); check(rendered.getPixel32(67,4) == 0xFFFF0000);
        rendered.dispose();
        equalBytes(rawLayer(arrayImage,64,64,0),first.data.pixels);
        check(handle.regionalUploadBytes == 24 && array.regionalUploadBytes == 32);

        // Missing history, full replacement and changed membership retain the existing full path.
        for (i in 0...65) first.data.__updatePixelRegion(0,0,1,1,pixels(1,1,0xFF000000 | i));
        var rebuilt=context.prepareTextureArrayFamilyResource(family); check(rebuilt != array);
        equalBytes(rawLayer(rebuilt.image,64,64,0),first.data.pixels);
        last.data.__replacePixels(64,64,pixels(64,64,0xFF337799),false);
        var replaced=context.prepareTextureArrayFamilyResource(family); check(replaced != rebuilt);
        equalBytes(rawLayer(replaced.image,64,64,2),last.data.pixels);
        var extra=Texture.fromPixels(64,64,pixels(64,64,0xFF771122),false); extra.assignArrayFamily(family,1);
        var changed=context.prepareTextureArrayFamilyResource(family); check(changed != replaced);
        equalBytes(rawLayer(changed.image,64,64,1),extra.data.pixels);
        t.data.__replacePixels(32,32,pixels(32,32,0xFF556677),false);
        var resized=context.prepareTexture(t); check(resized != handle && resized.width == 32 && resized.height == 32);
        equalBytes(rawLayer(cast(resized.native,VulkanTextureResource).image,32,32,0),t.data.pixels);
        var single=Texture.fromPixels(64,64,pixels(64,64,0xFF112233),false);
        var singleFamily=new TextureArrayFamily('last-member'); single.assignArrayFamily(singleFamily,0);
        var singleResource=context.prepareTextureArrayFamilyResource(singleFamily);
        check(singleResource != null && context.textureArrayResources.exists(singleFamily));
        single.dispose();
        check(!context.textureArrayResources.exists(singleFamily));
        context.flushCommands();
        check(singleResource.image == null && singleResource.uploadState == null);
        singleFamily.dispose();
        var clearedTexture=Texture.fromPixels(64,64,pixels(64,64,0xFF112233),false);
        var clearedFamily=new TextureArrayFamily('cleared-family'); clearedTexture.assignArrayFamily(clearedFamily,0);
        var clearedResource=context.prepareTextureArrayFamilyResource(clearedFamily);
        clearedFamily.dispose();
        check(!context.textureArrayResources.exists(clearedFamily));
        context.flushCommands();
        check(clearedResource.image == null && clearedTexture.data.arrayFamily == null);
        clearedTexture.dispose();
        testExternalViewport();
        report={regional2DBytes:24,regionalArrayBytes:32,fullArrayBytes:64*64*4*3,
            preservedImageAndView:true,activePassOldThenNewPixels:true,sparseHolePreserved:true,lastMemberReleased:true,clearedFamilyReleased:true,
            nestedExternalViewportRestored:true,externalViewportScissorPixels:true};
        preview.dispose(); target.dispose(); t.dispose(); extra.dispose();
        // Keep first/last alive for the review image and automatic normal teardown.
    }

    function testExternalViewport():Void {
        var target=GraphaxeRuntime.current.createRenderTexture(128,96,true,false,1);
        var white=Texture.fromPixels(1,1,pixels(1,1,0xFFFFFFFF),false);
        var red=Texture.fromPixels(1,1,pixels(1,1,0xFFFF0000),false);
        var blue=Texture.fromPixels(1,1,pixels(1,1,0xFF0000FF),false);
        var green=Texture.fromPixels(1,1,pixels(1,1,0xFF00FF00),false);
        context.beginFrame(new Viewport(0,0,128,96,1),new Matrix(),0,1,true,target.renderTarget);
        context.pushClipRect(new Rectangle(12,18,40,40));
        // Asymmetric GL-style Y tests the conversion, not just a centered/symmetric inset.
        context.beginExternalDraw(new Viewport(20,10,80,60,1),true);
        check(context.currentViewport.x == 20 && context.currentViewport.y == 26);
        context.drawTexturedQuad(new Matrix(),80,60,1,BlendMode.NONE,white);
        context.beginExternalDraw(new Viewport(30,40,30,20,1),true);
        context.drawTexturedQuad(new Matrix(),30,20,1,BlendMode.NONE,red);
        context.endExternalDraw(true);
        check(context.currentViewport.width == 80 && context.currentViewport.height == 60);
        check(context.currentScissorX == 20 && context.currentScissorY == 26
            && context.currentScissorWidth == 32 && context.currentScissorHeight == 32);
        context.endExternalDraw(true);
        check(context.currentViewport.x == 0 && context.currentViewport.y == 0
            && context.currentViewport.width == 128 && context.currentViewport.height == 96);
        check(context.currentScissorX == 12 && context.currentScissorY == 18
            && context.currentScissorWidth == 40 && context.currentScissorHeight == 40);
        context.drawTexturedQuad(new Matrix(1,0,0,1,12,18),8,8,1,BlendMode.NONE,blue);
        context.popClipRect();
        // A no-op external callback must not change subsequent HUD projection or edge pixels.
        context.beginExternalDraw(new Viewport(24,24,80,48,1),true);
        context.endExternalDraw(true);
        context.drawTexturedQuad(new Matrix(1,0,0,1,120,88),8,8,1,BlendMode.NONE,green);
        context.endFrame(); context.flushCommands();
        var rendered=context.captureRenderTarget(target.renderTarget);
        for (y in 0...96) for (x in 0...128) {
            var expected=0xFF000000;
            if (x >= 20 && x < 52 && y >= 26 && y < 58) expected=0xFFFFFFFF;
            if (x >= 30 && x < 52 && y >= 36 && y < 56) expected=0xFFFF0000;
            if (x >= 12 && x < 20 && y >= 18 && y < 26) expected=0xFF0000FF;
            if (x >= 120 && y >= 88) expected=0xFF00FF00;
            check(rendered.getPixel32(x,y) == expected);
        }
        rendered.dispose(); target.dispose(); white.dispose(); red.dispose(); blue.dispose(); green.dispose();
    }
}
