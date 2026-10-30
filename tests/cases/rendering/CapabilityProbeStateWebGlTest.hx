package cases.rendering;

import gx._internal.lime.rendering.GLRenderContext;
import lime.graphics.opengl.GL;
import utest.Assert;
import utest.Test;

@:access(lime.graphics.opengl.GL)
class CapabilityProbeStateWebGlTest extends Test
{
	public function testCapabilityProbeStateRecovery():Void
	{
		#if (js && html5)
		var canvas=js.Browser.document.createCanvasElement();canvas.width=32;canvas.height=32;
		var native:Dynamic=canvas.getContext("webgl2");if(native==null){Assert.pass();return;}
		var previous=GL.context;GL.context=cast native;var context=new GLRenderContext();
		var result=support.CapabilityProbeStateOracle.run(context);context.dispose();GL.context=previous;
		Assert.isTrue(result.success,haxe.Json.stringify(result));
		#end
	}
}
