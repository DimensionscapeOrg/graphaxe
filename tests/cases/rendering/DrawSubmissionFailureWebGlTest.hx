package cases.rendering;

import gx._internal.lime.rendering.GLRenderContext;
import lime.graphics.opengl.GL;
import utest.Assert;
import utest.Test;

@:access(lime.graphics.opengl.GL)
class DrawSubmissionFailureWebGlTest extends Test
{
	public function testDrawSubmissionFailureRecovery():Void
	{
		#if (js && html5)
		for(api in ["webgl","webgl2"]) {
			var canvas=js.Browser.document.createCanvasElement();canvas.width=32;canvas.height=32;
			var native:Dynamic=canvas.getContext(api);if(native==null){Assert.pass();continue;}
			var previous=GL.context;GL.context=cast native;var context=new GLRenderContext();
			var result=support.DrawSubmissionFailureOracle.run(context);context.dispose();GL.context=previous;
			trace(api+" submission recovery: "+result.assertions+" checks / "+result.cases+" injected failures");
			Assert.isTrue(result.success,api+": "+haxe.Json.stringify(result));
		}
		#end
	}
}
