package support;

import gx._internal.lime.rendering.GLRenderContext;
import gx.display.BlendMode;
import gx.display.Image;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.rendering.BatchShaderVariant;
import gx.rendering.BatchTextureInfo;
import gx.runtime.Viewport;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import lime.graphics.opengl.GL;

@:access(gx._internal.lime.rendering.GLRenderContext)
class RendererSetupFailureOracle
{
	public static function run(context:GLRenderContext):Dynamic
	{
		var checks=0,cases=0,errors:Array<String>=[];
		function check(ok:Bool,label:String):Void {checks++;if(!ok && errors.length<55)errors.push(label);}
		var output=new RenderTexture(null,8,8,true,true,1),source=Texture.fromColor(8,8,0x55AA33),image=new Image(source);
		var specs=[{method:"createProgram",call:1,nil:true},{method:"createBuffer",call:3,nil:false},
			{method:"getUniformLocation",call:1,nil:false},{method:"getUniformLocation",call:5,nil:false},
			{method:"getAttribLocation",call:1,nil:false},{method:"getAttribLocation",call:3,nil:false}];
		for(i in 1...5)specs.push({method:"createBuffer",call:i,nil:true});
		// Reject an unavailable strict profile after core allocation/location setup.
		specs.push({method:"createProgram",call:2,nil:true});
		for(spec in specs) {
			var candidate=new GLRenderContext(),late=spec.method=="createProgram" && spec.call==2;
			if(late) {
				candidate.resolveContextBackendInfo();
				if(!candidate.detectedGLProfile.supportsTextureArrays()){candidate.dispose();continue;}
				candidate.setGraphicsProfilePolicy(STANDARD,false);
			}
			cases++;var label="startup:"+spec.method+":"+spec.call;
			var fault=RetainedAllocationFaults.install(spec.method,spec.call,spec.nil,true),caught:Dynamic=null;
			try candidate.getMaxBatchTextureSlots()catch(error:Dynamic)caught=error;
			fault.restore();
			check(fault.triggered && caught!=null,label+": failure propagated");
			if(!spec.nil)check(caught==fault.error,label+": original exception preserved");
			check(candidate.program==null && candidate.vertexBuffer==null && candidate.selectorBuffer==null && candidate.secondarySelectorBuffer==null && candidate.indexBuffer==null,label+": no partial core published");
			check(!candidate.isUiShaderPreparationAvailable() && !candidate.isBatchShaderPreparationAvailable(),label+": failed startup is not ready");
			check(fault.allReleasedOnce(),label+": partial buffers/program deleted exactly once");
			if(late)candidate.setGraphicsProfilePolicy(AUTO,true);
			candidate.getMaxBatchTextureSlots();
			check(candidate.program!=null && candidate.vertexBuffer!=null && candidate.selectorBuffer!=null && candidate.secondarySelectorBuffer!=null && candidate.indexBuffer!=null,label+": retry rebuilds complete core");
			candidate.beginFrame(new Viewport(0,0,8,8),new Matrix(),0x112233,1,true,output.renderTarget);
			candidate.drawMeshBatch(image.vertexData.rawData,4,image.indexData.rawData,6,BlendMode.NORMAL,BatchTextureInfo.single(source),1,true);candidate.endFrame();
			var pixels=candidate.captureRenderTarget(output.renderTarget);
			check(pixels.getPixel32(3,3)==0xFF55AA33,label+": retry renders correct pixels");pixels.dispose();
			check(GL.getError()==GL.NO_ERROR,label+": retry leaves no GL error");
			// These fixtures share one real GL context. Retire the attributes that
			// this independent candidate enabled before deleting its buffers.
			for(location in [candidate.positionLocation,candidate.texCoordLocation,candidate.colorLocation])if(location>=0)GL.disableVertexAttribArray(location);
			candidate.dispose();
			check(GL.getError()==GL.NO_ERROR,label+": fixture teardown leaves no GL error");
		}
		context.getMaxBatchTextureSlots();
		var fast=new BatchShaderVariant(SINGLE,1,true);
		for(kind in ["program","geometry"]) {
			var specs=kind=="program" ? [
				{method:"createProgram",call:1,nil:true},{method:"createProgram",call:1,nil:false},
				{method:"getUniformLocation",call:1,nil:false},{method:"getUniformLocation",call:10,nil:false},
				{method:"getAttribLocation",call:1,nil:false},{method:"getAttribLocation",call:2,nil:false}
			] : [{method:"createBuffer",call:1,nil:true},{method:"createBuffer",call:1,nil:false},
				{method:"bindBuffer",call:1,nil:false},{method:"bufferData",call:1,nil:false}];
			for(spec in specs) {
				cases++;var label="quad:"+kind+":"+spec.method+":"+spec.call;
				if(context.simpleQuadVertexBuffer!=null)GL.deleteBuffer(context.simpleQuadVertexBuffer);
				if(context.simpleQuadProgram!=null)GL.deleteProgram(context.simpleQuadProgram);
				context.simpleQuadVertexBuffer=null;context.simpleQuadProgram=null;context.invalidateRenderStateCache();
				if(kind=="geometry")context.ensureSimpleQuadProgramInitialized();
				var readyProgram=context.simpleQuadProgram;
				context.beginFrame(new Viewport(0,0,8,8),new Matrix(),0x112233,1,true,output.renderTarget);
				context.pushClipRect(new Rectangle(2,2,4,4));
				var framebuffer=GL.getParameter(GL.FRAMEBUFFER_BINDING);
				var fault=RetainedAllocationFaults.install(spec.method,spec.call,spec.nil,true),caught:Dynamic=null;
				try {if(kind=="program")context.ensureSimpleQuadProgramInitialized();else context.ensureSimpleQuadGeometryInitialized();}catch(error:Dynamic)caught=error;
				fault.restore();
				check(fault.triggered && caught!=null,label+": failure propagated");
				if(!spec.nil)check(caught==fault.error,label+": original exception preserved");
				check(fault.allReleasedOnce(),label+": partial resources deleted exactly once");
				if(kind=="program")check(context.simpleQuadProgram==null && !context.isBatchShaderReady(fast),label+": failed program is not ready");
				else check(context.simpleQuadVertexBuffer==null && context.simpleQuadProgram==readyProgram,label+": failed geometry does not discard ready shader");
				check(context.frameStateStack.length==1 && context.clipStateStack.length==1 && context.isFrameActive(),label+": parent scope retained");
				check(GL.getParameter(GL.FRAMEBUFFER_BINDING)==framebuffer && context.currentFramebuffer==framebuffer && GL.isEnabled(GL.SCISSOR_TEST) && context.currentScissorWidth==4,label+": framebuffer and scissor retained");
				check(context.drawFastQuadMesh(image,new Matrix(),1),label+": same-frame retry draws fast quad");context.endFrame();
				var pixels=context.captureRenderTarget(output.renderTarget);
				check(pixels.getPixel32(3,3)==0xFF55AA33 && pixels.getPixel32(0,0)==0xFF112233,label+": retry pixels preserve clip");pixels.dispose();
				check(GL.getError()==GL.NO_ERROR,label+": retry leaves no GL error");
			}
		}
		image.dispose();source.dispose();output.dispose();
		return {success:errors.length==0,assertions:checks,errors:errors,cases:cases};
	}
}
