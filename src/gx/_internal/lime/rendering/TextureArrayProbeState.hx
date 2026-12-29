package gx._internal.lime.rendering;

import gx.display._internal.GPUViewGLState;
import lime.graphics.opengl.GL;
import lime.graphics.opengl.GLBuffer;
import lime.graphics.opengl.GLFramebuffer;
import lime.graphics.opengl.GLTexture;
import lime.utils.Float32Array;

/** Cold probe supplement to the shared raw-renderer snapshot, never used per draw. */
@:access(gx._internal.lime.rendering.GLRenderContext)
class TextureArrayProbeState
{
	public final isolateVertexArray:Bool;
	var restoreCommon:Void->Void;
	var readFramebuffer:GLFramebuffer;
	var texture2D:GLTexture;
	var textureArray:GLTexture;
	var packBuffer:GLBuffer;
	var unpackBuffer:GLBuffer;
	var clearColor:Array<Float>;
	var pixelStore:Array<{name:Int,value:Int}> = [];
	var rasterizerDiscard:Bool = false;
	#if !(js && html5)
	var attributes:Array<ProbeAttributeState> = [];
	#end

	public function new(context:GLRenderContext, program:MeshProgramHandle)
	{
		isolateVertexArray = context.detectedGLProfile.supportsCoreTextureArrays();
		var common = GPUViewGLState.capture(isolateVertexArray);
		restoreCommon = function() GPUViewGLState.restore(common);
		try
		{
			var clear:Float32Array = cast GL.getParameter(GL.COLOR_CLEAR_VALUE);
			clearColor = [for(i in 0...4) clear[i]];
			for(name in [GL.PACK_ALIGNMENT,GL.UNPACK_ALIGNMENT,GL.PACK_ROW_LENGTH,GL.PACK_SKIP_PIXELS,GL.PACK_SKIP_ROWS,
				GL.UNPACK_ROW_LENGTH,GL.UNPACK_IMAGE_HEIGHT,GL.UNPACK_SKIP_PIXELS,GL.UNPACK_SKIP_ROWS,GL.UNPACK_SKIP_IMAGES])
				pixelStore.push({name:name,value:Std.int(GL.getParameter(name))});
			if (isolateVertexArray)
			{
				readFramebuffer = GLBindings.framebuffer(GL.READ_FRAMEBUFFER_BINDING);
				packBuffer = GLBindings.buffer(GL.PIXEL_PACK_BUFFER_BINDING);
				unpackBuffer = GLBindings.buffer(GL.PIXEL_UNPACK_BUFFER_BINDING);
				rasterizerDiscard = GL.isEnabled(GL.RASTERIZER_DISCARD);
			}
			var active:Int = Std.int(GL.getParameter(GL.ACTIVE_TEXTURE));
			GL.activeTexture(GL.TEXTURE0);
			texture2D = GLBindings.texture(GL.TEXTURE_BINDING_2D);
			textureArray = GLBindings.texture(GL.TEXTURE_BINDING_2D_ARRAY);
			GL.activeTexture(active);
			#if !(js && html5)
			if (!isolateVertexArray)
			{
				var divisors = context.resolveParticleInstancingSupport();
				var locations:Array<Int> = [];
				for(location in [program.positionLocation,program.texCoordLocation,program.colorLocation,program.selectorLocation])
					if(location>=0 && locations.indexOf(location)<0) {locations.push(location);attributes.push(new ProbeAttributeState(context,location,divisors));}
			}
			#end
		}
		catch(error:Dynamic) {restoreCommon();throw error;}
	}

	public function prepare():Void
	{
		#if !(js && html5)
		for(attribute in attributes)attribute.prepare();
		#end
		GL.activeTexture(GL.TEXTURE0);
		for(entry in pixelStore)GL.pixelStorei(entry.name,entry.name==GL.PACK_ALIGNMENT || entry.name==GL.UNPACK_ALIGNMENT ? 1 : 0);
		if(isolateVertexArray) {
			GL.bindBuffer(GL.PIXEL_PACK_BUFFER,null);GL.bindBuffer(GL.PIXEL_UNPACK_BUFFER,null);
			GL.disable(GL.RASTERIZER_DISCARD);
		}
	}

	static function living(texture:GLTexture):GLTexture return texture!=null && GL.isTexture(texture) ? texture : null;

	public function restore():Void
	{
		#if !(js && html5)
		for(attribute in attributes)attribute.restore();
		#end
		GL.activeTexture(GL.TEXTURE0);
		// Chrome goes on naming a deleted array as the bound one, if a 2D texture was unbound after it was bound, and
		// refuses to bind it again
		GL.bindTexture(GL.TEXTURE_2D,living(texture2D));GL.bindTexture(GL.TEXTURE_2D_ARRAY,living(textureArray));
		for(entry in pixelStore)GL.pixelStorei(entry.name,entry.value);
		GL.clearColor(clearColor[0],clearColor[1],clearColor[2],clearColor[3]);
		if(isolateVertexArray) {
			GL.bindBuffer(GL.PIXEL_PACK_BUFFER,packBuffer);GL.bindBuffer(GL.PIXEL_UNPACK_BUFFER,unpackBuffer);
			if(rasterizerDiscard)GL.enable(GL.RASTERIZER_DISCARD);else GL.disable(GL.RASTERIZER_DISCARD);
		}
		restoreCommon();
		if(isolateVertexArray)GL.bindFramebuffer(GL.READ_FRAMEBUFFER,readFramebuffer);
	}
}

#if !(js && html5)
/** Desktop legacy GL permits restoring client pointers without allocating a VAO. */
@:access(gx._internal.lime.rendering.GLRenderContext)
private class ProbeAttributeState
{
	var context:GLRenderContext;
	var location:Int;
	var buffer:GLBuffer;
	var size:Int;
	var type:Int;
	var stride:Int;
	var normalized:Bool;
	var enabled:Bool;
	var pointer:lime.utils.DataPointer;
	var divisor:Int;
	var divisors:Bool;
	public function new(context:GLRenderContext,location:Int,divisors:Bool) {
		this.context=context;this.location=location;this.divisors=divisors;
		buffer=GLBindings.vertexBuffer(location);
		size=GL.getVertexAttribi(location,GL.VERTEX_ATTRIB_ARRAY_SIZE);type=GL.getVertexAttribi(location,GL.VERTEX_ATTRIB_ARRAY_TYPE);
		stride=GL.getVertexAttribi(location,GL.VERTEX_ATTRIB_ARRAY_STRIDE);
		normalized=GL.getVertexAttribi(location,GL.VERTEX_ATTRIB_ARRAY_NORMALIZED)!=0;enabled=GL.getVertexAttribi(location,GL.VERTEX_ATTRIB_ARRAY_ENABLED)!=0;
		pointer=GL.getVertexAttribPointerv(location,GL.VERTEX_ATTRIB_ARRAY_POINTER);
		if(divisors)divisor=GL.getVertexAttribi(location,GL.VERTEX_ATTRIB_ARRAY_DIVISOR);
	}
	public function restore():Void {
		GL.bindBuffer(GL.ARRAY_BUFFER,buffer);GL.vertexAttribPointer(location,size,type,normalized,stride,pointer);
		if(divisors)context.glVertexAttribDivisorCompat(location,divisor);
		if(enabled)GL.enableVertexAttribArray(location);else GL.disableVertexAttribArray(location);
	}
	public function prepare():Void {if(divisors)context.glVertexAttribDivisorCompat(location,0);}
}
#end
