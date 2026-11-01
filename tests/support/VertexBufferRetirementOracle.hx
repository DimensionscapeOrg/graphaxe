package support;

import gx._internal.lime.rendering.GLBindings;
import gx._internal.lime.rendering.GLRenderContext;
import gx.display.BlendMode;
import gx.display.Image;
import gx.display.Quad;
import gx.math.Matrix;
import gx.rendering.BatchTextureInfo;
import gx.runtime.Viewport;
import gx.textures.RenderTexture;
import gx.textures.Texture;
import lime.graphics.opengl.GL;
import lime.graphics.opengl.GLBuffer;
import lime.utils.Float32Array;
#if !(js && html5)
import lime._internal.backend.native.NativeCFFI;
import lime.graphics.opengl.GL.GLObjectType;
#end

/** Buffer retirement must detach owned default attributes without rewriting another renderer's state. */
@:access(gx._internal.lime.rendering.GLRenderContext)
@:access(lime.graphics.opengl.GL)
@:access(lime._internal.backend.native.NativeCFFI)
class VertexBufferRetirementOracle {
	public static function run(host:GLRenderContext):Dynamic {
		var checks = 0, cases = 0, errors:Array<String> = [];
		function check(ok:Bool, message:String):Void {checks++;if (!ok) throw message;}
		host.getMaxBatchTextureSlots();
		var supportsVao = host.detectedGLProfile.supportsCoreTextureArrays();
		#if (js && html5)
		if (!supportsVao) supportsVao = GL.getExtension("OES_vertex_array_object") != null;
		#end
		var bindings = supportsVao ? [false, true] : [false];
		for (action in ["dispose", "invalidate", "retained"]) for (foreignVao in bindings) {
			var context = new GLRenderContext();
			var source = Texture.fromColor(8, 8, 0xFFFFFF), image = new Image(source), quad = new Quad(8, 8, 0x55AA33);
			var target = new RenderTexture(null, 8, 8, true, true, 1);
			var foreign:GLBuffer = null;
			var vao:Dynamic = null;
			var extra = -1;
			var label = action + (foreignVao ? "/foreign-vao" : "/default");
			try {
				context.getMaxBatchTextureSlots();
				cases++;
				context.beginFrame(new Viewport(0, 0, 8, 8), new Matrix(), 0x112233, 1, true, target.renderTarget);
				if (action == "retained") context.beginRetainedFrameCapture(700);
				#if !(js && html5)
				var previous = GL.context;
				if (action == "retained") GL.context = new RetirementWithoutVertexArrays();
				#end
				try context.drawMeshBatch(image.vertexData.rawData, 4, image.indexData.rawData, 6, BlendMode.NORMAL, BatchTextureInfo.single(source), 1, true)
				catch (error:Dynamic) {
					#if !(js && html5)
					GL.context = previous;
					#end
					throw error;
				}
				#if !(js && html5)
				GL.context = previous;
				#end
				context.endFrame();
				if (action == "retained") {
					check(context.retainedBatches.length == 1 && context.retainedBatches[0].vertexArray == null, label + ": buffer fallback captured");
					context.beginFrame(new Viewport(0, 0, 8, 8), new Matrix(), 0x112233, 1, true, target.renderTarget);
					check(context.hasRetainedFrame(700), label + ": retained fallback ready");
					context.replayRetainedFrame(700);
					context.endFrame();
				}
				var locations = [context.positionLocation, context.texCoordLocation, context.colorLocation];
				for (location in locations) check(enabled(location) && bufferAt(location) != bufferIdentity(null), label + ": owned layout enabled");
				extra = Std.int(GL.getParameter(GL.MAX_VERTEX_ATTRIBS)) - 1;
				#if (js && html5)
				foreign = GL.createBuffer();
				#else
				foreign = GL.createBuffer();
				// Hand this fresh allocation to the raw-GL fixture without a Lime finalizer.
				NativeCFFI.lime_gl_object_deregister(foreign);
				check(NativeCFFI.lime_gl_object_from_id(bufferIdentity(foreign), GLObjectType.BUFFER) == null, label + ": raw foreign buffer starts unregistered");
				#end
				GL.bindBuffer(GL.ARRAY_BUFFER, foreign);
				var data = new Float32Array(16);
				#if (js && html5)
				GL.bufferDataWEBGL(GL.ARRAY_BUFFER, data, GL.STATIC_DRAW);
				#else
				GL.bufferData(GL.ARRAY_BUFFER, data.byteLength, data, GL.STATIC_DRAW);
				#end
				GL.enableVertexAttribArray(extra);
				GL.vertexAttribPointer(extra, 4, GL.FLOAT, false, 16, 0);
				var instancing = context.supportsParticleInstancing();
				if (instancing) context.glVertexAttribDivisorCompat(extra, 1);
				if (foreignVao) {
					vao = createVao();
					check(vao != null, label + ": foreign VAO allocated");
					bindVao(vao);
					GL.enableVertexAttribArray(locations[0]);
					GL.vertexAttribPointer(locations[0], 4, GL.FLOAT, false, 16, 0);
					if (instancing) context.glVertexAttribDivisorCompat(locations[0], 1);
				}
				switch (action) {
					case "dispose": context.dispose();
					case "invalidate": context.invalidate();
					default: context.clearRetainedBatches();
				}
				if (foreignVao) {
					check(currentVao() == vaoIdentity(vao), label + ": foreign VAO binding preserved");
					check(enabled(locations[0]) && bufferAt(locations[0]) == bufferIdentity(foreign), label + ": foreign VAO layout preserved");
					#if !(js && html5)
					check(NativeCFFI.lime_gl_object_from_id(vaoIdentity(vao), GLObjectType.VERTEX_ARRAY_OBJECT) == null, label + ": raw foreign VAO was not adopted");
					#end
					if (instancing) check(Std.int(GL.getVertexAttrib(locations[0], GL.VERTEX_ATTRIB_ARRAY_DIVISOR)) == 1, label + ": foreign VAO divisor preserved");
					bindVao(null);
				}
				for (location in locations) check(!enabled(location), label + ": owned default attribute detached");
				check(enabled(extra) && bufferAt(extra) == bufferIdentity(foreign), label + ": foreign default attribute preserved");
				#if (js && html5)
				check(GLBindings.buffer(GL.ARRAY_BUFFER_BINDING) == foreign, label + ": foreign array-buffer binding preserved");
				#else
				check(GL.getInteger(GL.ARRAY_BUFFER_BINDING) == bufferIdentity(foreign), label + ": foreign array-buffer binding preserved");
				check(NativeCFFI.lime_gl_object_from_id(bufferIdentity(foreign), GLObjectType.BUFFER) == null, label + ": raw foreign buffer was not adopted");
				#end
				if (instancing) check(Std.int(GL.getVertexAttrib(extra, GL.VERTEX_ATTRIB_ARRAY_DIVISOR)) == 1, label + ": foreign default divisor preserved");
				GL.disableVertexAttribArray(extra);
				if (instancing) host.glVertexAttribDivisorCompat(extra, 0);
				var next = new GLRenderContext();
				next.beginFrame(new Viewport(0, 0, 8, 8), new Matrix(), 0, 1, true, target.renderTarget);
				check(next.drawFastQuadMesh(quad, new Matrix(), 1), label + ": narrower renderer submits");
				next.endFrame();
				var pixels = next.captureRenderTarget(target.renderTarget);
				check(pixels.getPixel32(4, 4) == 0xFF55AA33, label + ": narrower renderer pixels");pixels.dispose();
				next.dispose();
				check(GL.getError() == GL.NO_ERROR, label + ": no GL errors");
			} catch (error:Dynamic) {
				errors.push(label + ": " + Std.string(error) + haxe.CallStack.toString(haxe.CallStack.exceptionStack()));
			}
			bindVao(null);
			if (extra >= 0) GL.disableVertexAttribArray(extra);
			if (extra >= 0 && host.particlesInstancingSupported) host.glVertexAttribDivisorCompat(extra, 0);
			if (vao != null) deleteVao(vao);
			if (foreign != null) GL.deleteBuffer(foreign);
			context.dispose();target.dispose();source.dispose();image.dispose();quad.dispose();
		}
		for (action in ["dispose", "invalidate"]) {
			var retiring = new GLRenderContext(), survivor = new GLRenderContext();
			var source = Texture.fromColor(8, 8, 0xFFFFFF), quad = new Quad(8, 8, 0x55AA33);
			var first = new RenderTexture(null, 8, 8, true, true, 1), second = new RenderTexture(null, 8, 8, true, true, 1);
			var label = action + "/live-survivor";
			try {
				cases++;
				retiring.beginFrame(new Viewport(0, 0, 8, 8), new Matrix(), 0, 1, true, first.renderTarget);
				retiring.drawTexturedQuad(new Matrix(), 8, 8, 1, BlendMode.NORMAL, source);retiring.endFrame();
				survivor.beginFrame(new Viewport(0, 0, 8, 8), new Matrix(), 0, 1, true, second.renderTarget);
				survivor.drawFastQuadMesh(quad, new Matrix(), 1);
				var positions = [survivor.simpleQuadPositionLocation, survivor.simpleQuadTexCoordLocation];
				var buffer = survivor.simpleQuadVertexBuffer;
				if (action == "dispose") retiring.dispose();else retiring.invalidate();
				for (location in positions) check(enabled(location) && bufferAt(location) == bufferIdentity(buffer), label + ": survivor attributes remain bound");
				check(GLBindings.program() == survivor.simpleQuadProgram, label + ": survivor program retained");
				quad.color = 0xAA7733;
				check(survivor.drawFastQuadMesh(quad, new Matrix(), 1), label + ": live renderer continues without repair");
				survivor.endFrame();
				var pixels = survivor.captureRenderTarget(second.renderTarget);
				check(pixels.getPixel32(4, 4) == 0xFFAA7733, label + ": survivor pixels");pixels.dispose();
				check(GL.getError() == GL.NO_ERROR, label + ": no GL errors");
			} catch (error:Dynamic) errors.push(label + ": " + Std.string(error));
			retiring.dispose();survivor.dispose();source.dispose();quad.dispose();first.dispose();second.dispose();
		}
		host.invalidateRenderStateCache();
		return {success:errors.length == 0, assertions:checks, errors:errors, cases:cases};
	}

