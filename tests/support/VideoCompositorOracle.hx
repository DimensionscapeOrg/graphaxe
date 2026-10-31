package support;

#if ((cpp || hl) && lime_cffi && !macro)
import gx._internal.lime.rendering.GLRenderContext;
import gx._internal.lime.rendering.GLBindings;
import gx.display.BlendMode;
import gx.display.Quad;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.runtime.Viewport;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import gx.video.NativeVideo;
import gx.video.Video;
import gx.video._internal.NativeVideoRenderPath;
import lime.graphics.opengl.GL;
import lime.graphics.opengl.GLFramebuffer;
import lime.graphics.opengl.GLTexture;
import lime.graphics.opengl.GLUniformLocation;

/** Native compositor correctness, independent of a decoder or a media fixture. */
@:access(gx._internal.lime.rendering.GLRenderContext)
@:access(gx.video.NativeVideo)
@:access(gx.video.Video)
class VideoCompositorOracle
{
	public static function run(context:GLRenderContext):Dynamic
	{
		var checks=0,errors:Array<String>=[],cases:Array<String>=[];
		function check(ok:Bool,label:String):Void {checks++;if(!ok && errors.length<80)errors.push(label);}
		context.getMaxBatchTextureSlots();context.profilingEnabled=true;context.ensureVideoYuvInitialized();
		var parent=new RenderTexture(null,16,16,true,true,1),quad=new Quad(16,16,0x55AA33),matrix=new Matrix();
		var luma=Texture.fromColor(8,8,0xEBEBEB),chroma=Texture.fromColor(4,4,0x808000);
		var source=new NativeVideo();source.sourceTextureWidth=8;source.sourceTextureHeight=8;
		var readFramebuffer=context.hasSeparateReadFramebuffer()?GL.createFramebuffer():null;
		try for(kind in ["cold","warm","resize","createTexture","createTexture:null","texImage2D","createFramebuffer","createFramebuffer:null",
			"bindFramebuffer","framebufferTexture2D","checkFramebufferStatus","incomplete","viewport","clear","uniform4f","drawArrays",
			"warm:uniform4f","warm:drawArrays","resize:drawArrays"])
		for(blend in [BlendMode.NORMAL,BlendMode.NONE]) {
			var label=kind+"/"+blend;cases.push(label);
			var video=new Video(8,8);
			video.__nativePlaneTextureY=context.prepareTexture(luma).native;video.__nativePlaneTextureUV=context.prepareTexture(chroma).native;
			context.beginFrame(new Viewport(0,0,16,16),matrix,0x112233,1,true,parent.renderTarget);
			var framebuffer=context.currentFramebuffer;
			var warm=kind=="warm" || StringTools.startsWith(kind,"warm:"),resize=kind=="resize" || StringTools.startsWith(kind,"resize:");
			var operation=StringTools.startsWith(kind,"warm:")?kind.substr(5):StringTools.startsWith(kind,"resize:")?kind.substr(7):kind;
			if(warm || resize) {
				context.composeNativeVideoTexture(video,source,true);source.frameSerial++;
				if(resize){source.sourceTextureWidth=9;source.sourceTextureHeight=7;}
			}
			context.pushClipRect(new Rectangle(2,2,10,10));context.applyBlendMode(blend);
			GL.stencilMask(0xFF);GL.clearStencil(1);GL.clear(GL.STENCIL_BUFFER_BIT);context.restoreStencilState(1);
			if(readFramebuffer!=null)GL.bindFramebuffer(GL.READ_FRAMEBUFFER,readFramebuffer);
			var masked=kind=="cold";if(masked)context.setColorMask(false,false,false,false);
			var viewport:lime.utils.Int32Array=cast GL.getParameter(GL.VIEWPORT);
			var count=context.getDrawCallCount(),quads=context.renderedQuadCount;
			var fault:VideoCompositorFaults=null,expectedFailure=["cold","warm","resize"].indexOf(kind)<0;
			if(expectedFailure)fault=VideoCompositorFaults.install(operation);
			var caught:Dynamic=null,result:GLTexture=null;
			try result=context.composeNativeVideoTexture(video,source,true) catch(error:Dynamic)caught=error;
			if(fault!=null)fault.restore();
			if(fault!=null) {
				check(fault.triggered,label+": injection reached");
				check(operation=="incomplete" || operation.indexOf(":null")>=0 ? caught==null && result==null : caught==fault.error,label+": original error/null contract");
				check(video.__nativeOutputSerial!=source.frameSerial,label+": failed frame not published");
				check(context.getDrawCallCount()==count && context.renderedQuadCount==quads,label+": failed draw not counted");
				if(["viewport","clear","uniform4f","drawArrays"].indexOf(operation)<0) {
					check(video.__nativeOutputTexture==null && video.__nativeOutputFramebuffer==null,label+": incomplete surface not published");
					check(fault.releasedOnce(),label+": partial allocations released once");
				}
			} else {
				check(caught==null && result!=null,label+": composition succeeds");
				check(video.__nativeOutputSerial==source.frameSerial && video.__nativeOutputPath==NativeVideoRenderPath.GPU_COMPOSITE,label+": complete frame published");
				check(context.getDrawCallCount()==count+1,label+": successful composition counted once");
			}
			check(GL.getParameter(GL.FRAMEBUFFER_BINDING)==framebuffer && context.currentFramebuffer==framebuffer,label+": parent draw framebuffer retained");
			if(readFramebuffer!=null)check(GLBindings.framebuffer(GL.READ_FRAMEBUFFER_BINDING)==readFramebuffer,label+": separate read framebuffer retained");
			var actual:lime.utils.Int32Array=cast GL.getParameter(GL.VIEWPORT);
			check(actual[0]==viewport[0] && actual[1]==viewport[1] && actual[2]==viewport[2] && actual[3]==viewport[3] && context.currentViewportWidth==16,label+": viewport retained");
			check(GL.isEnabled(GL.SCISSOR_TEST) && context.currentScissorEnabled && context.currentScissorWidth==10,label+": parent clip retained");
			check(GL.isEnabled(GL.STENCIL_TEST) && context.stencilReference==1,label+": parent stencil retained");
			check(GL.isEnabled(GL.BLEND)==(blend!=BlendMode.NONE) && context.currentBlendMode==blend,label+": blend state/cache retained");
			check(GL.getParameter(GL.CURRENT_PROGRAM)==context.program && context.currentProgramBinding==context.program,label+": main program restored");
			if(masked) {
				var colorMask:Array<Bool>=cast GL.getParameter(GL.COLOR_WRITEMASK);
				check(!colorMask[0] && !colorMask[1] && !colorMask[2] && !colorMask[3] && !context.currentColorMaskR,label+": parent color mask restored");
				context.setColorMask(true,true,true,true);
			}
			// No renderer repair between the rejected composition and the next draw.
			context.drawFastQuadMesh(quad,matrix,1);context.endFrame();
			var pixels=context.captureRenderTarget(parent.renderTarget);
			check(pixels.getPixel32(4,4)==0xFF55AA33 && pixels.getPixel32(0,0)==0xFF112233,label+": immediate parent pixels and clipping");pixels.dispose();
			context.beginFrame(new Viewport(0,0,16,16),matrix,0,1,true,parent.renderTarget);
			var retry=context.composeNativeVideoTexture(video,source,true);
			check(retry!=null && video.__nativeOutputSerial==source.frameSerial,label+": retry succeeds");
			var retryCount=context.getDrawCallCount();context.composeNativeVideoTexture(video,source,true);
			check(context.getDrawCallCount()==retryCount,label+": ready frame reused without another draw");
			context.drawExternalTexturedQuad(retry,matrix,8,8,1,BlendMode.NORMAL,false,true);context.endFrame();
			pixels=context.captureRenderTarget(parent.renderTarget);
			check((pixels.getPixel32(3,3)&0xFFFFFF)>0xE0E0E0,label+": converted video pixels visible");pixels.dispose();
			context.releaseNativeVideoOutputSurface(video);
			video.__nativePlaneTextureY=video.__nativePlaneTextureUV=null;video.dispose();
			if(fault!=null)fault.releaseRemaining();
			check(GL.getError()==GL.NO_ERROR,label+": no GL errors");
			source.sourceTextureWidth=source.sourceTextureHeight=8;source.frameSerial++;
		} catch(error:Dynamic)errors.push(Std.string(error));
		context.endFrame();if(readFramebuffer!=null)GL.deleteFramebuffer(readFramebuffer);
		parent.dispose();quad.dispose();luma.dispose();chroma.dispose();source.dispose();
		return {success:errors.length==0,assertions:checks,errors:errors,cases:cases};
	}
}

