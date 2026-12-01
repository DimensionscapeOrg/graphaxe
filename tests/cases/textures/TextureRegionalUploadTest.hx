package cases.textures;

import gx.math.Rectangle;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import gx.textures.TextureOptions;
import gx.textures._internal.TextureArrayUploadState;
import gx._internal.lime.rendering.VulkanRenderContext;
import gx._internal.lime.rendering.vulkan.VulkanTextureArrayResource;
import haxe.Int64;
import haxe.io.Bytes;
import lime.graphics.vulkan.VK;
import lime.graphics.vulkan.VKBuffer;
import lime.graphics.vulkan.VKCommandBuffer;
import lime.graphics.vulkan.VKImage;
import utest.Assert;
import utest.Test;

@:access(gx.textures.TextureData)
@:access(gx._internal.lime.rendering.VulkanRenderContext)
class TextureRegionalUploadTest extends Test {
    var textures:Array<Texture>;
    var family:TextureArrayFamily;
    function setup():Void { textures=[]; family=new TextureArrayFamily('regional-test'); }
    function teardown():Void { for (texture in textures) texture.dispose(); family.dispose(); }
    function texture(layer:Int):Texture {
        var value=Texture.fromPixels(16,16,Bytes.alloc(16*16*4),false);
        value.assignArrayFamily(family,layer); textures.push(value); return value;
    }
    public function testSparseLayersAndIndependentConsumersPreserveHistory():Void {
        var first=texture(0), last=texture(2), a=new TextureArrayUploadState(family), b=new TextureArrayUploadState(family);
        Assert.isTrue(a.canPatch(family)); Assert.equals(0,a.pending(family).length);
        first.data.__updatePixelRegion(2,3,2,1,Bytes.alloc(8));
        var pending=a.pending(family);
        Assert.equals(1,pending.length); Assert.equals(0,pending[0].layer);
        Assert.equals(2.0,pending[0].rect.x); Assert.equals(3.0,pending[0].rect.y);
        a.acknowledge(pending); Assert.equals(0,a.pending(family).length);
        last.data.__updatePixelRegion(8,9,1,1,Bytes.alloc(4));
        Assert.equals(1,a.pending(family).length); Assert.equals(2,a.pending(family)[0].layer);
        Assert.equals(2,b.pending(family).length); // A's cursor did not consume B's history.
        Assert.equals(1,a.pending(family).length); // Querying is not acknowledgement.
    }
    public function testAcknowledgementDoesNotSkipLaterWrites():Void {
        var t=texture(0), state=new TextureArrayUploadState(family);
        t.data.__updatePixelRegion(0,0,1,1,Bytes.alloc(4));
        var first=state.pending(family);
        t.data.__updatePixelRegion(9,9,2,2,Bytes.alloc(16));
        state.acknowledge(first);
        var second=state.pending(family);
        Assert.equals(1,second.length); Assert.equals(9.0,second[0].rect.x); Assert.equals(2.0,second[0].rect.width);
        Assert.equals(16,t.data.__pixelRegionBytes(second[0].rect).length);
        // A failed transport leaves the cursor untouched and can retry the same region.
        Assert.equals(second[0].revision,state.pending(family)[0].revision);
        state.acknowledge(second); Assert.equals(0,state.pending(family).length);
    }
    public function testAReplacedLayerIsSentByItself():Void {
        var t=texture(0), state=new TextureArrayUploadState(family);
        // However many changes there were, only where they were is sent
        for (i in 0...600) t.data.__updatePixelRegion(i%4,i%3,1,1,Bytes.alloc(4));
        Assert.isTrue(state.canPatch(family)); Assert.equals(4.0,state.pending(family)[0].rect.width); Assert.equals(3.0,state.pending(family)[0].rect.height);
        state=new TextureArrayUploadState(family);
        t.data.__replacePixels(16,16,Bytes.alloc(1024),false);
        whole(state,0,t);
        state=new TextureArrayUploadState(family);
        texture(1); Assert.isNull(state.pending(family)); // One layer more needs other storage
        state=new TextureArrayUploadState(family);
        var other=texture(0); // Another texture of the size, not just other pixels
        whole(state,0,other);
        family.removeTexture(t); Assert.isTrue(state.canPatch(family)); // Already-displaced source was a no-op.
        Assert.equals(0,state.pending(family).length);
        family.removeTexture(textures[1]); Assert.equals(0,state.pending(family).length); // Nothing is sent for one that goes
        family.removeTexture(other); Assert.isNull(state.pending(family));
    }
    public function testAFamilyOfASetSizeKeepsItsStorage():Void {
        family.dispose(); family=new TextureArrayFamily('set-size',4);
        Assert.equals(4,family.layerCount);
        var first=texture(0), state=new TextureArrayUploadState(family), second=texture(1);
        Assert.equals(4,family.layerCount);
        whole(state,1,second);
        family.removeTexture(first); Assert.isFalse(state.forget(first.data) == false); // The second is still there
        whole(state,0,texture(0));
        Assert.isFalse(new TextureArrayUploadState(new TextureArrayFamily('none',4)).canPatch(family));
    }
    /** Only this layer is sent, all of it, and once. */
    function whole(state:TextureArrayUploadState,layer:Int,texture:Texture):Void {
        var pending=state.pending(family);
        Assert.equals(1,pending.length); Assert.equals(layer,pending[0].layer); Assert.equals(texture.data,pending[0].data);
        Assert.equals(16.0,pending[0].rect.width); Assert.equals(16.0,pending[0].rect.height);
        state.acknowledge(pending); Assert.equals(0,state.pending(family).length);
    }
    public function testDimensionsAlphaMipAndInvalidPixelsRejectPatching():Void {
        var t=texture(0), state=new TextureArrayUploadState(family);
        t.data.__replacePixels(8,16,Bytes.alloc(512),false); Assert.isFalse(state.canPatch(family));
        t.data.__replacePixels(16,16,Bytes.alloc(1024),false);
        state=new TextureArrayUploadState(family);
        t.data.__replacePixels(16,16,Bytes.alloc(1024),true); Assert.isFalse(state.canPatch(family));
        t.data.__replacePixels(16,16,Bytes.alloc(1024),false);
        state=new TextureArrayUploadState(family);
        t.data.pixels=Bytes.alloc(3); Assert.isFalse(state.canPatch(family));
        t.data.pixels=Bytes.alloc(1024); t.data.options.mipMapping=true; Assert.isFalse(state.canPatch(family));
        t.data.options.mipMapping=false; t.dispose(); Assert.isFalse(state.canPatch(family));
    }
    public function testUnchangedMipFamilyDoesNotForceRepeatedFullUploads():Void {
        var mip=Texture.fromPixels(16,16,Bytes.alloc(1024),false,new TextureOptions(1,true,false));
        textures.push(mip); mip.assignArrayFamily(family,0);
        var state=new TextureArrayUploadState(family);
        Assert.isTrue(state.canPatch(family)); Assert.equals(0,state.pending(family).length);
        mip.data.__updatePixelRegion(0,0,1,1,Bytes.alloc(4));
        Assert.isFalse(state.canPatch(family)); Assert.isNull(state.pending(family));
    }
    public function testLastMemberDisposalReleasesFamilyBeforeUnregistering():Void {
        var t=texture(0), context:VulkanRenderContext=Type.createEmptyInstance(VulkanRenderContext);
        context.textureHandles=new haxe.ds.ObjectMap();
        context.textureArrayResources=new haxe.ds.ObjectMap();
        context.deferredFrameTextureArrayResources=[];
        context.frameActive=true;
        var resource=new VulkanTextureArrayResource(family,null,null);
        context.textureArrayResources.set(family,resource);
        var data=t.data;
        data.__registerContext(context);
        t.dispose();
        Assert.isFalse(context.textureArrayResources.exists(family));
        Assert.equals(1,context.deferredFrameTextureArrayResources.length);
        Assert.equals(resource,context.deferredFrameTextureArrayResources[0]);
        Assert.equals(0,data.__snapshotContexts().length);
        // Repeated release cannot enqueue the same image twice.
        context.releaseTextureData(data);
        Assert.equals(1,context.deferredFrameTextureArrayResources.length);
        resource.dispose();
    }
    public function testClearedFamilyMembershipCannotRetainAnUpload():Void {
        texture(0);
        var state=new TextureArrayUploadState(family);
        Assert.isTrue(state.canPatch(family));
        // Family disposal notifies contexts before clearing its layer table.
        textures[0].data.__setArrayFamily(null,-1);
        Assert.isFalse(state.canPatch(family));
        Assert.isNull(state.pending(family));
    }
    public function testVulkanRecordingUsesTightRowsOffsetsAndPerLayerBarriers():Void {
        var context:VulkanRenderContext=Type.createEmptyInstance(VulkanRenderContext);
        var commands=new RecordingCommandBuffer();
        var result=context.recordTextureRegionUpdates(commands,null,null,[
            {layer:0,x:3,y:4,width:2,height:5,offset:0},
            {layer:2,x:7,y:8,width:1,height:1,offset:40}]);
        Assert.isTrue(result); Assert.equals(6,commands.operations.length);
        for (i in 0...2) {
            var begin=commands.operations[i*3], copy=commands.operations[i*3+1], end=commands.operations[i*3+2];
            var layer=i == 0 ? 0 : 2;
            Assert.equals('barrier',begin.kind); Assert.equals(VK.IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL,begin.oldLayout);
            Assert.equals(VK.IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL,begin.newLayout); Assert.equals(layer,begin.layer);
            Assert.equals(1,begin.layers); Assert.equals(VK.ACCESS_SHADER_READ_BIT,begin.srcAccess);
            Assert.equals('copy',copy.kind); Assert.equals(layer,copy.layer); Assert.equals(1,copy.layers);
            Assert.equals(0,copy.rowLength); Assert.equals(0,copy.imageHeight); Assert.equals(0,copy.mip);
            Assert.equals(i == 0 ? 3 : 7,copy.x); Assert.equals(i == 0 ? 4 : 8,copy.y);
            Assert.equals(i == 0 ? 0 : 40,copy.offset); Assert.equals(i == 0 ? 2 : 1,copy.width);
            Assert.equals(i == 0 ? 5 : 1,copy.height);
            Assert.equals(VK.IMAGE_LAYOUT_SHADER_READ_ONLY_OPTIMAL,end.newLayout); Assert.equals(layer,end.layer);
        }
        for (failure in 0...6) {
            var failing=new RecordingCommandBuffer(failure);
            Assert.isFalse(context.recordTextureRegionUpdates(failing,null,null,[
                {layer:0,x:3,y:4,width:2,height:5,offset:0},{layer:2,x:7,y:8,width:1,height:1,offset:40}]));
            Assert.equals(failure+1,failing.operations.length);
        }
    }
}

