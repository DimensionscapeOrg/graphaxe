package cases.rendering;

import StringTools;
import gx.rendering.ShaderEffect;
import gx.rendering.ShaderUniform;
import gx.rendering.ShaderUniformType;
import utest.Assert;
import utest.Test;

class ShaderValueObjectTest extends Test
{
	public function testShaderEffectUsesExplicitOrGeneratedProgramKeys():Void
	{
		var generatedA = new ShaderEffect();
		var generatedB = new ShaderEffect("");
		var explicit = new ShaderEffect("demo.program");

		Assert.isTrue(StringTools.startsWith(generatedA.programKey, "gx.rendering.ShaderEffect#"));
		Assert.isTrue(StringTools.startsWith(generatedB.programKey, "gx.rendering.ShaderEffect#"));
		Assert.notEquals(generatedA.programKey, generatedB.programKey);
		Assert.equals("demo.program", explicit.programKey);
		Assert.isTrue(generatedA.getFragmentSource().indexOf("graphaxeEffectFragment") >= 0);
		Assert.isTrue(generatedA.getFragmentSource().indexOf("sampledColor * vertexColor") >= 0);
		Assert.isNull(generatedA.getVertexSource());
	}

	public function testShaderUniformCloneAndMatchingUseStableNameTypeAndValues():Void
	{
		var uniform = new ShaderUniform("u_color", ShaderUniformType.FLOAT4, [1.0, 0.5, 0.25, 1.0]);
		var clone = uniform.clone();

		Assert.equals("float1", ShaderUniformType.FLOAT1);
		Assert.equals("float2", ShaderUniformType.FLOAT2);
		Assert.equals("float4", ShaderUniformType.FLOAT4);
		Assert.equals("matrix4", ShaderUniformType.MATRIX4);
		Assert.isTrue(clone != uniform);
		Assert.equals("u_color", clone.name);
		Assert.equals(ShaderUniformType.FLOAT4, clone.type);
		Assert.same([1.0, 0.5, 0.25, 1.0], clone.values);

		clone.values[0] = 9.0;
		Assert.floatEquals(1.0, uniform.values[0]);
		Assert.isTrue(uniform.matches(new ShaderUniform("u_color", ShaderUniformType.FLOAT4, [1.0, 0.5, 0.25, 1.0])));
		Assert.isFalse(uniform.matches(new ShaderUniform("u_tint", ShaderUniformType.FLOAT4, [1.0, 0.5, 0.25, 1.0])));
		Assert.isFalse(uniform.matches(new ShaderUniform("u_color", ShaderUniformType.FLOAT2, [1.0, 0.5])));
		Assert.isFalse(uniform.matches(new ShaderUniform("u_color", ShaderUniformType.FLOAT4, [1.0, 0.5, 0.25, 0.5])));
	}
}
