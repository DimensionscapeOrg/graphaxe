package support;

import gx._internal.lime.rendering.GLBindings;
import gx._internal.lime.rendering.GLRenderContext;
import gx.display.BlendMode;
import gx.display.Image;
import gx.display.MeshBatch;
import gx.filters.ColorMatrixFilter;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.rendering.BatchTextureInfo;
import gx.rendering.Material;
import gx.rendering.SDFMaterial;
import gx.rendering.ShaderEffect;
import gx.rendering.ShaderMaterial;
import gx.rendering.TextureBatchMode;
import gx.rendering.VertexDataAttribute;
import gx.rendering.VertexDataFormat;
import gx.runtime.Viewport;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import lime.graphics.opengl.GL;
import lime.utils.Float32Array;

/** Submission exceptions, completed-work accounting and retained capture ownership. */
@:access(gx._internal.lime.rendering.GLRenderContext)
class DrawSubmissionFailureOracle
{
	public static function run(context:GLRenderContext):Dynamic
	{
		var checks=0,cases=0,errors:Array<String>=[];
		function check(ok:Bool,label:String):Void {checks++;if(!ok && errors.length<80)errors.push(label);}
		context.getMaxBatchTextureSlots();context.profilingEnabled=true;
		var arrays=context.supportsTextureArrays(),instancing=context.supportsParticleInstancing();
		var white=Texture.fromColor(8,8,0xFFFFFF),empty=Texture.fromColor(8,8,0,0),red=Texture.fromColor(8,8,0xFF0000);
		var image=new Image(white),green=new Image(white),mesh=new MeshBatch();green.color=0x00FF00;mesh.addMesh(green);
		var output=new RenderTexture(null,8,8,true,true,1),matrix=new Matrix(),filter=new ColorMatrixFilter(),indexedFilter=new IndexedSubmissionFilter();
		var first=new TextureArrayFamily("draw-failure-a"),second=new TextureArrayFamily("draw-failure-b");
		first.addTexture(empty);first.addTexture(red);second.addTexture(empty);second.addTexture(white);
		var selectors=new Float32Array([1,1,1,1]),sampling=new Float32Array(24);
		for(i in 0...4){sampling[i*6+2]=1;sampling[i*6+3]=1;sampling[i*6+4]=1;sampling[i*6+5]=1;}
		var format=new VertexDataFormat(VertexDataFormat.STANDARD.attributes.concat([new VertexDataAttribute("offsetX",8,1),new VertexDataAttribute("offsetY",9,1)]),10);
		var custom=new Float32Array(40);for(vertex in 0...4)for(i in 0...8)custom[vertex*10+i]=green.vertexData.rawData[vertex*8+i];
		var shader=new ShaderMaterial(null,new SubmissionFailureEffect());shader.customVertexFormat=format;
		var sdf=new SDFMaterial();sdf.mode="shadow";sdf.shadowOffsetX=1;
		var particles=new Float32Array([1,0,0,1, 0,0,1,1, 0,0,8,8, 0,0,1,1, 0,1,0,1]);
		function begin():Void {
			context.beginFrame(new Viewport(0,0,8,8),matrix,0x112233,1,true,output.renderTarget);context.pushClipRect(new Rectangle(2,2,4,4));
		}
		function pixels(expected:Int,label:String):Void {
			var capture=context.captureRenderTarget(output.renderTarget);check(capture.getPixel32(3,3)==expected && capture.getPixel32(0,0)==0xFF112233,label+": actual pixels/clip");capture.dispose();
		}
		function ordinary(label:String):Void {
			context.drawMeshBatch(image.vertexData.rawData,4,image.indexData.rawData,6,BlendMode.NORMAL,BatchTextureInfo.single(),1,true);pixels(0xFFFFFFFF,label);
		}
		function counts():Dynamic {
			var m=context.frameMetrics;
			return {draws:context.getDrawCallCount(),quads:context.renderedQuadCount,fast:m.fastQuadDrawCalls,mesh:m.meshBatchDrawCalls,single:m.singleTextureBatchDrawCalls,multi:m.multiTextureBatchDrawCalls,arrays:m.arrayTextureBatchDrawCalls,retained:m.retainedReplayDrawCalls,textured:m.texturedQuadDrawCalls};
		}
		function recovered(label:String):Void {
			check(context.activeCustomVertexAttributeLocations.length==0,label+": extra attributes cleaned up");
			check(context.activeVertexBuffer==null && context.activeIndexBuffer==null && context.activeSelectorBuffer==null && context.activeSecondarySelectorBuffer==null,label+": layout caches invalidated");
			check(context.currentProgramBinding==context.program && GL.getParameter(GL.CURRENT_PROGRAM)==context.program,label+": main program restored");
			#if !(js && html5)
			check(GLBindings.vertexArray()==context.currentVertexArrayBinding,label+": actual VAO binding remains accurately cached");
			#end
		}
		function checkExtras(locations:Array<Int>,label:String):Void {
			for(location in locations)if(location!=context.positionLocation && location!=context.texCoordLocation && location!=context.colorLocation) {
				var value:Dynamic=GL.getVertexAttrib(location,GL.VERTEX_ATTRIB_ARRAY_ENABLED);
				check(value==false || value==0,label+": actual extra array disabled "+location);
			}
		}
		var kinds=["single","multi","sdf_single","sdf_multi","material_single","material_multi","fast_quad","unit_filter","indexed_filter","textured","standalone","retained_buffers"];
		if(arrays)for(kind in ["array","multi_array","sdf_array","material_array"])kinds.push(kind);
		if(instancing){kinds.push("particle_single");kinds.push("particle_multi");if(arrays)kinds.push("particle_array");}
		#if !(js && html5)
		kinds.push("retained_vao");
		#end
		for(kind in kinds) {
			var retained=StringTools.startsWith(kind,"retained"),particle=StringTools.startsWith(kind,"particle"),isSdf=StringTools.startsWith(kind,"sdf"),isMaterial=StringTools.startsWith(kind,"material");
			var mode=kind=="multi_array"?TextureBatchMode.MULTI_ARRAY_SAMPLER:kind.indexOf("array")>=0?TextureBatchMode.TEXTURE_ARRAY:kind.indexOf("multi")>=0?TextureBatchMode.MULTI_SAMPLER:TextureBatchMode.SINGLE;
			var info=switch(mode){case MULTI_ARRAY_SAMPLER:BatchTextureInfo.multiArraySampler([empty,white],[first,second],selectors,4,selectors,4);case TEXTURE_ARRAY:BatchTextureInfo.textureArray(second,selectors,4);case MULTI_SAMPLER:BatchTextureInfo.multiSampler([empty,white],selectors,4);default:BatchTextureInfo.single(white);};
			if(isSdf){info.samplingData=sampling;info.samplingVertexCount=4;}
			var material:Material=isSdf?sdf:isMaterial?shader:null,revision=7200+kinds.indexOf(kind);
			if(retained) {
				begin();context.beginRetainedFrameCapture(revision);
				for(i in 0...2) {
					var optional:RetainedAllocationFaults=null;
					#if !(js && html5)
					if(kind=="retained_buffers")optional=RetainedAllocationFaults.install("createVertexArray",1,true);
					#end
					context.drawMeshBatch(green.vertexData.rawData,4,green.indexData.rawData,6,BlendMode.NORMAL,BatchTextureInfo.single(white),1,true);
					if(optional!=null)optional.restore();
				}
				context.endFrame();check(context.hasRetainedFrame(revision),kind+": two-batch fixture ready");
				for(batch in context.retainedBatches)check((batch.vertexArray!=null)==(kind=="retained_vao"),kind+": intended replay transport");
			}
			function draw():Void switch(kind) {
				case "fast_quad":context.drawFastQuadMesh(green,matrix,1);
				case "unit_filter":context.drawFilteredQuad(matrix,8,8,1,BlendMode.NORMAL,white,filter);
				case "indexed_filter":context.drawFilteredQuad(matrix,8,8,1,BlendMode.NORMAL,white,indexedFilter);
				case "textured":context.drawTexturedQuad(matrix,8,8,1,BlendMode.NORMAL,white);
				case "standalone":context.drawStandaloneMeshBatch(mesh,matrix,1);
				case "retained_buffers","retained_vao":context.replayRetainedFrame(revision);
				default:if(particle)context.drawParticleBatch(particles,1,BlendMode.NORMAL,info);else context.drawMeshBatch(isMaterial?custom:green.vertexData.rawData,4,green.indexData.rawData,6,BlendMode.NORMAL,info,1,true,null,material);
			}
			var method=particle?"drawArraysInstanced":kind=="fast_quad" || kind=="unit_filter"?"drawArrays":"drawElements";
			begin();draw();var extras=context.activeCustomVertexAttributeLocations.copy();context.endFrame();
			for(call in 1...(retained?3:2)) {
				cases++;var label=kind+":"+call;begin();ordinary(label+": seed");
				var expected=counts(),framebuffer=GL.getParameter(GL.FRAMEBUFFER_BINDING);
				if(retained && call==2){expected.draws++;expected.quads++;expected.retained++;}
				var fault=RetainedAllocationFaults.install(method,call,false,false,context.particleInstancingExtension),caught:Dynamic=null;
				try draw()catch(error:Dynamic)caught=error;fault.restore();
				check(fault.triggered && caught==fault.error,label+": original submission exception propagated");recovered(label);checkExtras(extras,label);
				check(haxe.Json.stringify(counts())==haxe.Json.stringify(expected),label+": only completed submissions counted");
				check(context.frameStateStack.length==1 && context.clipStateStack.length==1 && context.currentFramebuffer==framebuffer && GL.getParameter(GL.FRAMEBUFFER_BINDING)==framebuffer && GL.isEnabled(GL.SCISSOR_TEST) && context.currentScissorWidth==4,label+": parent target/clip retained");
				if(retained)check(context.hasRetainedFrame(revision),label+": valid retained geometry not discarded");
				ordinary(label+": immediate continuation");GL.clearColor(0,0,0,1);GL.clear(GL.COLOR_BUFFER_BIT);var count=context.getDrawCallCount();draw();
				check(context.getDrawCallCount()==count+(retained?2:1),label+": retry counted once per submission");pixels(kind=="unit_filter" || kind=="indexed_filter" || kind=="textured"?0xFFFFFFFF:0xFF00FF00,label+": retry");ordinary(label+": after retry");context.endFrame();
				check(GL.getError()==GL.NO_ERROR,label+": no GL errors");
			}
		}
		for(transport in ["batch","standalone"]) {
			cases++;var label="capture:"+transport,revision=7800+(transport=="batch"?0:1);
			function draw():Void {if(transport=="standalone")context.drawStandaloneMeshBatch(mesh,matrix,1);else context.drawMeshBatch(green.vertexData.rawData,4,green.indexData.rawData,6,BlendMode.NORMAL,BatchTextureInfo.single(white),1,true);}
			begin();context.beginRetainedFrameCapture(revision);draw();var earlier=context.retainedBatches.copy(),before=counts();
			var fault=RetainedAllocationFaults.install("drawElements",1,false),caught:Dynamic=null;
			try draw()catch(error:Dynamic)caught=error;fault.restore();
			check(fault.triggered && caught==fault.error,label+": original draw failure propagated");recovered(label);
			check(!context.captureRetainedSupported && context.retainedBatches.length==0,label+": failed capture immediately discarded");
			for(batch in earlier)check(!GL.isBuffer(batch.vertexBuffer) && !GL.isBuffer(batch.indexBuffer),label+": prior captured buffers retired before any reuse");
			check(fault.allReleasedOnce(),label+": pending captured allocations deleted exactly once");
			check(haxe.Json.stringify(counts())==haxe.Json.stringify(before),label+": completed work preserved without failed draw count");pixels(0xFF00FF00,label+": earlier completed draw remains visible");
			ordinary(label+": continuation");context.endFrame();check(!context.hasRetainedFrame(revision),label+": endFrame cannot publish failed capture");
			begin();context.beginRetainedFrameCapture(revision+10);draw();context.endFrame();check(context.hasRetainedFrame(revision+10),label+": later capture succeeds");
			begin();context.replayRetainedFrame(revision+10);pixels(0xFF00FF00,label+": later capture replays");context.endFrame();check(GL.getError()==GL.NO_ERROR,label+": no GL errors");
			// Baseline failure evidence was recorded before cleanup of still-owned captures.
			context.clearRetainedBatches();
		}
		for(transport in ["batch","standalone"]) {
			cases++;var label="capture-upload:"+transport,revision=7900+(transport=="batch"?0:1);
			function draw():Void {if(transport=="standalone")context.drawStandaloneMeshBatch(mesh,matrix,1);else context.drawMeshBatch(green.vertexData.rawData,4,green.indexData.rawData,6,BlendMode.NORMAL,BatchTextureInfo.single(white),1,true);}
			begin();context.beginRetainedFrameCapture(revision);draw();
			// A real edit guarantees upload work after the second capture record is added.
			green.color=0x00CC00;mesh.clear();mesh.addMesh(green);
			var fault=RetainedAllocationFaults.install("bufferSubData",1,false),caught:Dynamic=null;
			try draw()catch(error:Dynamic)caught=error;fault.restore();
			check(fault.triggered && caught==fault.error,label+": original upload exception propagated");
			check(context.retainedBatches.length==2 && context.getDrawCallCount()==1,label+": recorded geometry is not proof of completed submission");
			var pending=context.retainedBatches.copy();context.endFrame();
			check(!context.hasRetainedFrame(revision) && context.retainedBatches.length==0,label+": publication rejects incomplete capture");
			for(batch in pending)check(!GL.isBuffer(batch.vertexBuffer) && !GL.isBuffer(batch.indexBuffer),label+": incomplete capture retired at publication boundary");
			pixels(0xFF00FF00,label+": earlier completed draw remains visible");
			green.color=0x00FF00;mesh.clear();mesh.addMesh(green);
			begin();context.beginRetainedFrameCapture(revision+10);draw();context.endFrame();check(context.hasRetainedFrame(revision+10),label+": later capture succeeds");
			begin();context.replayRetainedFrame(revision+10);pixels(0xFF00FF00,label+": later replay");context.endFrame();check(GL.getError()==GL.NO_ERROR,label+": no GL errors");context.clearRetainedBatches();
		}
		context.profilingEnabled=false;mesh.dispose();green.dispose();image.dispose();first.dispose();second.dispose();white.dispose();empty.dispose();red.dispose();filter.dispose();indexedFilter.dispose();output.dispose();
		return {success:errors.length==0,assertions:checks,errors:errors,cases:cases,kinds:kinds.length,arrays:arrays,instancing:instancing};
	}
}

private class IndexedSubmissionFilter extends ColorMatrixFilter
{
	public override function usesDefaultVertexShaderSource():Bool return false;
}
private class SubmissionFailureEffect extends ShaderEffect
{
	public function new(){super("qa.submission-failure");}
	public override function getVertexSource():String return "void graphaxeEffectVertex(inout vec2 position, inout vec2 texCoord, inout vec4 color, inout float textureIndex) {position += vec2(a_offsetX, a_offsetY);}";
}
