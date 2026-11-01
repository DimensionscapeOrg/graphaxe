package support;

#if ((cpp || hl) && lime_cffi && !macro)
import gx._internal.lime.rendering.GLBindings;
import gx._internal.lime.rendering.GLRenderContext;
import gx._internal.lime.rendering.TextureArrayProbeState;
import gx.display._internal.GPUViewGLState;
import gx.textures.Texture;
import lime._internal.backend.native.NativeCFFI;
import lime.graphics.opengl.GL;
import lime.graphics.opengl.GL.GLObject;
import lime.graphics.opengl.GL.GLObjectType;
import lime.utils.Float32Array;

/** Queries must not adopt external resources for Lime's garbage collector. */
@:access(lime._internal.backend.native.NativeCFFI)
@:access(gx._internal.lime.rendering.GLRenderContext)
class NativeBindingOwnershipOracle {
	public static function run(host:GLRenderContext):Dynamic {
		var checks = 0, errors:Array<String> = [];
		function check(ok:Bool, label:String):Void {checks++;if (!ok) errors.push(label);}
		host.getMaxBatchTextureSlots();
		var saved = GPUViewGLState.capture(true);
		var specs = createCases();
		for (spec in specs) {
			try {
				spec.bind(spec.object);
				check(spec.query() == spec.object, spec.name + ": registered identity retained");
				spec.bind(null);
				check(spec.query() == null, spec.name + ": zero binding is null");
				spec.bind(spec.object);
				NativeCFFI.lime_gl_object_deregister(spec.object);
				check(registered(spec.object, spec.type) == null, spec.name + ": raw fixture unregistered");
				var borrowed = spec.query();
				check(borrowed != null && id(borrowed) == id(spec.object), spec.name + ": raw ID retained");
				check(registered(spec.object, spec.type) == null, spec.name + ": query does not adopt raw resource");
				check(borrowed != null && @:privateAccess borrowed.ptr == null, spec.name + ": borrowed handle has no finalizer");
				spec.bind(null);spec.bind(borrowed);
				check(id(spec.query()) == id(spec.object), spec.name + ": borrowed handle restores binding");
				var adopted = registered(spec.object, spec.type);
				if (adopted != null) NativeCFFI.lime_gl_object_deregister(adopted);
				var managed = GLObject.fromInt(spec.type, id(spec.object));
				check(spec.query() == managed, spec.name + ": later managed ownership is not hidden by a stale borrowed handle");
				check(GL.getError() == GL.NO_ERROR, spec.name + ": no GL error");
			} catch (error:Dynamic) errors.push(spec.name + ": " + Std.string(error));
			// Pre-fix queries adopt the resource: remove that test-created finalizer too.
			var adopted = registered(spec.object, spec.type);
			if (adopted != null) NativeCFFI.lime_gl_object_deregister(adopted);
			spec.bind(null);spec.destroy(spec.object);
		}
		var cases = specs.length;
		try cases += checkSnapshots(host, check) catch (error:Dynamic) errors.push("snapshots: " + Std.string(error));
		GPUViewGLState.restore(saved);
		host.invalidateRenderStateCache();
		return {success:errors.length == 0, assertions:checks, errors:errors, cases:cases};
	}

	static function createCases():Array<BindingCase> {
		return [
			{name:"buffer", type:BUFFER, object:GL.createBuffer(), bind:function(value) GL.bindBuffer(GL.ARRAY_BUFFER, value),
				query:function() return GLBindings.buffer(GL.ARRAY_BUFFER_BINDING), destroy:function(value) GL.deleteBuffer(value)},
			{name:"texture", type:TEXTURE, object:GL.createTexture(), bind:function(value) GL.bindTexture(GL.TEXTURE_2D, value),
				query:function() return GLBindings.texture(GL.TEXTURE_BINDING_2D), destroy:function(value) GL.deleteTexture(value)},
			{name:"framebuffer", type:FRAMEBUFFER, object:GL.createFramebuffer(), bind:function(value) GL.bindFramebuffer(GL.FRAMEBUFFER, value),
				query:function() return GLBindings.framebuffer(GL.FRAMEBUFFER_BINDING), destroy:function(value) GL.deleteFramebuffer(value)},
			{name:"renderbuffer", type:RENDERBUFFER, object:GL.createRenderbuffer(), bind:function(value) GL.bindRenderbuffer(GL.RENDERBUFFER, value),
				query:function() return GLBindings.renderbuffer(), destroy:function(value) GL.deleteRenderbuffer(value)},
			{name:"program", type:PROGRAM, object:createProgram(), bind:function(value) GL.useProgram(value),
				query:function() return GLBindings.program(), destroy:function(value) GL.deleteProgram(value)},
			{name:"vertex array", type:VERTEX_ARRAY_OBJECT, object:GL.createVertexArray(), bind:function(value) GL.bindVertexArray(value),
				query:function() return GLBindings.vertexArray(), destroy:function(value) GL.deleteVertexArray(value)}
		];
	}

