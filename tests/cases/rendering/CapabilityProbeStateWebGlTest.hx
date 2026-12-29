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

	/** Chrome names an array as bound after it was deleted, where a 2D texture was unbound in between. **/
	public function testAnArrayDeletedWhileBoundIsNotBoundAgain():Void
	{
		#if (js && html5)
		var canvas=js.Browser.document.createCanvasElement();canvas.width=32;canvas.height=32;
		var native:Dynamic=canvas.getContext("webgl2");if(native==null){Assert.pass();return;}
		var previous=GL.context;GL.context=cast native;
		var array=GL.createTexture();
		GL.activeTexture(GL.TEXTURE0);GL.bindTexture(GL.TEXTURE_2D_ARRAY,array);GL.bindTexture(GL.TEXTURE_2D,null);GL.deleteTexture(array);
		Assert.equals(GL.NO_ERROR,GL.getError());
		var context=new GLRenderContext();context.getMaxBatchTextureSlots();
		Assert.isTrue(context.supportsTextureArrays());
		Assert.equals(GL.NO_ERROR,GL.getError());
		context.dispose();GL.context=previous;
		#end
	}
}
