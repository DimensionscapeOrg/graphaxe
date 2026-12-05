package cases.rendering;

import gx._internal.lime.rendering.GLRenderContext;
import gx._internal.lime.rendering.MeshProgramHandle;
import gx.rendering.BatchShaderVariant;
import haxe.ds.IntMap;
import utest.Assert;
import utest.Test;

/** Readiness must stay metadata-only, including before native initialization. */
@:access(gx._internal.lime.rendering.GLRenderContext)
class GLSamplerReadinessTest extends Test
{
	public function testCompatibleReadinessRespectsCapabilitiesAndTransport():Void
	{
		#if js
		var context:GLRenderContext = Type.createEmptyInstance(GLRenderContext);
		context.program = null;
		Assert.isFalse(context.isBatchShaderReady(new BatchShaderVariant(MULTI_SAMPLER, 3)));
		context.program = cast {};
		context.maxBatchTextureSlots = 6;
		context.textureArraysSupported = true;
		context.multiSamplerPrograms = new IntMap();
		context.multiArraySamplerPrograms = new IntMap();
		context.multiSamplerPrograms.set(4, new MeshProgramHandle(cast {}));
		Assert.isTrue(context.isBatchShaderReady(new BatchShaderVariant(MULTI_SAMPLER, 3)));
		Assert.isTrue(context.isBatchShaderReady(new BatchShaderVariant(MULTI_SAMPLER, 4)));
		Assert.isFalse(context.isBatchShaderReady(new BatchShaderVariant(MULTI_SAMPLER, 5)));
		Assert.isFalse(context.isBatchShaderReady(new BatchShaderVariant(MULTI_ARRAY_SAMPLER, 3)));
		context.multiSamplerPrograms.set(6, new MeshProgramHandle(cast {}));
		Assert.isTrue(context.isBatchShaderReady(new BatchShaderVariant(MULTI_SAMPLER, 5)));
		Assert.isTrue(context.isBatchShaderReady(new BatchShaderVariant(MULTI_SAMPLER, 6)));
		Assert.isFalse(context.isBatchShaderReady(new BatchShaderVariant(MULTI_SAMPLER, 7)));
		context.multiArraySamplerPrograms.set(4, new MeshProgramHandle(cast {}));
		Assert.isTrue(context.isBatchShaderReady(new BatchShaderVariant(MULTI_ARRAY_SAMPLER, 3)));
		context.textureArraysSupported = false;
		Assert.isFalse(context.isBatchShaderReady(new BatchShaderVariant(MULTI_ARRAY_SAMPLER, 3)));
		context.maxBatchTextureSlots = 2;
		Assert.isFalse(context.isBatchShaderReady(new BatchShaderVariant(MULTI_SAMPLER, 3)));
		#else
		// It stands in for programs with empty objects, which only JavaScript takes
		Assert.pass();
		#end
	}
}