	static function checkSnapshots(host:GLRenderContext, check:(Bool, String)->Void):Int {
		var program = host.getArrayProgram(), specs = createCases(), cases = 0;
		var index = GL.createBuffer();NativeCFFI.lime_gl_object_deregister(index);
		var buffer = specs[0].object;
		function bindFixture():Void {
			GL.activeTexture(GL.TEXTURE3);
			for (spec in specs) spec.bind(spec.object);
			GL.bindBuffer(GL.ELEMENT_ARRAY_BUFFER, index);
		}
		function clearBindings():Void {
			GL.bindVertexArray(null);GL.bindBuffer(GL.ARRAY_BUFFER, null);GL.bindBuffer(GL.ELEMENT_ARRAY_BUFFER, null);
			GL.bindTexture(GL.TEXTURE_2D, null);GL.bindFramebuffer(GL.FRAMEBUFFER, null);GL.useProgram(null);
		}
		function verify(label:String):Void {
			for (spec in specs) {
				check(id(spec.query()) == id(spec.object), label + ": " + spec.name + " binding restored");
				check(registered(spec.object, spec.type) == null, label + ": " + spec.name + " not adopted");
			}
			check(GL.getInteger(GL.ELEMENT_ARRAY_BUFFER_BINDING) == id(index), label + ": index binding restored");
			check(registered(index, BUFFER) == null, label + ": index buffer not adopted");
			check(GL.getInteger(GL.ACTIVE_TEXTURE) == GL.TEXTURE3, label + ": active texture restored");
			check(GL.getError() == GL.NO_ERROR, label + ": no GL error");
		}
		for (spec in specs) NativeCFFI.lime_gl_object_deregister(spec.object);
		bindFixture();
		var state = GPUViewGLState.capture(true);
		clearBindings();
		var nested = GPUViewGLState.capture(true);GL.activeTexture(GL.TEXTURE0);
		GPUViewGLState.restore(nested);GPUViewGLState.restore(state);
		verify("nested GPUView snapshot");cases++;
		#if cpp
		var canvas = @:privateAccess gx.display._internal.NanoVGCanvasRenderer.captureGLState();
		clearBindings();
		@:privateAccess gx.display._internal.NanoVGCanvasRenderer.restoreGLState(canvas);
		@:privateAccess gx.display._internal.NanoVGCanvasRenderer.sharedGLState = null;
		canvas = null;
		verify("NanoVG snapshot");cases++;
		#end

		// Exercise the desktop-legacy attribute supplement without creating a VAO.
		GL.bindVertexArray(null);GL.bindBuffer(GL.ARRAY_BUFFER, buffer);
		var data = new Float32Array(64);GL.bufferData(GL.ARRAY_BUFFER, data.byteLength, data, GL.STATIC_DRAW);
		var locations = [program.positionLocation, program.texCoordLocation, program.colorLocation, program.selectorLocation];
		for (location in locations) if (location >= 0) {
			GL.enableVertexAttribArray(location);GL.vertexAttribPointer(location, 4, GL.FLOAT, false, 16, 0);
		}
		var profile = host.detectedGLProfile;
		host.detectedGLProfile = OPENGL_LEGACY_EXT;
		var probe:TextureArrayProbeState;
		try probe = new TextureArrayProbeState(host, program) catch (error:Dynamic) {host.detectedGLProfile = profile;throw error;}
		host.detectedGLProfile = profile;
		probe.prepare();
		for (location in locations) if (location >= 0) GL.disableVertexAttribArray(location);
		probe.restore();
		for (location in locations) if (location >= 0) {
			check(GL.getVertexAttribi(location, GL.VERTEX_ATTRIB_ARRAY_BUFFER_BINDING) == id(buffer), "legacy snapshot: attribute buffer restored");
			check(GL.getVertexAttribi(location, GL.VERTEX_ATTRIB_ARRAY_ENABLED) != 0, "legacy snapshot: attribute enabled restored");
			GL.disableVertexAttribArray(location);
		}
		check(registered(buffer, BUFFER) == null, "legacy snapshot: attribute query did not adopt raw buffer");
		check(GL.getError() == GL.NO_ERROR, "legacy snapshot: no GL error");cases++;

		var extras:Array<BindingCase> = [
			{name:"pack buffer", type:BUFFER, object:GL.createBuffer(), bind:function(value) GL.bindBuffer(GL.PIXEL_PACK_BUFFER, value),
				query:function() return GLBindings.buffer(GL.PIXEL_PACK_BUFFER_BINDING), destroy:function(value) GL.deleteBuffer(value)},
			{name:"unpack buffer", type:BUFFER, object:GL.createBuffer(), bind:function(value) GL.bindBuffer(GL.PIXEL_UNPACK_BUFFER, value),
				query:function() return GLBindings.buffer(GL.PIXEL_UNPACK_BUFFER_BINDING), destroy:function(value) GL.deleteBuffer(value)},
			{name:"read framebuffer", type:FRAMEBUFFER, object:GL.createFramebuffer(), bind:function(value) GL.bindFramebuffer(GL.READ_FRAMEBUFFER, value),
				query:function() return GLBindings.framebuffer(GL.READ_FRAMEBUFFER_BINDING), destroy:function(value) GL.deleteFramebuffer(value)},
			{name:"array texture", type:TEXTURE, object:GL.createTexture(), bind:function(value) GL.bindTexture(GL.TEXTURE_2D_ARRAY, value),
				query:function() return GLBindings.texture(GL.TEXTURE_BINDING_2D_ARRAY), destroy:function(value) GL.deleteTexture(value)}
		];
		bindFixture();GL.activeTexture(GL.TEXTURE0);
		for (extra in extras) {extra.bind(extra.object);NativeCFFI.lime_gl_object_deregister(extra.object);}
		GL.activeTexture(GL.TEXTURE3);
		probe = new TextureArrayProbeState(host, program);probe.prepare();
		GL.activeTexture(GL.TEXTURE0);
		for (extra in extras) extra.bind(null);
		probe.restore();
		// Common state restores DRAW; the probe supplement must restore the independent READ binding.
		verify("core probe snapshot");
		GL.activeTexture(GL.TEXTURE0);
		for (extra in extras) {
			check(id(extra.query()) == id(extra.object), "core probe snapshot: " + extra.name + " restored");
			check(registered(extra.object, extra.type) == null, "core probe snapshot: " + extra.name + " not adopted");
			var adopted = registered(extra.object, extra.type);
			if (adopted != null) NativeCFFI.lime_gl_object_deregister(adopted);
			extra.bind(null);extra.destroy(extra.object);
		}
		GL.activeTexture(GL.TEXTURE3);cases++;
		probe = null;

		for (action in ["dispose", "invalidate"]) {
			var retiring = new GLRenderContext(), texture = Texture.fromColor(4, 4, 0x556677);
			retiring.getMaxBatchTextureSlots();retiring.prepareTexture(texture);
			bindFixture();
			if (action == "dispose") retiring.dispose();else retiring.invalidate();
			verify(action + " with raw foreign resources");cases++;
			retiring.dispose();texture.dispose();
		}
		// Once snapshots have released their handles, GC must not delete the raw owner's resources.
		#if hl
		hl.Gc.major();
		#elseif cpp
		cpp.vm.Gc.run(true);
		#end
		bindFixture();verify("after GC");cases++;
		check(GL.isBuffer(buffer) && GL.isBuffer(index), "after GC: buffers remain live");
		check(GL.isTexture(specs[1].object), "after GC: texture remains live");
		check(GL.isFramebuffer(specs[2].object), "after GC: framebuffer remains live");
		check(GL.isRenderbuffer(specs[3].object), "after GC: renderbuffer remains live");
		check(GL.isProgram(specs[4].object), "after GC: program remains live");
		check(GL.isVertexArray(specs[5].object), "after GC: VAO remains live");
		clearBindings();
		GL.deleteBuffer(index);
		for (spec in specs) {
			var adopted = registered(spec.object, spec.type);
			if (adopted != null) NativeCFFI.lime_gl_object_deregister(adopted);
			spec.bind(null);spec.destroy(spec.object);
		}
		return cases;
	}

