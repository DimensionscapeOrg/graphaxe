package support;

import gx._internal.lime.rendering.GLRenderContext;
import gx.display.BlendMode;
import gx.display.Image;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.rendering.BatchTextureInfo;
import gx.rendering.ShaderEffect;
import gx.rendering.ShaderMaterial;
import gx.rendering.SDFMaterial;
import gx.rendering.VertexDataAttribute;
import gx.rendering.VertexDataFormat;
import gx.runtime.Viewport;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import lime.graphics.opengl.GL;
import lime.utils.Float32Array;

/** Real attribute setup and instanced draws interrupted at each GL operation. */
@:access(gx._internal.lime.rendering.GLRenderContext)
class VertexAttributeFailureOracle
{
	public static function run(context:GLRenderContext):Dynamic
	{
		var checks=0,cases=0,errors:Array<String>=[];
		function check(ok:Bool,label:String):Void {checks++;if(!ok && errors.length<60)errors.push(label);}
		function attributeEnabled(location:Int):Bool {
			var value:Dynamic=GL.getVertexAttrib(location,GL.VERTEX_ATTRIB_ARRAY_ENABLED);
			return value==true || value==1; // WebGL returns Bool, native GL returns GLint.
		}
		context.getMaxBatchTextureSlots();context.ensureSimpleQuadInitialized();
		var arrays=context.supportsTextureArrays(),instancing=context.supportsParticleInstancing();
		var output=new RenderTexture(null,8,8,true,true,1),source=Texture.fromColor(8,8,0xFFFFFF),image=new Image(source);
		var family=new TextureArrayFamily("attribute-failure");family.addTexture(source);
		function begin():Void {
			context.beginFrame(new Viewport(0,0,8,8),new Matrix(),0x112233,1,true,output.renderTarget);
			context.pushClipRect(new Rectangle(2,2,4,4));
		}
		function ordinary(label:String):Void {
			context.drawMeshBatch(image.vertexData.rawData,4,image.indexData.rawData,6,BlendMode.NORMAL,BatchTextureInfo.single(),1,true);
			var pixels=context.captureRenderTarget(output.renderTarget);
			check(pixels.getPixel32(3,3)==0xFFFFFFFF && pixels.getPixel32(0,0)==0xFF112233,label+": ordinary continuation pixels/clip");pixels.dispose();
		}
		function clearInterior():Void {GL.clearColor(0,0,0,1);GL.clear(GL.COLOR_BUFFER_BIT);}
		var format=new VertexDataFormat(VertexDataFormat.STANDARD.attributes.concat([new VertexDataAttribute("extraA",8,1),new VertexDataAttribute("extraB",9,1)]),10);
		var material=context.getShaderMaterialProgram(SINGLE,new AttributeFailureEffect(),format,1,0);
		var shaderMaterial=new ShaderMaterial(source,new AttributeFailureEffect());shaderMaterial.customVertexFormat=format;
		var customData=new Float32Array(40);for(vertex in 0...4)for(i in 0...8)customData[vertex*10+i]=image.vertexData.rawData[vertex*8+i];
		var sdfMaterial=new SDFMaterial();sdfMaterial.mode="shadow";sdfMaterial.shadowOffsetX=1;
		var sampling=context.getDistanceFieldProgram(SINGLE,"shadow",false,1,true);
		var samplingInfo=BatchTextureInfo.single(source);samplingInfo.samplingVertexCount=4;samplingInfo.samplingData=new Float32Array(24);
		for(i in 0...4) {samplingInfo.samplingData[i*6+2]=1;samplingInfo.samplingData[i*6+3]=1;samplingInfo.samplingData[i*6+4]=1;samplingInfo.samplingData[i*6+5]=1;}
		for(kind in ["material","sampling"]) {
			var locations=kind=="material" ? [GL.getAttribLocation(material.program,"a_extraA"),GL.getAttribLocation(material.program,"a_extraB")] : [sampling.sampleBoundsLocation,sampling.sampleScaleLocation];
			check(locations[0]>=0 && locations[1]>=0,kind+": linked extra attributes are active");
			function setup():Void {
				if(kind=="material")context.configureShaderMaterialAttributes(material,format);
				else context.configureSourceSampling(sampling,samplingInfo,4);
			}
			for(method in ["enableVertexAttribArray","vertexAttribPointer"]) {
				begin();ordinary(kind+": control");
				var counter=RetainedAllocationFaults.install(method,0x7FFFFFFF,false);setup();counter.restore();
				var calls=counter.calls;context.disableActiveCustomVertexAttributes();context.activeVertexBuffer=null;context.endFrame();
				check(calls>=2,kind+": control observes "+method);
				for(call in 1...calls+1) {
					cases++;var label=kind+":"+method+":"+call;
					begin();ordinary(label+": seed");var framebuffer=GL.getParameter(GL.FRAMEBUFFER_BINDING);
					var fault=RetainedAllocationFaults.install(method,call,false),caught:Dynamic=null;
					try setup()catch(error:Dynamic)caught=error;fault.restore();
					check(fault.triggered && caught==fault.error,label+": original failure propagated");
					for(location in locations)check(!attributeEnabled(location),label+": extra attribute disabled "+location);
					check(context.activeCustomVertexAttributeLocations.length==0,label+": no pending extra attributes");
					check(context.activeVertexBuffer==null,label+": incomplete vertex layout not cached");
					check(context.currentFramebuffer==framebuffer && GL.getParameter(GL.FRAMEBUFFER_BINDING)==framebuffer && context.frameStateStack.length==1 && context.clipStateStack.length==1 && GL.isEnabled(GL.SCISSOR_TEST),label+": parent target/clip retained");
					ordinary(label);setup();
					for(location in locations)check(attributeEnabled(location),label+": same-frame setup retry enables "+location);
					context.disableActiveCustomVertexAttributes();context.activeVertexBuffer=null;
					clearInterior();
					context.drawMeshBatch(kind=="material"?customData:image.vertexData.rawData,4,image.indexData.rawData,6,BlendMode.NORMAL,kind=="material"?BatchTextureInfo.single(source):samplingInfo,1,true,null,kind=="material"?shaderMaterial:sdfMaterial);
					var pixels=context.captureRenderTarget(output.renderTarget);check(pixels.getPixel32(3,3)==0xFFFFFFFF && pixels.getPixel32(0,0)==0xFF112233,label+": specialized retry pixels/clip");pixels.dispose();
					ordinary(label+": after retry");context.endFrame();
					check(GL.getError()==GL.NO_ERROR,label+": no GL errors");
				}
			}
		}
		if(instancing) {
			var data=new Float32Array([1,0,0,1, 0,0,0,0, 0,0,8,8, 0,0,1,1, 0,1,0,1]);
			var modes=[gx.rendering.TextureBatchMode.SINGLE,gx.rendering.TextureBatchMode.MULTI_SAMPLER];if(arrays)modes.push(TEXTURE_ARRAY);
			for(mode in modes) {
				var handle=switch(mode){case MULTI_SAMPLER:context.getParticleMultiSamplerProgram(2);case TEXTURE_ARRAY:context.getParticleArrayProgram();default:context.getParticleProgram();};
				var locations=[handle.instanceBasisLocation,handle.instanceTranslateSelectorLocation,handle.instanceLocalRectLocation,handle.instanceUvRectLocation,handle.instanceColorLocation];
				var info=switch(mode){case MULTI_SAMPLER:BatchTextureInfo.multiSampler([source,source],null,0);case TEXTURE_ARRAY:BatchTextureInfo.textureArray(family,null,0);default:BatchTextureInfo.single(source);};
				function draw():Void context.drawParticleBatch(data,1,BlendMode.NORMAL,info);
				function clean(label:String):Void {
					for(location in locations)if(location>=0) {
						check(!attributeEnabled(location),label+": instance array disabled "+location);
						check(GL.getVertexAttrib(location,0x88FE)==0,label+": divisor reset "+location);
					}
					check(context.activeCustomVertexAttributeLocations.length==0,label+": no pending instance attributes");
				}
				begin();draw();clean(mode+": success");ordinary(mode+": successful particle continuation");context.endFrame();
				for(method in ["enableVertexAttribArray","vertexAttribPointer","vertexAttribDivisor","drawArraysInstanced"]) {
					begin();var counter=RetainedAllocationFaults.install(method,0x7FFFFFFF,false,false,context.particleInstancingExtension);draw();counter.restore();var calls=counter.calls;
					// Only inject setup divisor calls, not teardown itself.
					if(method=="vertexAttribDivisor")calls-=5;
					context.endFrame();check(calls>0,mode+": control observes "+method);
					for(call in 1...calls+1) {
						cases++;var label=mode+":"+method+":"+call;
						begin();var framebuffer=GL.getParameter(GL.FRAMEBUFFER_BINDING),draws=context.getDrawCallCount();
						var fault=RetainedAllocationFaults.install(method,call,false,false,context.particleInstancingExtension),caught:Dynamic=null;
						try draw()catch(error:Dynamic)caught=error;fault.restore();
						check(fault.triggered && caught==fault.error,label+": original failure propagated");clean(label);
						check(context.getDrawCallCount()==draws,label+": failed submission is not counted");
						check(context.currentProgramBinding==context.program && GL.getParameter(GL.CURRENT_PROGRAM)==context.program && context.activeVertexBuffer==null,label+": main program restored and vertex layout invalidated");
						check(context.currentFramebuffer==framebuffer && GL.getParameter(GL.FRAMEBUFFER_BINDING)==framebuffer && context.frameStateStack.length==1 && context.clipStateStack.length==1 && GL.isEnabled(GL.SCISSOR_TEST),label+": parent target/clip retained");
						ordinary(label);
						draw();clean(label+": retry");
						var pixels=context.captureRenderTarget(output.renderTarget);check(pixels.getPixel32(3,3)==0xFF00FF00 && pixels.getPixel32(0,0)==0xFF112233,label+": retry particle pixels/clip");pixels.dispose();
						ordinary(label+": after retry");context.endFrame();check(GL.getError()==GL.NO_ERROR,label+": no GL errors");
					}
				}
			}
		}
		image.dispose();family.dispose();source.dispose();output.dispose();
		return {success:errors.length==0,assertions:checks,errors:errors,cases:cases,arrays:arrays,instancing:instancing};
	}
}

private class AttributeFailureEffect extends ShaderEffect
{
	public function new() {super("qa.attribute-failure");}
	public override function getVertexSource():String return "void graphaxeEffectVertex(inout vec2 position, inout vec2 texCoord, inout vec4 color, inout float textureIndex) { position += vec2(a_extraA, a_extraB); }";
}
