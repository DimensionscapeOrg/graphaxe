package support;

#if ((cpp || hl) && lime_cffi && !macro)
import gx._internal.lime.rendering.GLRenderContext;
import lime.graphics.opengl.GL;

/** Reproduces sequential independently cached renderers on one native GL context. */
class RendererInterleavingOracle {
	public static function run(host:GLRenderContext):Dynamic {
		var steps:Array<Dynamic> = [], errors:Array<String> = [], checks = 0;
		for (spec in [
			{name:"video_compositor", run:VideoCompositorOracle.run},
			{name:"capture", run:CaptureStateOracle.run},
			{name:"target_failures", run:RenderTargetFailureOracle.run},
			{name:"target_lifetime", run:RenderTargetLifetimeOracle.run},
			{name:"copy_lifetime", run:TextureCopyLifetimeOracle.run},
			{name:"backdrop_copy", run:BackdropCopyOracle.run}
		]) {
			var context = new GLRenderContext();
			try {
				record(steps, spec.name + "/before");
				var result:Dynamic = spec.run(context);
				checks += result.assertions;
				if (!result.success) throw haxe.Json.stringify(result.errors);
				record(steps, spec.name + "/drawn");
				context.dispose();
				record(steps, spec.name + "/disposed");
			} catch (error:Dynamic) {
				errors.push(spec.name + ": " + Std.string(error) + haxe.CallStack.toString(haxe.CallStack.exceptionStack()));
				break;
			}
		}
		host.invalidateRenderStateCache();
		return {success:errors.length == 0, assertions:checks, errors:errors, steps:steps};
	}

	static function record(steps:Array<Dynamic>, label:String):Void {
		var attributes:Array<Dynamic> = [];
		for (index in 0...GL.getInteger(GL.MAX_VERTEX_ATTRIBS)) {
			if (GL.getVertexAttribi(index, GL.VERTEX_ATTRIB_ARRAY_ENABLED) == 0) continue;
			attributes.push({index:index, buffer:GL.getVertexAttribi(index, GL.VERTEX_ATTRIB_ARRAY_BUFFER_BINDING),
				stride:GL.getVertexAttribi(index, GL.VERTEX_ATTRIB_ARRAY_STRIDE)});
		}
		var state = {label:label, vao:GL.getInteger(GL.VERTEX_ARRAY_BINDING), attributes:attributes};
		steps.push(state);
		Sys.println(haxe.Json.stringify(state));
	}
}
#end
