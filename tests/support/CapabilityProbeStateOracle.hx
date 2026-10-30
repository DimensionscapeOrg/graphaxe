package support;

import gx._internal.lime.rendering.GLRenderContext;
import gx._internal.lime.rendering.GLBindings;
import gx.display.BlendMode;
import gx.display.Quad;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.runtime.Viewport;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;
import lime.graphics.opengl.GL;
import lime.utils.Float32Array;
import lime.utils.Int32Array;

/** Caller state and continuation pixels around the real texture-array smoke test. */
@:access(gx._internal.lime.rendering.GLRenderContext)
@:access(lime.graphics.opengl.GL)
class CapabilityProbeStateOracle
{
	public static function run(context:GLRenderContext):Dynamic
	{
		var checks=0,cases=0,errors:Array<String>=[];
		function check(ok:Bool,label:String):Void {checks++;if(!ok && errors.length<60)errors.push(label);}
		context.getMaxBatchTextureSlots();
		if(!context.supportsTextureArrays())return {success:true,assertions:checks,errors:errors,cases:cases,skipped:"Texture arrays unavailable"};
		var program=context.getArrayProgram(),target=new RenderTexture(null,8,8,true,true,1),quad=new Quad(8,8,0x55AA33);
		for(action in ["dispose","invalidate"]) {
			var candidate=new GLRenderContext();candidate.getMaxBatchTextureSlots();candidate.useProgram(candidate.program);
			if(action=="dispose")candidate.dispose();else candidate.invalidate();
			check(GL.getParameter(GL.CURRENT_PROGRAM)==null,action+": owned current program detached before deletion");
			if(action=="invalidate")candidate.dispose();
			candidate=new GLRenderContext();candidate.getMaxBatchTextureSlots();GL.useProgram(context.program);
			if(action=="dispose")candidate.dispose();else candidate.invalidate();
			check(GL.getParameter(GL.CURRENT_PROGRAM)==context.program,action+": another renderer's program is not detached");
			if(action=="invalidate")candidate.dispose();
			var source=Texture.fromColor(4,4,0x334455),family=new TextureArrayFamily("probe-teardown");family.addTexture(source);
			candidate=new GLRenderContext();candidate.getMaxBatchTextureSlots();
			var owned2d=candidate.prepareTexture(source),ownedArray=candidate.uploadTextureArrayFamily(family),foreign=GL.createTexture();
			GL.activeTexture(GL.TEXTURE1);GL.bindTexture(GL.TEXTURE_2D,foreign);
			GL.activeTexture(GL.TEXTURE3);GL.bindTexture(GL.TEXTURE_2D,cast owned2d.native);GL.bindTexture(GL.TEXTURE_2D_ARRAY,cast ownedArray.native);
			candidate.invalidateRenderStateCache();
			if(action=="dispose")candidate.dispose();else candidate.invalidate();
			check(GL.getParameter(GL.ACTIVE_TEXTURE)==GL.TEXTURE3,action+": texture detachment restores active unit");
			check(GLBindings.texture(GL.TEXTURE_BINDING_2D)==null && GLBindings.texture(GL.TEXTURE_BINDING_2D_ARRAY)==null,action+": owned raw bindings detached despite invalid cache");
			GL.activeTexture(GL.TEXTURE1);check(GL.getParameter(GL.TEXTURE_BINDING_2D)==foreign,action+": foreign texture binding retained");
			if(action=="invalidate")candidate.dispose();
			GL.bindTexture(GL.TEXTURE_2D,null);GL.deleteTexture(foreign);GL.activeTexture(GL.TEXTURE0);family.dispose();source.dispose();
		}
		context.invalidateRenderStateCache();
		var locations=[program.positionLocation,program.texCoordLocation,program.colorLocation,program.selectorLocation];
		var textures=[for(_ in 0...4)GL.createTexture()],parentVao=GL.createVertexArray(),parentBuffer=GL.createBuffer(),parentIndex=GL.createBuffer(),read=GL.createFramebuffer();
		var pack=GL.createBuffer(),unpack=GL.createBuffer(),profile=context.detectedGLProfile;
		var specs=[{method:"",call:0,nil:false},{method:"createBuffer",call:1,nil:true},{method:"createBuffer",call:3,nil:true},
			{method:"bufferData",call:1,nil:false},{method:"bufferData",call:3,nil:false},
			{method:"vertexAttribPointer",call:1,nil:false},{method:"vertexAttribPointer",call:4,nil:false},
			{method:"drawElements",call:1,nil:false},{method:"createVertexArray",call:1,nil:true},{method:"bindVertexArray",call:1,nil:false}];
		#if !(js && html5)
		specs.push({method:"legacy",call:0,nil:false});
		#end
		function snapshot():Map<String,Dynamic> {
			var values:Map<String,Dynamic>=[];
			for(entry in [{name:"framebuffer",key:GL.FRAMEBUFFER_BINDING},{name:"read",key:GL.READ_FRAMEBUFFER_BINDING},{name:"program",key:GL.CURRENT_PROGRAM},
				{name:"vao",key:GL.VERTEX_ARRAY_BINDING},{name:"array",key:GL.ARRAY_BUFFER_BINDING},{name:"index",key:GL.ELEMENT_ARRAY_BUFFER_BINDING},
				{name:"active",key:GL.ACTIVE_TEXTURE},{name:"packBuffer",key:GL.PIXEL_PACK_BUFFER_BINDING},{name:"unpackBuffer",key:GL.PIXEL_UNPACK_BUFFER_BINDING}])values.set(entry.name,GL.getParameter(entry.key));
			for(key in [GL.PACK_ALIGNMENT,GL.UNPACK_ALIGNMENT,GL.PACK_ROW_LENGTH,GL.PACK_SKIP_PIXELS,GL.PACK_SKIP_ROWS,GL.UNPACK_ROW_LENGTH,GL.UNPACK_IMAGE_HEIGHT,GL.UNPACK_SKIP_PIXELS,GL.UNPACK_SKIP_ROWS,GL.UNPACK_SKIP_IMAGES])values.set("pixelStore:"+key,GL.getParameter(key));
			for(key in [GL.CULL_FACE,GL.DEPTH_TEST,GL.STENCIL_TEST,GL.SCISSOR_TEST,GL.BLEND,GL.RASTERIZER_DISCARD])values.set("enabled:"+key,GL.isEnabled(key));
			for(key in [GL.VIEWPORT,GL.SCISSOR_BOX]){var data:Int32Array=cast GL.getParameter(key);for(i in 0...4)values.set(key+":"+i,data[i]);}
			var colors:Float32Array=cast GL.getParameter(GL.COLOR_CLEAR_VALUE),mask:Array<Bool>=cast GL.getParameter(GL.COLOR_WRITEMASK);
			for(i in 0...4){values.set("clear:"+i,colors[i]);values.set("mask:"+i,mask[i]);}
			for(unit in [0,3]) {
				GL.activeTexture(GL.TEXTURE0+unit);values.set("texture2d:"+unit,GL.getParameter(GL.TEXTURE_BINDING_2D));values.set("textureArray:"+unit,GL.getParameter(GL.TEXTURE_BINDING_2D_ARRAY));
			}
			GL.activeTexture(cast values.get("active"));
			for(location in locations)if(location>=0) {
				for(key in [GL.VERTEX_ATTRIB_ARRAY_ENABLED,GL.VERTEX_ATTRIB_ARRAY_BUFFER_BINDING,GL.VERTEX_ATTRIB_ARRAY_SIZE,GL.VERTEX_ATTRIB_ARRAY_TYPE,GL.VERTEX_ATTRIB_ARRAY_NORMALIZED,GL.VERTEX_ATTRIB_ARRAY_STRIDE,GL.VERTEX_ATTRIB_ARRAY_INTEGER,GL.VERTEX_ATTRIB_ARRAY_DIVISOR])values.set("attribute:"+location+":"+key,GL.getVertexAttrib(location,key));
				#if (js && html5)
				values.set("offset:"+location,GL.context.getVertexAttribOffset(location,GL.VERTEX_ATTRIB_ARRAY_POINTER));
				#else
				values.set("offset:"+location,Std.string(GL.getVertexAttribPointerv(location,GL.VERTEX_ATTRIB_ARRAY_POINTER)));
				#end
			}
			return values;
		}
		for(spec in specs) {
			cases++;var legacy=spec.method=="legacy",label=spec.method==""?"successful probe":spec.method+":"+spec.call;
			context.beginFrame(new Viewport(0,0,8,8),new Matrix(),0x112233,1,true,target.renderTarget);context.pushClipRect(new Rectangle(2,2,4,4));
			context.applyBlendMode(BlendMode.ADD);context.setColorMask(true,false,true,false);
			GL.enable(GL.CULL_FACE);GL.enable(GL.DEPTH_TEST);GL.enable(GL.STENCIL_TEST);GL.clearColor(.2,.3,.4,.5);GL.pixelStorei(GL.UNPACK_ALIGNMENT,8);
			GL.bindVertexArray(parentVao);GL.bindBuffer(GL.ARRAY_BUFFER,parentBuffer);
			#if (js && html5)
			GL.bufferDataWEBGL(GL.ARRAY_BUFFER,new Float32Array(128),GL.STATIC_DRAW);
			#else
			var data=new Float32Array(128);GL.bufferData(GL.ARRAY_BUFFER,data.byteLength,data,GL.STATIC_DRAW);
			#end
			for(location in locations)if(location>=0){GL.enableVertexAttribArray(location);GL.vertexAttribPointer(location,2,GL.FLOAT,false,32,4);GL.vertexAttribDivisor(location,2);}
			if(!legacy && program.selectorLocation>=0)GL.vertexAttribIPointer(program.selectorLocation,1,GL.UNSIGNED_INT,4,0);
			if(!legacy) {
				GL.bindBuffer(GL.PIXEL_PACK_BUFFER,pack);context.glBufferDataCompat(GL.PIXEL_PACK_BUFFER,new Float32Array(256),GL.STATIC_DRAW);
				GL.bindBuffer(GL.PIXEL_UNPACK_BUFFER,unpack);context.glBufferDataCompat(GL.PIXEL_UNPACK_BUFFER,new Float32Array(256),GL.STATIC_DRAW);
				GL.pixelStorei(GL.PACK_ROW_LENGTH,7);GL.pixelStorei(GL.PACK_SKIP_PIXELS,1);GL.pixelStorei(GL.UNPACK_ROW_LENGTH,7);GL.pixelStorei(GL.UNPACK_SKIP_PIXELS,1);GL.enable(GL.RASTERIZER_DISCARD);
			}
			GL.bindBuffer(GL.ELEMENT_ARRAY_BUFFER,parentIndex);
			// The forced desktop-legacy path has one framebuffer binding, not READ/DRAW.
			GL.bindFramebuffer(GL.READ_FRAMEBUFFER,legacy ? cast GL.getParameter(GL.FRAMEBUFFER_BINDING) : read);
			for(unit in [0,3]){GL.activeTexture(GL.TEXTURE0+unit);GL.bindTexture(GL.TEXTURE_2D,textures[unit==0?0:2]);GL.bindTexture(GL.TEXTURE_2D_ARRAY,textures[unit==0?1:3]);}
			var before=snapshot();check(GL.getError()==GL.NO_ERROR,label+": valid caller fixture");
			var fault=spec.method!="" && !legacy?RetainedAllocationFaults.install(spec.method,spec.call,spec.nil):null;
			if(legacy)context.detectedGLProfile=OPENGL_LEGACY_EXT;
			var success=context.validateTextureArrayRendering(program);
			context.detectedGLProfile=profile;
			if(fault!=null)fault.restore();
			if(fault==null)check(success,label+": nondefault caller state does not reject arrays");
			else {check(fault.triggered && !success,label+": injected probe failure is reported");check(fault.allReleasedOnce(),label+": temporary geometry released exactly once");}
			var after=snapshot();for(key=>value in before)check(after.get(key)==value,label+": restored "+key);
			check(context.frameStateStack.length==1 && context.clipStateStack.length==1 && context.isFrameActive(),label+": parent scope retained");
			check(GL.getError()==GL.NO_ERROR,label+": no GL error after probe");
			// Resume owned 2D drawing after the raw caller-state checks.
			GL.bindBuffer(GL.PIXEL_PACK_BUFFER,null);GL.bindBuffer(GL.PIXEL_UNPACK_BUFFER,null);GL.disable(GL.RASTERIZER_DISCARD);
			for(key in [GL.PACK_ROW_LENGTH,GL.PACK_SKIP_PIXELS,GL.PACK_SKIP_ROWS,GL.UNPACK_ROW_LENGTH,GL.UNPACK_IMAGE_HEIGHT,GL.UNPACK_SKIP_PIXELS,GL.UNPACK_SKIP_ROWS,GL.UNPACK_SKIP_IMAGES])GL.pixelStorei(key,0);
			GL.bindVertexArray(null);context.currentVertexArrayBinding=null;context.currentArrayBufferBinding=null;context.activeVertexBuffer=null;context.activeIndexBuffer=null;
			context.currentActiveTextureUnit=-1;context.currentBoundTextures.resize(0);context.currentBoundTextureTargets.resize(0);context.currentTexture0=null;
			GL.disable(GL.CULL_FACE);GL.disable(GL.DEPTH_TEST);GL.disable(GL.STENCIL_TEST);context.setColorMask(true,true,true,true);
			context.drawFastQuadMesh(quad,new Matrix(),1);context.endFrame();
			var pixels=context.captureRenderTarget(target.renderTarget);
			check(pixels.getPixel32(3,3)==0xFF55AA33 && pixels.getPixel32(0,0)==0xFF112233,label+": continuation retains original clip");pixels.dispose();
			check(GL.getError()==GL.NO_ERROR,label+": continuation leaves no GL error");
		}
		GL.bindFramebuffer(GL.READ_FRAMEBUFFER,null);GL.bindVertexArray(null);GL.bindBuffer(GL.ARRAY_BUFFER,null);GL.bindBuffer(GL.ELEMENT_ARRAY_BUFFER,null);
		GL.deleteVertexArray(parentVao);GL.deleteBuffer(parentBuffer);GL.deleteBuffer(parentIndex);GL.deleteFramebuffer(read);
		GL.deleteBuffer(pack);GL.deleteBuffer(unpack);
		for(texture in textures)GL.deleteTexture(texture);GL.activeTexture(GL.TEXTURE0);GL.pixelStorei(GL.UNPACK_ALIGNMENT,4);
		quad.dispose();target.dispose();
		return {success:errors.length==0,assertions:checks,errors:errors,cases:cases};
	}
}