	static function enabled(location:Int):Bool {
		var value:Dynamic = GL.getVertexAttrib(location, GL.VERTEX_ATTRIB_ARRAY_ENABLED);
		return value == true || value == 1;
	}
	static function bufferAt(location:Int):Dynamic {
		#if (js && html5)
		return GL.getVertexAttrib(location, GL.VERTEX_ATTRIB_ARRAY_BUFFER_BINDING);
		#else
		return GL.getVertexAttribi(location, GL.VERTEX_ATTRIB_ARRAY_BUFFER_BINDING);
		#end
	}
	static function bufferIdentity(buffer:GLBuffer):Dynamic {
		#if (js && html5)
		return buffer;
		#else
		return buffer == null ? 0 : @:privateAccess buffer.id;
		#end
	}
	static function createVao():Dynamic {
		#if (js && html5)
		var gl:Dynamic = GL.context;
		return Reflect.isFunction(gl.createVertexArray) ? gl.createVertexArray() : gl.getExtension("OES_vertex_array_object").createVertexArrayOES();
		#else
		var vao = GL.createVertexArray();
		if (vao != null) NativeCFFI.lime_gl_object_deregister(vao);
		return vao;
		#end
	}
	static function currentVao():Dynamic {
		#if (js && html5)
		return GLBindings.vertexArray();
		#else
		return GL.getInteger(GL.VERTEX_ARRAY_BINDING);
		#end
	}
	static function vaoIdentity(value:Dynamic):Dynamic {
		#if (js && html5)
		return value;
		#else
		var vao:lime.graphics.opengl.GLVertexArrayObject = cast value;
		return vao == null ? 0 : @:privateAccess vao.id;
		#end
	}
	static function bindVao(value:Dynamic):Void {
		#if (js && html5)
		var gl:Dynamic = GL.context;
		if (Reflect.isFunction(gl.bindVertexArray)) gl.bindVertexArray(value);
		else {var extension:Dynamic = gl.getExtension("OES_vertex_array_object");if (extension != null) extension.bindVertexArrayOES(value);}
		#else
		GL.bindVertexArray(cast value);
		#end
	}
	static function deleteVao(value:Dynamic):Void {
		#if (js && html5)
		var gl:Dynamic = GL.context;
		if (Reflect.isFunction(gl.deleteVertexArray)) gl.deleteVertexArray(value);
		else gl.getExtension("OES_vertex_array_object").deleteVertexArrayOES(value);
		#else
		GL.deleteVertexArray(cast value);
		#end
	}
}

#if !(js && html5)
private class RetirementWithoutVertexArrays extends lime._internal.backend.native.NativeOpenGLRenderContext {
	public function new() super();
	public override function createVertexArray():lime.graphics.opengl.GLVertexArrayObject return null;
}
#end
