package support;

import gx._internal.lime.rendering.GLRenderContext;
import gx._internal.lime.rendering.MeshProgramHandle;
import gx.display.BlendMode;
import gx.display.Image;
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

/** Actual selector draws, transitions and same-frame retries, with real GL faults. */
@:access(gx._internal.lime.rendering.GLRenderContext)
class SelectorAttributeFailureOracle
{
	public static function run(context:GLRenderContext):Dynamic
	{
		var checks=0,cases=0,errors:Array<String>=[];
		function check(ok:Bool,label:String):Void {checks++;if(!ok && errors.length<70)errors.push(label);}
		function enabled(location:Int):Bool {
			var value:Dynamic=GL.getVertexAttrib(location,GL.VERTEX_ATTRIB_ARRAY_ENABLED);
			return value==true || value==1;
		}
		context.getMaxBatchTextureSlots();var arrays=context.supportsTextureArrays();
		var output=new RenderTexture(null,8,8,true,true,1),white=Texture.fromColor(8,8,0xFFFFFF),red=Texture.fromColor(8,8,0xFF0000),empty=Texture.fromColor(8,8,0,0),image=new Image(white);
		var first=new TextureArrayFamily("selector-failure-a"),second=new TextureArrayFamily("selector-failure-b");
		first.addTexture(empty);first.addTexture(red);second.addTexture(empty);second.addTexture(white);
		var selectors=new Float32Array([1,1,1,1]),sampling=new Float32Array(24);
		for(i in 0...4){sampling[i*6+2]=1;sampling[i*6+3]=1;sampling[i*6+4]=1;sampling[i*6+5]=1;}
		var vertices=new Float32Array(image.vertexData.rawData.length);vertices.set(image.vertexData.rawData);
		for(i in 0...4){vertices[i*8+4]=0;vertices[i*8+5]=1;vertices[i*8+6]=0;}
		var format=new VertexDataFormat(VertexDataFormat.STANDARD.attributes.concat([new VertexDataAttribute("offsetX",8,1),new VertexDataAttribute("offsetY",9,1)]),10);
		var custom=new Float32Array(40);for(vertex in 0...4)for(i in 0...8)custom[vertex*10+i]=vertices[vertex*8+i];
		var shader=new ShaderMaterial(null,new SelectorFailureEffect());shader.customVertexFormat=format;
		var sdf=new SDFMaterial();sdf.mode="shadow";sdf.shadowOffsetX=1;
		function begin():Void {
			context.beginFrame(new Viewport(0,0,8,8),new Matrix(),0x112233,1,true,output.renderTarget);
			context.pushClipRect(new Rectangle(2,2,4,4));
		}
		function pixels(expected:Int,label:String):Void {
			var capture=context.captureRenderTarget(output.renderTarget);
			check(capture.getPixel32(3,3)==expected && capture.getPixel32(0,0)==0xFF112233,label+": pixels/clip");capture.dispose();
		}
		function ordinary(label:String):Void {
			context.drawMeshBatch(image.vertexData.rawData,4,image.indexData.rawData,6,BlendMode.NORMAL,BatchTextureInfo.single(),1,true);
			pixels(0xFFFFFFFF,label);
		}
		var kinds=["multi","sdf_multi","material_multi"];
		if(arrays)for(kind in ["array","multi_array","sdf_array","material_array"])kinds.push(kind);
		for(kind in kinds) {
			var mode=kind=="multi_array"?TextureBatchMode.MULTI_ARRAY_SAMPLER:kind.indexOf("array")>=0?TextureBatchMode.TEXTURE_ARRAY:TextureBatchMode.MULTI_SAMPLER;
			var isSdf=StringTools.startsWith(kind,"sdf"),isMaterial=StringTools.startsWith(kind,"material");
			var info=switch(mode){case MULTI_ARRAY_SAMPLER:BatchTextureInfo.multiArraySampler([empty,white],[first,second],selectors,4,selectors,4);case TEXTURE_ARRAY:BatchTextureInfo.textureArray(second,selectors,4);default:BatchTextureInfo.multiSampler([empty,white],selectors,4);};
			if(isSdf){info.samplingData=sampling;info.samplingVertexCount=4;}
			var material:Material=isSdf?sdf:isMaterial?shader:null;
			var handle:MeshProgramHandle=isSdf?context.getDistanceFieldProgram(mode,"shadow",false,mode==MULTI_SAMPLER?2:1,true):isMaterial?context.getShaderMaterialProgram(mode,shader.effect,format,mode==MULTI_SAMPLER?2:1,0):switch(mode){case MULTI_ARRAY_SAMPLER:context.getMultiArraySamplerProgram(2);case TEXTURE_ARRAY:context.getArrayProgram();default:context.getMultiSamplerProgram(2);};
			var selectorLocations=[handle.selectorLocation];if(handle.secondarySelectorLocation>=0)selectorLocations.push(handle.secondarySelectorLocation);
			var extras=selectorLocations.copy();
			if(isSdf)for(name in ["a_sampleBounds","a_sampleScale"])extras.push(GL.getAttribLocation(handle.program,name));
			if(isMaterial)for(name in ["a_offsetX","a_offsetY"])extras.push(GL.getAttribLocation(handle.program,name));
			for(location in extras)check(location>=0,kind+": linked extra location is active");
			function draw():Void context.drawMeshBatch(isMaterial?custom:vertices,4,image.indexData.rawData,6,BlendMode.NORMAL,info,1,true,null,material);
			function active(label:String):Void {
				for(location in extras)check(enabled(location) && context.activeCustomVertexAttributeLocations.indexOf(location)>=0,label+": extra enabled and tracked "+location);
			}
			function inactive(label:String):Void {
				check(context.activeCustomVertexAttributeLocations.length==0,label+": extra tracking cleared");
				for(location in extras)if(location!=context.positionLocation && location!=context.texCoordLocation && location!=context.colorLocation)check(!enabled(location),label+": extra array disabled "+location);
			}
			begin();ordinary(kind+": seed");draw();active(kind+": success");pixels(0xFF00FF00,kind+": nonzero selectors");ordinary(kind+": transition");inactive(kind+": transition");context.endFrame();
			// Leave selectors active at frame end, then change layouts in the next frame.
			begin();draw();active(kind+": frame-end seed");context.endFrame();
			begin();ordinary(kind+": next frame");inactive(kind+": next frame");draw();pixels(0xFF00FF00,kind+": next-frame selector retry");ordinary(kind+": next-frame continuation");inactive(kind+": next-frame continuation");context.endFrame();
			var methods=["enableVertexAttribArray","vertexAttribPointer","bindBuffer"];
			if(isSdf) {
				methods.push("bufferSubData");
				#if !(js && html5)
				methods.push("bufferData"); // Native per-frame sampling orphan, after selectors.
				#end
			}
			for(method in methods) {
				begin();ordinary(kind+": count seed");
				var counter=RetainedAllocationFaults.install(method,0x7FFFFFFF,false);draw();counter.restore();var calls=counter.calls;
				ordinary(kind+": count transition");context.endFrame();
				// Selector setup is the tail of the draw, followed by SDF sampling extras.
				var storage=method=="bufferSubData" || method=="bufferData";
				var tail=isSdf?(method=="bindBuffer"?1:2):0,attempts=storage?1:selectorLocations.length+tail;
				check(calls>=attempts,kind+": control observes "+method);
				for(call in calls-attempts+1...calls+1) {
					cases++;var label=kind+":"+method+":"+call;
					begin();ordinary(label+": seed");var framebuffer=GL.getParameter(GL.FRAMEBUFFER_BINDING),draws=context.getDrawCallCount();
					var fault=RetainedAllocationFaults.install(method,call,false),caught:Dynamic=null;
					try draw()catch(error:Dynamic)caught=error;fault.restore();
					check(fault.triggered && caught==fault.error,label+": original failure propagated");inactive(label);
					check(context.currentProgramBinding==context.program && GL.getParameter(GL.CURRENT_PROGRAM)==context.program,label+": main program restored");
					check(context.activeVertexBuffer==null && context.activeSelectorBuffer==null && context.activeSecondarySelectorBuffer==null,label+": incomplete layout caches invalidated");
					check(context.getDrawCallCount()==draws,label+": no completed draw counted");
					check(context.currentFramebuffer==framebuffer && GL.getParameter(GL.FRAMEBUFFER_BINDING)==framebuffer && context.frameStateStack.length==1 && context.clipStateStack.length==1 && GL.isEnabled(GL.SCISSOR_TEST) && context.currentScissorWidth==4,label+": parent target/clip retained");
					// No repair here: exercise the renderer's own recovery immediately.
					ordinary(label+": continuation");inactive(label+": continuation");draw();active(label+": retry");pixels(0xFF00FF00,label+": retry");ordinary(label+": after retry");inactive(label+": after retry");context.endFrame();
					check(GL.getError()==GL.NO_ERROR,label+": no GL errors");
				}
			}
		}
		image.dispose();first.dispose();second.dispose();empty.dispose();red.dispose();white.dispose();output.dispose();
		return {success:errors.length==0,assertions:checks,errors:errors,cases:cases,kinds:kinds.length,arrays:arrays};
	}
}

private class SelectorFailureEffect extends ShaderEffect
{
	public function new(){super("qa.selector-failure");}
	public override function getVertexSource():String return "void graphaxeEffectVertex(inout vec2 position, inout vec2 texCoord, inout vec4 color, inout float textureIndex) {position += vec2(a_offsetX, a_offsetY);}";
}
