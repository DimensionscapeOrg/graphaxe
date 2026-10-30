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

/** Real GL uploads, with one entry point failing before it changes GPU storage. */
@:access(gx._internal.lime.rendering.GLRenderContext)
@:access(gx.display.MeshBatch)
class GeometryUploadFailureOracle
{
	public static function run(context:GLRenderContext):Dynamic
	{
		var checks=0, errors:Array<String>=[], cases=0;
		function check(ok:Bool,label:String):Void {checks++;if(!ok && errors.length<50)errors.push(label);}
		context.getMaxBatchTextureSlots();
		var output=new RenderTexture(null,8,8,true,true,1), source=Texture.fromColor(8,8,0x55AA33), image=new Image(source);
		function begin():Void {
			context.beginFrame(new Viewport(0,0,8,8),new Matrix(),0x112233,1,true,output.renderTarget);
			context.pushClipRect(new Rectangle(2,2,4,4));
		}
		for(transport in ["stream","standalone"])for(stage in ["cold","dirty","growth"])
		{
			var specs=[{method:"bufferSubData",call:1,nil:false}];
			if(stage!="dirty") {
				specs.push({method:"bufferData",call:1,nil:false});
				if(transport=="standalone")specs.push({method:"bufferData",call:2,nil:false});
			}
			if(transport=="standalone")specs.push({method:"bufferSubData",call:2,nil:false});
			if(stage=="cold") {
				specs.push({method:"createBuffer",call:1,nil:true});
				if(transport=="standalone")specs.push({method:"createBuffer",call:2,nil:true});
			}
			for(spec in specs) {
				cases++;
				var label=transport+":"+stage+":"+spec.method+":"+spec.call;
				// Fresh stream slot and mesh for each cold/growth test.
				for(handle in context.geometryStreams)if(handle.buffer!=null)GL.deleteBuffer(handle.buffer);
				context.geometryStreams=[];context.invalidateRenderStateCache();
				var mesh=new MeshBatch();image.color=0xFFFFFF;mesh.addMesh(image);
				var copies=1;
				function draw():Void {
					if(transport=="standalone")context.drawStandaloneMeshBatch(mesh,new Matrix(),1);
					else context.drawMeshBatch(mesh.vertexData.rawData,mesh.numVertices,mesh.indexData.rawData,mesh.numIndices,BlendMode.NORMAL,BatchTextureInfo.single(source),copies,true);
				}
				if(stage!="cold") {begin();draw();context.endFrame();}
				image.color=0xFF0000;mesh.clear();mesh.addMesh(image);
				if(stage=="growth") {for(_ in 0...20)mesh.addMesh(image);copies=21;}
				begin();
				var framebuffer=GL.getParameter(GL.FRAMEBUFFER_BINDING);
				var oldHandle=mesh._standaloneHandle;
				var oldVertex=oldHandle!=null?oldHandle.vertexBuffer:null,oldIndex=oldHandle!=null?oldHandle.indexBuffer:null;
				var fault=RetainedAllocationFaults.install(spec.method,spec.call,spec.nil), caught:Dynamic=null;
				try draw()catch(error:Dynamic)caught=error;
				fault.restore();
				check(fault.triggered && caught!=null,label+": failure propagated");
				if(!spec.nil)check(caught==fault.error,label+": original exception preserved");
				if(transport=="standalone") {
					check(fault.allReleasedOnce(),label+": partial buffers deleted exactly once");
					check((oldVertex==null || !GL.isBuffer(oldVertex)) && (oldIndex==null || !GL.isBuffer(oldIndex)),label+": failed mesh storage retired before retry");
				}
				check(context.isFrameActive() && context.frameStateStack.length==1 && context.clipStateStack.length==1,label+": parent scope retained");
				check(context.currentFramebuffer==framebuffer && GL.getParameter(GL.FRAMEBUFFER_BINDING)==framebuffer && GL.isEnabled(GL.SCISSOR_TEST) && context.currentScissorWidth==4,label+": framebuffer and clip retained");
				context.endFrame();
				// Exactly the same source and mesh revisions, revisiting the stream slot next frame.
				begin();draw();context.endFrame();
				var pixels=context.captureRenderTarget(output.renderTarget);
				check(pixels.getPixel32(3,3)==0xFF550000 && pixels.getPixel32(0,0)==0xFF112233,label+": unchanged retry uploads correct pixels");pixels.dispose();
				check(GL.getError()==GL.NO_ERROR,label+": no GL error after retry");
				mesh.dispose();
			}
		}
		// Canonical indices must not publish capacity until storage exists.
		for(stage in ["cold","growth"])for(spec in [{method:"bufferData",nil:false},{method:"createBuffer",nil:true}]) {
			if(stage=="growth" && spec.nil)continue;
			cases++;var label="canonical:"+stage+":"+spec.method;
			if(context.canonicalQuadIndexBuffer!=null)GL.deleteBuffer(context.canonicalQuadIndexBuffer);
			context.canonicalQuadIndexBuffer=null;context.canonicalQuadIndexCapacity=0;context.invalidateRenderStateCache();
			if(stage=="growth")context.ensureCanonicalQuadIndexCapacity(1);
			var before=context.canonicalQuadIndexCapacity, required=stage=="growth"?before+1:1;
			var fault=RetainedAllocationFaults.install(spec.method,1,spec.nil),caught:Dynamic=null;
			try context.ensureCanonicalQuadIndexCapacity(required)catch(error:Dynamic)caught=error;
			fault.restore();
			check(fault.triggered && caught!=null,label+": failure propagated");
			check(context.canonicalQuadIndexCapacity==before,label+": failed capacity not published");
			context.ensureCanonicalQuadIndexCapacity(required);
			context.bindIndexBuffer(context.canonicalQuadIndexBuffer);
			check(GL.getBufferParameter(GL.ELEMENT_ARRAY_BUFFER,GL.BUFFER_SIZE)==context.canonicalQuadIndexCapacity*12,label+": retry allocates complete index storage");
			check(GL.getError()==GL.NO_ERROR,label+": no GL error after retry");
		}
		for(kind in ["vertex","index"]) {
			cases++;var label="fallback:"+kind;
			var before=kind=="vertex"?context.currentVertexCapacity:context.currentIndexCapacity,required=before+1;
			function ensure():Void {if(kind=="vertex")context.ensureVertexCapacity(required);else context.ensureIndexCapacity(required);}
			var fault=RetainedAllocationFaults.install("bufferData",1,false),caught:Dynamic=null;
			try ensure()catch(error:Dynamic)caught=error;
			fault.restore();
			check(fault.triggered && caught==fault.error,label+": original failure propagated");
			check((kind=="vertex"?context.currentVertexCapacity:context.currentIndexCapacity)==before,label+": failed capacity not published");
			ensure();
			var target=kind=="vertex"?GL.ARRAY_BUFFER:GL.ELEMENT_ARRAY_BUFFER;
			var bytes=kind=="vertex"?context.currentVertexCapacity*4:context.currentIndexCapacity*2;
			check(GL.getBufferParameter(target,GL.BUFFER_SIZE)==bytes,label+": retry allocates complete storage");
			check(GL.getError()==GL.NO_ERROR,label+": no GL error after retry");
		}
		image.dispose();source.dispose();output.dispose();
		return {success:errors.length==0,assertions:checks,errors:errors,cases:cases};
	}
}