	static function registered(object:GLObject, type:GLObjectType):GLObject {
		return NativeCFFI.lime_gl_object_from_id(id(object), type);
	}
	static function id(object:GLObject):Int return object == null ? 0 : @:privateAccess object.id;

	static function createProgram():GLObject {
		var vertex = GL.createShader(GL.VERTEX_SHADER), fragment = GL.createShader(GL.FRAGMENT_SHADER);
		GL.shaderSource(vertex, "#version 120\nattribute vec2 position; void main() {gl_Position = vec4(position, 0.0, 1.0);}");
		GL.shaderSource(fragment, "#version 120\nvoid main() {gl_FragColor = vec4(1.0);}");
		GL.compileShader(vertex);GL.compileShader(fragment);
		var program = GL.createProgram();GL.attachShader(program, vertex);GL.attachShader(program, fragment);GL.linkProgram(program);
		GL.deleteShader(vertex);GL.deleteShader(fragment);
		if (GL.getProgramParameter(program, GL.LINK_STATUS) == 0) throw GL.getProgramInfoLog(program);
		return program;
	}
}

private typedef BindingCase = {
	var name:String;
	var type:GLObjectType;
	var object:GLObject;
	var bind:GLObject->Void;
	var query:Void->GLObject;
	var destroy:GLObject->Void;
}
#end