@:access(lime.graphics.opengl.GL)
private class VideoCompositorFaults extends lime._internal.backend.native.NativeOpenGLRenderContext
{
	public var triggered=false;
	public var error:Dynamic={message:"Injected video compositor failure"};
	public var restore:Void->Void;
	var method:String;
	var textures:Array<GLTexture>=[];
	var deletedTextures:Array<GLTexture>=[];
	var framebuffers:Array<GLFramebuffer>=[];
	var deletedFramebuffers:Array<GLFramebuffer>=[];
	public function new(method:String){super();this.method=method;}
	public static function install(method:String):VideoCompositorFaults {
		var previous=GL.context,fault=new VideoCompositorFaults(method);GL.context=fault;
		fault.restore=function()GL.context=previous;return fault;
	}
	function fail(name:String):Bool {
		if(triggered || (method!=name && method!=name+":null"))return false;
		triggered=true;if(method==name+":null" || name=="incomplete")return true;throw error;
	}
	public function releasedOnce():Bool {
		for(value in textures){var count=0;for(deleted in deletedTextures)if(deleted==value)count++;if(count!=1)return false;}
		for(value in framebuffers){var count=0;for(deleted in deletedFramebuffers)if(deleted==value)count++;if(count!=1)return false;}
		return true;
	}
	public function releaseRemaining():Void {
		for(value in textures)if(deletedTextures.indexOf(value)<0 && GL.isTexture(value))GL.deleteTexture(value);
		for(value in framebuffers)if(deletedFramebuffers.indexOf(value)<0 && GL.isFramebuffer(value))GL.deleteFramebuffer(value);
	}
	override public function createTexture():GLTexture {if(fail("createTexture"))return null;var value=super.createTexture();if(value!=null)textures.push(value);return value;}
	override public function deleteTexture(value:GLTexture):Void {deletedTextures.push(value);super.deleteTexture(value);}
	override public function createFramebuffer():GLFramebuffer {if(fail("createFramebuffer"))return null;var value=super.createFramebuffer();if(value!=null)framebuffers.push(value);return value;}
	override public function deleteFramebuffer(value:GLFramebuffer):Void {deletedFramebuffers.push(value);super.deleteFramebuffer(value);}
	override public function bindFramebuffer(target:Int,value:GLFramebuffer):Void {fail("bindFramebuffer");super.bindFramebuffer(target,value);}
	override public function framebufferTexture2D(target:Int,attachment:Int,textarget:Int,texture:GLTexture,level:Int):Void {fail("framebufferTexture2D");super.framebufferTexture2D(target,attachment,textarget,texture,level);}
	override public function checkFramebufferStatus(target:Int):Int {fail("checkFramebufferStatus");return fail("incomplete")?GL.FRAMEBUFFER_INCOMPLETE_ATTACHMENT:super.checkFramebufferStatus(target);}
	override public function texImage2D(target:Int,level:Int,internalformat:Int,width:Int,height:Int,border:Int,format:Int,type:Int,data:lime.utils.DataPointer):Void {fail("texImage2D");super.texImage2D(target,level,internalformat,width,height,border,format,type,data);}
	override public function viewport(x:Int,y:Int,width:Int,height:Int):Void {fail("viewport");super.viewport(x,y,width,height);}
	override public function clear(mask:Int):Void {fail("clear");super.clear(mask);}
	override public function uniform4f(location:GLUniformLocation,a:Float,b:Float,c:Float,d:Float):Void {fail("uniform4f");super.uniform4f(location,a,b,c,d);}
	override public function drawArrays(mode:Int,first:Int,count:Int):Void {fail("drawArrays");super.drawArrays(mode,first,count);}
}
#end
