package cases.rendering;

import gx._internal.lime.rendering.GLRenderContext;
import lime.graphics.opengl.GL;
import utest.Assert;
import utest.Test;

@:access(lime.graphics.opengl.GL)
class RenderTargetLifetimeWebGlTest extends Test
{
	public function testDisposalRetainsScopeOwnedNativeResources():Void
	{
		#if (js && html5)
		for (api in ["webgl", "webgl2"]) {
			var canvas = js.Browser.document.createCanvasElement(); canvas.width = 32; canvas.height = 32;
			var native:Dynamic = canvas.getContext(api);
			if (native == null) { Assert.pass(); continue; }
			var previous = GL.context; GL.context = cast native; var context = new GLRenderContext();
			var originals:Map<String, Dynamic> = [], deleted:Map<String, Array<Dynamic>> = [], duplicates:Array<String> = [];
			for (name in ["deleteFramebuffer", "deleteRenderbuffer", "deleteTexture"]) {
				var original:Dynamic = Reflect.field(native, name); originals.set(name, original); deleted.set(name, []);
				Reflect.setField(native, name, Reflect.makeVarArgs(function(args:Array<Dynamic>):Dynamic {
					if (args[0] != null) {
						if (deleted.get(name).indexOf(args[0]) >= 0) duplicates.push(name);
						deleted.get(name).push(args[0]);
					}
					return Reflect.callMethod(native, original, args);
				}));
			}
			var result = support.RenderTargetLifetimeOracle.run(context); context.dispose(); GL.context = previous;
			for (name => original in originals) Reflect.setField(native, name, original);
			Assert.isTrue(result.success, haxe.Json.stringify(result));
			Assert.equals(0, duplicates.length, "Native objects are deleted once across retirement, teardown and repeated disposal: " + duplicates.join(","));
		}
		#end
	}
}
