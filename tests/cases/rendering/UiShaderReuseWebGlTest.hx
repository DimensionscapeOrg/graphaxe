package cases.rendering;

import gx._internal.lime.rendering.GLRenderContext;
import lime.graphics.opengl.GL;
import utest.Assert;
import utest.Test;

@:access(lime.graphics.opengl.GL)
class UiShaderReuseWebGlTest extends Test {
	public function testSdfAndBlurReuseOnWebGl():Void {
		#if (js && html5)
		for(api in ["webgl","webgl2"]) {
			var canvas=js.Browser.document.createCanvasElement();canvas.width=128;canvas.height=32;
			var native:Dynamic=canvas.getContext(api);
			if(native==null){trace("Skipping UI shader reuse: "+api+" unavailable");Assert.pass();continue;}
			var previous=GL.context;GL.context=cast native;var context=new GLRenderContext();
			var result=support.UiShaderReuseOracle.run(context);context.dispose();GL.context=previous;
			Assert.isTrue(result.success,haxe.Json.stringify(result));
		}
		#end
	}
	public function testPreparationOnWebGl():Void {
		#if (js && html5)
		for (api in ["webgl", "webgl2"]) {
			var canvas = js.Browser.document.createCanvasElement(); canvas.width = 128; canvas.height = 32;
			var native:Dynamic = canvas.getContext(api);
			if (native == null) { trace("Skipping UI shader preparation: " + api + " unavailable"); Assert.pass(); continue; }
			var previous = GL.context; GL.context = cast native; var context = new GLRenderContext();
			var result = support.UiShaderPreparationOracle.run(context); context.dispose(); GL.context = previous;
			Assert.isTrue(result.success, haxe.Json.stringify(result));
		}
		#end
	}
}
