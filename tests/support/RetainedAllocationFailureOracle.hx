package support;

import gx._internal.lime.rendering.GLRenderContext;
import gx.display.BlendMode;
import gx.display.Image;
import gx.display.MeshBatch;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.rendering.BatchTextureInfo;
import gx.runtime.Viewport;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import lime.graphics.opengl.GL;

@:access(gx._internal.lime.rendering.GLRenderContext)
class RetainedAllocationFailureOracle
{
	public static function run(context:GLRenderContext):Dynamic
	{
		var checks=0,errors:Array<String>=[],cases=0;
		function check(ok:Bool,label:String):Void {checks++;if(!ok && errors.length<35)errors.push(label);}
		context.getMaxBatchTextureSlots();
		var output=new RenderTexture(null,8,8,true,true,1),source=Texture.fromColor(8,8,0x55AA33),image=new Image(source),mesh=new MeshBatch();mesh.addMesh(image);
		var specs=[{method:"createBuffer",call:1,nil:true},{method:"createBuffer",call:2,nil:true},
			{method:"bufferData",call:1,nil:false},{method:"bufferData",call:2,nil:false},{method:"bindBuffer",call:2,nil:false}];
		#if !(js && html5)
		specs.push({method:"createVertexArray",call:1,nil:false});
		specs.push({method:"bindVertexArray",call:1,nil:false});
		specs.push({method:"bindVertexArray",call:2,nil:false});
		specs.push({method:"vertexAttribPointer",call:1,nil:false});
		specs.push({method:"vertexAttribPointer",call:3,nil:false});
		specs.push({method:"bindBuffer",call:3,nil:false});
		#end
		for(transport in ["batch","standalone"])for(spec in specs)
		{
			var label=transport+":"+spec.method+":"+spec.call;cases++;
			function draw():Void {
				if(transport=="standalone")context.drawStandaloneMeshBatch(mesh,new Matrix(),1);
				else context.drawMeshBatch(image.vertexData.rawData,4,image.indexData.rawData,6,BlendMode.NORMAL,BatchTextureInfo.single(source),1,true);
			}
			context.beginFrame(new Viewport(0,0,8,8),new Matrix(),0x112233,1,true,output.renderTarget);
			draw();context.endFrame();
			context.beginFrame(new Viewport(0,0,8,8),new Matrix(),0x112233,1,true,output.renderTarget);
			context.pushClipRect(new Rectangle(2,2,4,4));
			context.beginRetainedFrameCapture(900+cases);draw();
			var previous=context.retainedBatches[0],framebuffer=GL.getParameter(GL.FRAMEBUFFER_BINDING);
			var fault=RetainedAllocationFaults.install(spec.method,spec.call,spec.nil),caught:Dynamic=null;
			try draw()catch(error:Dynamic)caught=error;
			fault.restore();
			check(fault.triggered && caught!=null,label+": injected failure propagated");
			if(!spec.nil)check(caught==fault.error,label+": original exception preserved");
			check(fault.allReleasedOnce(),label+": partial native allocations deleted exactly once");
			check(!context.captureRetainedSupported && context.retainedBatches.length==0,label+": entire partial capture discarded");
			check(!GL.isBuffer(previous.vertexBuffer) && !GL.isBuffer(previous.indexBuffer),label+": earlier captured geometry retired");
			check(context.frameStateStack.length==1 && context.clipStateStack.length==1 && context.isFrameActive(),label+": parent scope unchanged");
			check(context.currentFramebuffer==framebuffer && GL.getParameter(GL.FRAMEBUFFER_BINDING)==framebuffer && GL.isEnabled(GL.SCISSOR_TEST) && context.currentScissorWidth==4,label+": parent framebuffer and clip retained");
			// Continue normally in the failed capture's frame, then start a fresh capture.
			image.color=0xFF0000;mesh.clear();mesh.addMesh(image);
			draw();context.endFrame();
			check(!context.hasRetainedFrame(900+cases),label+": failed capture is never published");
			var pixels=context.captureRenderTarget(output.renderTarget);
			check(pixels.getPixel32(3,3)==0xFF550000 && pixels.getPixel32(0,0)==0xFF112233,label+": ordinary drawing resumes with original clip");pixels.dispose();
			image.color=0xFFFFFF;mesh.clear();mesh.addMesh(image);
			context.beginFrame(new Viewport(0,0,8,8),new Matrix(),0x112233,1,true,output.renderTarget);
			context.beginRetainedFrameCapture(1000+cases);draw();context.endFrame();
			check(context.hasRetainedFrame(1000+cases),label+": later capture succeeds");
			context.beginFrame(new Viewport(0,0,8,8),new Matrix(),0x112233,1,true,output.renderTarget);
			context.replayRetainedFrame(1000+cases);context.endFrame();
			pixels=context.captureRenderTarget(output.renderTarget);
			check(context.getDrawCallCount()==1 && pixels.getPixel32(3,3)==0xFF55AA33,label+": retry replays correct pixels");pixels.dispose();
			check(GL.getError()==GL.NO_ERROR,label+": failure/retry leaves no GL error");
			fault.releaseRemaining();context.clearRetainedBatches();while(GL.getError()!=GL.NO_ERROR){}
		}
		#if !(js && html5)
		// Preserve the existing optional-VAO path instead of requiring VAOs to cache a frame.
		context.beginFrame(new Viewport(0,0,8,8),new Matrix(),0x112233,1,true,output.renderTarget);
		context.beginRetainedFrameCapture(2000);
		var fallback=RetainedAllocationFaults.install("createVertexArray",1,true),caught:Dynamic=null;
		try context.drawMeshBatch(image.vertexData.rawData,4,image.indexData.rawData,6,BlendMode.NORMAL,BatchTextureInfo.single(source),1,true)catch(error:Dynamic)caught=error;
		fallback.restore();context.endFrame();
		check(fallback.triggered && caught==null && context.hasRetainedFrame(2000),"null optional VAO still permits retained capture");
		check(context.retainedBatches.length==1 && context.retainedBatches[0].vertexArray==null,"null optional VAO uses buffer-binding replay");
		var fallbackBatch=context.retainedBatches[0];
		context.beginFrame(new Viewport(0,0,8,8),new Matrix(),0x112233,1,true,output.renderTarget);context.replayRetainedFrame(2000);context.endFrame();
		var pixels=context.captureRenderTarget(output.renderTarget);
		check(context.getDrawCallCount()==1 && pixels.getPixel32(3,3)==0xFF55AA33,"optional-VAO replay produces correct pixels");pixels.dispose();
		check(GL.getError()==GL.NO_ERROR,"optional-VAO control leaves no GL error");
		context.clearRetainedBatches();
		check(!GL.isBuffer(fallbackBatch.vertexBuffer) && !GL.isBuffer(fallbackBatch.indexBuffer),"optional-VAO buffers retire normally");
		#end
		context.endFrame();context.clearRetainedBatches();mesh.dispose();image.dispose();source.dispose();output.dispose();
		return {success:errors.length==0,assertions:checks,errors:errors,cases:cases};
	}
}
