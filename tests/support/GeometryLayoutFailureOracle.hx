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
import gx.runtime.Viewport;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import lime.graphics.opengl.GL;
import lime.utils.Float32Array;

/** Warm unit/direct/retained layouts and owned VAO transitions on real GL. */
@:access(gx._internal.lime.rendering.GLRenderContext)
class GeometryLayoutFailureOracle
{
	public static function run(context:GLRenderContext):Dynamic
	{
		var checks=0,cases=0,errors:Array<String>=[];
		function check(ok:Bool,label:String):Void {checks++;if(!ok && errors.length<70)errors.push(label);}
		function enabled(location:Int):Bool {var value:Dynamic=GL.getVertexAttrib(location,GL.VERTEX_ATTRIB_ARRAY_ENABLED);return value==true || value==1;}
		context.getMaxBatchTextureSlots();context.ensureSimpleQuadInitialized();
		var white=Texture.fromColor(8,8,0xFFFFFF),image=new Image(white),green=new Image(white),mesh=new MeshBatch();green.color=0x00FF00;mesh.addMesh(green);
		var output=new RenderTexture(null,8,8,true,true,1),filter=new ColorMatrixFilter(),matrix=new Matrix();
		var direct=context.getDirectMeshProgram(),selector=context.getMultiSamplerProgram(2),selectors=new Float32Array([1,1,1,1]);
		function begin():Void {
			context.beginFrame(new Viewport(0,0,8,8),matrix,0x112233,1,true,output.renderTarget);
			context.pushClipRect(new Rectangle(2,2,4,4));
		}
		function pixels(expected:Int,label:String):Void {
			var capture=context.captureRenderTarget(output.renderTarget);
			check(capture.getPixel32(3,3)==expected && capture.getPixel32(0,0)==0xFF112233,label+": pixels/clip");capture.dispose();
		}
		function ordinary(label:String):Void {
			context.drawMeshBatch(image.vertexData.rawData,4,image.indexData.rawData,6,BlendMode.NORMAL,BatchTextureInfo.single(),1,true);pixels(0xFFFFFFFF,label);
		}
		function extras():Void context.drawMeshBatch(image.vertexData.rawData,4,image.indexData.rawData,6,BlendMode.NORMAL,BatchTextureInfo.multiSampler([white,white],selectors,4),1,true);
		function extraCleared(label:String):Void {
			check(context.activeCustomVertexAttributeLocations.length==0,label+": extra tracking cleared");
			if(selector.selectorLocation!=context.positionLocation && selector.selectorLocation!=context.texCoordLocation && selector.selectorLocation!=context.colorLocation)check(!enabled(selector.selectorLocation),label+": default selector array disabled");
		}
		var kinds=["fast_quad","unit_filter","standalone","retained_buffers"];
		#if !(js && html5)
		kinds.push("retained_vao");
		#end
		for(kind in kinds) {
			var retained=StringTools.startsWith(kind,"retained"),revision=6000+kinds.indexOf(kind);
			if(retained) {
				begin();extras();context.beginRetainedFrameCapture(revision);
				var optional:RetainedAllocationFaults=null;
				#if !(js && html5)
				if(kind=="retained_buffers")optional=RetainedAllocationFaults.install("createVertexArray",1,true);
				#end
				context.drawMeshBatch(green.vertexData.rawData,4,green.indexData.rawData,6,BlendMode.NORMAL,BatchTextureInfo.single(white),1,true);
				if(optional!=null)optional.restore();
				extraCleared(kind+": capture transition");context.endFrame();
				check(context.hasRetainedFrame(revision),kind+": captured geometry is ready");
				check((context.retainedBatches[0].vertexArray!=null)==(kind=="retained_vao"),kind+": intended retained transport");
			}
			function draw():Void switch(kind) {
				case "fast_quad":context.drawFastQuadMesh(green,matrix,1);
				case "unit_filter":context.drawFilteredQuad(matrix,8,8,1,BlendMode.NORMAL,white,filter);
				case "standalone":context.drawStandaloneMeshBatch(mesh,matrix,1);
				default:context.replayRetainedFrame(revision);
			}
			// Prime resources, then prove successful selector -> geometry -> default transitions.
			begin();ordinary(kind+": warm seed");draw();context.endFrame();
			begin();extras();draw();pixels(kind=="unit_filter"?0xFFFFFFFF:0xFF00FF00,kind+": selector transition");ordinary(kind+": default continuation");extraCleared(kind+": default continuation");context.endFrame();
			function setup():Void {
				if(kind=="standalone") {
					context.useProgram(direct.program);
					context.bindStandaloneMeshBatchGeometry(context.ensureStandaloneMeshBatchHandle(mesh),direct);
				}
				else draw();
			}
			var methods=kind=="retained_vao"?["bindVertexArray"]:["enableVertexAttribArray","vertexAttribPointer","bindBuffer"];
			for(method in methods) {
				begin();ordinary(kind+": count seed");
				var counter=RetainedAllocationFaults.install(method,0x7FFFFFFF,false);setup();counter.restore();var calls=counter.calls;context.endFrame();
				check(calls>0,kind+": control observes "+method);
				for(call in 1...calls+1) {
					cases++;var label=kind+":"+method+":"+call;
					begin();ordinary(label+": seed");if(kind=="retained_vao")extras();
					var framebuffer=GL.getParameter(GL.FRAMEBUFFER_BINDING),draws=context.getDrawCallCount(),programs=context.shaderProgramCompilations;
					var fault=RetainedAllocationFaults.install(method,call,false),caught:Dynamic=null;
					try setup()catch(error:Dynamic)caught=error;fault.restore();
					check(fault.triggered && caught==fault.error,label+": original failure propagated");
					check(context.activeVertexBuffer==null && context.activeIndexBuffer==null,label+": incomplete layout not cached");
					check(context.currentProgramBinding==context.program && GL.getParameter(GL.CURRENT_PROGRAM)==context.program,label+": main program restored");
					extraCleared(label+": immediate cleanup");
					check(context.getDrawCallCount()==draws,label+": failed setup is not a draw");
					check(context.shaderProgramCompilations==programs && fault.buffers.length==0 && fault.arrays.length==0,label+": warm failure does not rebuild resources");
					check(context.frameStateStack.length==1 && context.clipStateStack.length==1 && context.currentFramebuffer==framebuffer && GL.getParameter(GL.FRAMEBUFFER_BINDING)==framebuffer && GL.isEnabled(GL.SCISSOR_TEST) && context.currentScissorWidth==4,label+": parent target/clip retained");
					#if !(js && html5)
					check(GLBindings.vertexArray()==context.currentVertexArrayBinding,label+": VAO binding cache matches GL");
					#end
					if(retained)check(context.hasRetainedFrame(revision),label+": valid retained geometry remains reusable");
					// No test-side repair before either continuation or specialized retry.
					ordinary(label+": continuation");GL.clearColor(0,0,0,1);GL.clear(GL.COLOR_BUFFER_BIT);draw();pixels(kind=="unit_filter"?0xFFFFFFFF:0xFF00FF00,label+": retry");ordinary(label+": after retry");extraCleared(label+": after retry");context.endFrame();
					check(GL.getError()==GL.NO_ERROR,label+": no GL errors");
				}
			}
			// A frame ending in a retained VAO must also permit normal geometry next frame.
			begin();draw();context.endFrame();begin();ordinary(kind+": next frame");draw();pixels(kind=="unit_filter"?0xFFFFFFFF:0xFF00FF00,kind+": next-frame retry");ordinary(kind+": next-frame continuation");context.endFrame();
			#if !(js && html5)
			if(kind=="retained_vao") {
				var batch=context.retainedBatches[0];
				for(destination in ["ordinary","fast_quad","unit_filter","standalone"]) {
					cases++;var label="vao-exit:"+destination;
					function leave():Void switch(destination) {
						case "fast_quad":context.drawFastQuadMesh(green,matrix,1);
						case "unit_filter":context.drawFilteredQuad(matrix,8,8,1,BlendMode.NORMAL,white,filter);
						case "standalone":context.drawStandaloneMeshBatch(mesh,matrix,1);
						default:context.drawMeshBatch(image.vertexData.rawData,4,image.indexData.rawData,6,BlendMode.NORMAL,BatchTextureInfo.single(),1,true);
					}
					begin();context.replayRetainedFrame(revision);var draws=context.getDrawCallCount(),framebuffer=GL.getParameter(GL.FRAMEBUFFER_BINDING);
					var fault=RetainedAllocationFaults.install("bindVertexArray",1,false),caught:Dynamic=null;
					try leave()catch(error:Dynamic)caught=error;fault.restore();
					check(fault.triggered && caught==fault.error,label+": original default-VAO bind failure propagated");
					check(GLBindings.vertexArray()==batch.vertexArray && context.currentVertexArrayBinding==batch.vertexArray,label+": failed exit preserves actual owned VAO binding");
					check(GL.getParameter(GL.ELEMENT_ARRAY_BUFFER_BINDING)==batch.indexBuffer,label+": retained element binding unchanged");
					check(context.activeVertexBuffer==null && context.activeIndexBuffer==null && context.currentProgramBinding==context.program,label+": interrupted default layout invalidated");
					check(context.hasRetainedFrame(revision) && GL.isBuffer(batch.vertexBuffer) && GL.isBuffer(batch.indexBuffer),label+": retained resources stay ready");
					check(context.getDrawCallCount()==draws && context.currentFramebuffer==framebuffer && GL.getParameter(GL.FRAMEBUFFER_BINDING)==framebuffer && context.frameStateStack.length==1 && context.clipStateStack.length==1 && GL.isEnabled(GL.SCISSOR_TEST),label+": parent scope and draw count retained");
					ordinary(label+": immediate continuation");GL.clearColor(0,0,0,1);GL.clear(GL.COLOR_BUFFER_BIT);leave();pixels(destination=="ordinary" || destination=="unit_filter"?0xFFFFFFFF:0xFF00FF00,label+": retry");
					context.replayRetainedFrame(revision);pixels(0xFF00FF00,label+": retained replay remains intact");ordinary(label+": final continuation");context.endFrame();check(GL.getError()==GL.NO_ERROR,label+": no GL errors");
				}
			}
			#end
		}
		context.clearRetainedBatches();mesh.dispose();green.dispose();image.dispose();white.dispose();filter.dispose();output.dispose();
		return {success:errors.length==0,assertions:checks,errors:errors,cases:cases,kinds:kinds.length};
	}
}
