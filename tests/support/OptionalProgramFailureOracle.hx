package support;

import gx._internal.lime.rendering.GLRenderContext;
import gx.filters.ColorMatrixFilter;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.rendering.ShaderEffect;
import gx.rendering.VertexDataFormat;
import gx.runtime.Viewport;
import gx.textures.RenderTexture;
import lime.graphics.opengl.GL;
import lime.graphics.opengl.GLProgram;

/** Cold publication/cleanup plus warm reuse, wrapping actual linked GL programs. */
@:access(gx._internal.lime.rendering.GLRenderContext)
class OptionalProgramFailureOracle
{
	public static function run(context:GLRenderContext):Dynamic
	{
		var checks=0,cases=0,errors:Array<String>=[];
		function check(ok:Bool,label:String):Void {checks++;if(!ok && errors.length<45)errors.push(label);}
		context.getMaxBatchTextureSlots();context.ensureSimpleQuadInitialized();
		var arrays=context.supportsTextureArrays(),output=new RenderTexture(null,8,8,true,true,1),filter=new ColorMatrixFilter(),effect=new ShaderEffect("qa.optional-program");
		function clear():Void {
			GL.useProgram(null);context.currentProgramBinding=null;
			for(handle in [context.arrayProgram,context.directMeshProgram,context.particleProgram,context.particleArrayProgram])if(handle!=null)GL.deleteProgram(handle.program);
			context.arrayProgram=null;context.directMeshProgram=null;context.particleProgram=null;context.particleArrayProgram=null;
			if(context.videoYuvProgram!=null)GL.deleteProgram(context.videoYuvProgram);context.videoYuvProgram=null;
			for(cache in [context.multiSamplerPrograms,context.multiArraySamplerPrograms]){for(handle in cache)GL.deleteProgram(handle.program);cache.clear();}
			for(handle in context.particleMultiSamplerPrograms)GL.deleteProgram(handle.program);context.particleMultiSamplerPrograms.clear();
			context.clearDistanceFieldPrograms();context.clearShaderMaterialPrograms();context.clearFilterPrograms();
		}
		var kinds=["multi","direct","particle","particle_multi","sdf","sdf_multi","material","material_multi","filter_unit","filter_custom","video"];
		if(arrays)for(kind in ["array","multi_array","particle_array","sdf_array","material_array"])kinds.push(kind);
		for(kind in kinds) {
			function create():GLProgram return switch(kind) {
				case "multi":context.getMultiSamplerProgram(2).program;
				case "multi_array":context.getMultiArraySamplerProgram(2).program;
				case "direct":context.getDirectMeshProgram().program;
				case "array":context.getArrayProgram().program;
				case "particle":context.getParticleProgram().program;
				case "particle_multi":context.getParticleMultiSamplerProgram(2).program;
				case "particle_array":context.getParticleArrayProgram().program;
				case "sdf":context.getDistanceFieldProgram(SINGLE,"shadow",false,1,true).program;
				case "sdf_multi":context.getDistanceFieldProgram(MULTI_SAMPLER,"shadow",false,2,true).program;
				case "sdf_array":context.getDistanceFieldProgram(TEXTURE_ARRAY,"shadow",false,1,true).program;
				case "material":context.getShaderMaterialProgram(SINGLE,effect,VertexDataFormat.STANDARD,1,0).program;
				case "material_multi":context.getShaderMaterialProgram(MULTI_SAMPLER,effect,VertexDataFormat.STANDARD,2,0).program;
				case "material_array":context.getShaderMaterialProgram(TEXTURE_ARRAY,effect,VertexDataFormat.STANDARD,1,0).program;
				case "filter_unit":context.getFilterProgram(filter).program;
				case "filter_custom":var cached=context.filterPrograms.get("qa.optional.custom");(cached!=null?cached:context.createFilterProgram("qa.optional.custom",false,GLRenderContext.VERTEX_SHADER,GLRenderContext.FRAGMENT_SHADER)).program;
				default:context.ensureVideoYuvInitialized();context.videoYuvProgram;
			};
			function present():Bool return switch(kind) {
				case "multi":context.multiSamplerPrograms.iterator().hasNext();
				case "multi_array":context.multiArraySamplerPrograms.iterator().hasNext();
				case "direct":context.directMeshProgram!=null;
				case "array":context.arrayProgram!=null;
				case "particle":context.particleProgram!=null;
				case "particle_multi":context.particleMultiSamplerPrograms.iterator().hasNext();
				case "particle_array":context.particleArrayProgram!=null;
				case "sdf","sdf_multi","sdf_array":context.distanceFieldPrograms.iterator().hasNext();
				case "material","material_multi","material_array":context.shaderMaterialPrograms.iterator().hasNext();
				case "filter_unit","filter_custom":context.filterPrograms.iterator().hasNext();
				default:context.videoYuvProgram!=null;
			};
			var specs=[{method:"createProgram",call:1,nil:true}];
			for(method in ["getUniformLocation","getAttribLocation"]) {
				clear();
				var counter=RetainedAllocationFaults.install(method,0x7FFFFFFF,false);
				create();counter.restore();
				check(counter.calls>0,kind+": control queries "+method);
				specs.push({method:method,call:1,nil:false});
				if(counter.calls>1)specs.push({method:method,call:counter.calls,nil:false});
			}
			for(spec in specs) {
				clear();cases++;var label=kind+":"+spec.method+":"+spec.call;
				context.beginFrame(new Viewport(0,0,8,8),new Matrix(),0x112233,1,true,output.renderTarget);context.pushClipRect(new Rectangle(2,2,4,4));
				var framebuffer=GL.getParameter(GL.FRAMEBUFFER_BINDING),compiled=context.batchShaderCompilations;
				var fault=RetainedAllocationFaults.install(spec.method,spec.call,spec.nil,true),caught:Dynamic=null;
				try create()catch(error:Dynamic)caught=error;
				fault.restore();
				check(fault.triggered && caught!=null,label+": failure propagated");
				if(!spec.nil)check(caught==fault.error,label+": original exception preserved");
				check(!present(),label+": partial program is not cached");
				check(fault.allReleasedOnce(),label+": uncommitted program deleted exactly once");
				check(context.batchShaderCompilations==compiled,label+": failed metadata setup is not a completed batch compilation");
				check(context.frameStateStack.length==1 && context.clipStateStack.length==1 && context.currentFramebuffer==framebuffer && GL.getParameter(GL.FRAMEBUFFER_BINDING)==framebuffer && GL.isEnabled(GL.SCISSOR_TEST) && context.currentScissorWidth==4,label+": parent scope/framebuffer/clip retained");
				var program=create();
				check(present() && GL.getProgramParameter(program,GL.LINK_STATUS)!=0,label+": retry publishes linked program");
				var warm=RetainedAllocationFaults.install("createProgram",1,false),reused:GLProgram=null; caught=null;
				try reused=create()catch(error:Dynamic)caught=error;
				warm.restore();
				check(!warm.triggered && caught==null && reused==program,label+": warm reuse does not compile again");
				check(GL.getError()==GL.NO_ERROR,label+": failure/retry leaves no GL error");
				context.endFrame();
				// Also clean up deliberately failing baseline runs whose program was never owned.
				for(pending in fault.programs)if(fault.deletedPrograms.indexOf(pending)<0 && pending!=program)GL.deleteProgram(pending);
			}
		}
		clear();output.dispose();
		return {success:errors.length==0,assertions:checks,errors:errors,cases:cases,kinds:kinds.length};
	}
}