@:access(lime.graphics.vulkan.VKCommandBuffer)
private class RecordingCommandBuffer extends VKCommandBuffer {
    public var operations:Array<Dynamic>=[];
    var failure:Int;
    public function new(failure:Int=-1) { super(null,Int64.ofInt(0),0); this.failure=failure; }
    override public function pipelineBarrierImage(image:VKImage,oldLayout:Int,newLayout:Int,srcStageMask:Int,dstStageMask:Int,
        srcAccessMask:Int,dstAccessMask:Int,aspectMask:Int,baseMipLevel:Int=0,levelCount:Int=1,baseArrayLayer:Int=0,layerCount:Int=1):Bool {
        operations.push({kind:'barrier',oldLayout:oldLayout,newLayout:newLayout,layer:baseArrayLayer,layers:layerCount,srcAccess:srcAccessMask});
        return operations.length-1 != failure;
    }
    override public function copyBufferToImageRegion(buffer:VKBuffer,image:VKImage,width:Int,height:Int,layout:Int=VK.IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL,
        depth:Int=1,bufferOffset:Int64=null,bufferRowLength:Int=0,bufferImageHeight:Int=0,imageX:Int=0,imageY:Int=0,imageZ:Int=0,
        mipLevel:Int=0,baseArrayLayer:Int=0,layerCount:Int=1,aspectMask:Int=VK.IMAGE_ASPECT_COLOR_BIT):Bool {
        operations.push({kind:'copy',width:width,height:height,x:imageX,y:imageY,layer:baseArrayLayer,layers:layerCount,
            offset:Int64.toInt(bufferOffset),rowLength:bufferRowLength,imageHeight:bufferImageHeight,mip:mipLevel});
        return operations.length-1 != failure;
    }
}
