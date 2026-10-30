package support;

import gx._internal.lime.rendering.GLRenderContext;
import gx._internal.lime.rendering.DistanceFieldProgramHandle;
import gx.display.BlendMode;
import gx.display.Image;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.particles.ParticleEmitter;
import gx.rendering.BatchTextureInfo;
import gx.runtime.Viewport;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import lime.graphics.opengl.GL;
import lime.graphics.opengl.GLBuffer;
import lime.utils.Float32Array;

/** Read the actual uploaded storage through the normal shader's colour attribute. */
@:access(gx._internal.lime.rendering.GLRenderContext)
@:access(gx.particles.ParticleEmitter)
class AuxiliaryUploadFailureOracle
{
	public static function run(context:GLRenderContext):Dynamic
	{
		var checks=0,cases=0,errors:Array<String>=[];
		function check(ok:Bool,label:String):Void {checks++;if(!ok && errors.length<45)errors.push(label);}
		context.getMaxBatchTextureSlots();
		var output=new RenderTexture(null,8,8,true,true,1),source=Texture.fromColor(8,8,0xFFFFFF),image=new Image(source);
		function begin():Void {
			context.beginFrame(new Viewport(0,0,8,8),new Matrix(),0x112233,1,true,output.renderTarget);
			context.pushClipRect(new Rectangle(2,2,4,4));
		}
		for(kind in ["selector","secondary","particle","sampling"]) {
			var factor=kind=="particle"?ParticleEmitter.INSTANCE_FLOATS:kind=="sampling"?6:1;
			var samplingHandle=new DistanceFieldProgramHandle(context.program);samplingHandle.sourceSampling=true;
			function buffer():GLBuffer return switch(kind) {case "selector":context.selectorBuffer;case "secondary":context.secondarySelectorBuffer;case "sampling":context.samplingBuffer;default:context.particleInstanceBuffer;};
			function capacity():Int return switch(kind) {case "selector":context.currentSelectorCapacity;case "secondary":context.currentSecondarySelectorCapacity;case "sampling":context.samplingCapacity;default:context.currentParticleInstanceCapacity;};
			function reset():Void {
				if(buffer()!=null)GL.deleteBuffer(buffer());
				switch(kind) {
					case "selector":context.selectorBuffer=GL.createBuffer();context.currentSelectorCapacity=0;context.activeSelectorBuffer=null;context.dynamicSelectorBufferOrphaned=false;
					case "secondary":context.secondarySelectorBuffer=GL.createBuffer();context.currentSecondarySelectorCapacity=0;context.activeSecondarySelectorBuffer=null;context.dynamicSecondarySelectorBufferOrphaned=false;
					case "sampling":context.samplingBuffer=null;context.samplingCapacity=0;context.dynamicSamplingBufferOrphaned=false;
					default:context.particleInstanceBuffer=null;context.currentParticleInstanceCapacity=0;context.activeParticleInstanceBuffer=null;context.dynamicParticleInstanceBufferOrphaned=false;
				}
				context.currentArrayBufferBinding=null;
			}
			var data:Float32Array=null,count=4;
			function fill(value:Float):Void {data=new Float32Array(count*factor);for(i in 0...data.length)data[i]=value;}
			function upload():Void switch(kind) {
				case "selector":context.uploadSelectorData(data,count);
				case "secondary":context.uploadSecondarySelectorData(data,count);
				case "sampling":var info=BatchTextureInfo.single();info.samplingData=data;info.samplingVertexCount=count;context.configureSourceSampling(samplingHandle,info,count);
				default:context.uploadParticleInstanceData(data,count);
			}
			function probe(label:String):Void {
				context.drawMeshBatch(image.vertexData.rawData,4,image.indexData.rawData,6,BlendMode.NORMAL,BatchTextureInfo.single(),1,true);
				context.bindArrayBuffer(buffer());
				GL.vertexAttribPointer(context.colorLocation,1,GL.FLOAT,false,4,0);
				GL.drawElements(GL.TRIANGLES,6,GL.UNSIGNED_SHORT,0);
				context.activeVertexBuffer=null;
				var pixels=context.captureRenderTarget(output.renderTarget),color=pixels.getPixel32(3,3);
				check((color==0xFF400000 || color==0xFF3F0000) && pixels.getPixel32(0,0)==0xFF112233,label+": GPU storage contains retry data within original clip");pixels.dispose();
			}
			for(stage in ["cold","growth","warm"]) {
				var specs=[{method:"bufferSubData",nil:false},{method:"bindBuffer",nil:false}];
				if(stage!="warm")specs.push({method:"bufferData",nil:false});
				#if !(js && html5)
				else specs.push({method:"bufferData",nil:false}); // Per-frame orphan of existing storage.
				#end
				if((kind=="particle" || kind=="sampling") && stage=="cold")specs.push({method:"createBuffer",nil:true});
				for(spec in specs) {
					cases++;var label=kind+":"+stage+":"+spec.method;
					reset();count=4;fill(0.75);
					if(stage!="cold") {begin();upload();context.endFrame();}
					if(stage=="growth")count=capacity()+1;
					fill(0.25);begin();context.bindArrayBuffer(null);
					var before=capacity(),framebuffer=GL.getParameter(GL.FRAMEBUFFER_BINDING);
					var fault=RetainedAllocationFaults.install(spec.method,1,spec.nil),caught:Dynamic=null;
					try upload()catch(error:Dynamic)caught=error;
					fault.restore();
					check(fault.triggered && caught!=null,label+": failure propagated");
					if(!spec.nil)check(caught==fault.error,label+": original exception preserved");
					if(spec.method=="bufferData" || spec.nil)check(capacity()==before,label+": failed allocation does not publish capacity");
					check(context.isFrameActive() && context.frameStateStack.length==1 && context.clipStateStack.length==1,label+": parent scope retained");
					check(context.currentFramebuffer==framebuffer && GL.getParameter(GL.FRAMEBUFFER_BINDING)==framebuffer && GL.isEnabled(GL.SCISSOR_TEST) && context.currentScissorWidth==4,label+": framebuffer and scissor retained");
					// Retry immediately, before another frame resets orphan/binding state.
					upload();
					check(GL.getBufferParameter(GL.ARRAY_BUFFER,GL.BUFFER_SIZE)==capacity()*(kind=="sampling"?1:factor)*4,label+": retry allocates complete storage");
					probe(label);context.endFrame();
					check(GL.getError()==GL.NO_ERROR,label+": no GL error after retry");
					// A later frame must also replace the data, not rely on the retry's state.
					begin();upload();probe(label+": next frame");context.endFrame();
					check(GL.getError()==GL.NO_ERROR,label+": next frame remains valid");
				}
			}
			#if !(js && html5)
			reset();count=4;fill(0.25);begin();
			var duplicate=RetainedAllocationFaults.install("bufferData",2,false),caught:Dynamic=null;
			try upload()catch(error:Dynamic)caught=error;
			duplicate.restore();
			check(!duplicate.triggered && caught==null,kind+": new capacity is not orphaned twice");
			context.endFrame();
			#end
		}
		image.dispose();source.dispose();output.dispose();
		return {success:errors.length==0,assertions:checks,errors:errors,cases:cases};
	}
}
