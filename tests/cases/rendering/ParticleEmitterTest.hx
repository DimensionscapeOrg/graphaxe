package cases.rendering;

import gx.display.BlendMode;
import gx.math.Matrix;
import gx.particles.ParticleEmitter;
import gx.particles.ParticleEmitterDrawMode;
import gx.rendering.VertexDataFormat;
import gx.textures.Texture;
import gx.textures.TextureData;
import lime.utils.Float32Array;
import utest.Assert;
import utest.Test;

/**
 * Regression coverage for ParticleEmitter geometry.
 *
 * - The single-texture batched path stored colour already multiplied by alpha, and the material multiplied it again
 *   when the batch was built, so particles faded and darkened with alpha squared.
 * - Rebuilding a multi-variant batch adopted the helper image's NORMAL blend mode, and clearing the variants
 *   afterwards left the material without its texture.
 * - The instanced path only marks the CPU geometry stale, but bounds were measured from it, so a filtered or
 *   clipped emitter was drawn from empty or old bounds.
 */
@:access(gx.particles.ParticleEmitter)
@:access(gx.display.MeshBatch)
class ParticleEmitterTest extends Test
{
	public function testBatchedColourIsPremultipliedOnce():Void
	{
		var emitter = new ParticleEmitter(texture(), 4);
		emitter.drawMode = ParticleEmitterDrawMode.BATCHED;
		emitter.emitBurst(0.0, 0.0, 1, 0xFF0000, 0.0, 0.0, 1.0, 1.0, 1.0, 1.0, 0.5);

		var format = emitter.vertexData.format;
		var colorOffset = format.requireAttribute(VertexDataFormat.ATTRIBUTE_COLOR).offset;
		var batch = new Float32Array(format.stride * emitter.numVertices);
		emitter.material.copyVertexDataToRaw(emitter.vertexData, batch, 0, new Matrix(), 1.0);

		Assert.floatEquals(0.5, batch[colorOffset]);
		Assert.floatEquals(0.0, batch[colorOffset + 1]);
		Assert.floatEquals(0.5, batch[colorOffset + 3]);
	}

	public function testVariantRebuildKeepsBlendModeAndClearingRestoresTexture():Void
	{
		var primary = texture();
		var emitter = new ParticleEmitter(primary, 8);
		emitter.drawMode = ParticleEmitterDrawMode.BATCHED;
		emitter.addTextureVariant(texture());
		emitter.emitBurst(0.0, 0.0, 4, 0xFFFFFF, 0.0, 0.0, 1.0, 1.0, 1.0, 1.0, 1.0);

		Assert.equals(BlendMode.ADD, emitter.blendMode);

		emitter.clearTextureVariants();
		Assert.equals(1, emitter.textureVariants.length);
		Assert.equals(primary, emitter.material.texture);
		Assert.equals(BlendMode.ADD, emitter.blendMode);
	}

	public function testBoundsFollowParticlesWhenGeometryIsOnlyMarkedStale():Void
	{
		var emitter = new ParticleEmitter(texture(), 4);
		emitter.emitBurst(100.0, 50.0, 1, 0xFFFFFF, 0.0, 0.0, 1.0, 1.0, 1.0, 1.0, 1.0);
		Assert.isTrue(emitter.getLocalBounds().contains(100.0, 50.0));

		// What the instanced path does each frame: the particle moves, the CPU geometry is only marked stale.
		emitter.particles[0].x = 300.0;
		emitter.markGeometryDirty();
		var bounds = emitter.getLocalBounds();
		Assert.isTrue(bounds.contains(300.0, 50.0));
		Assert.isFalse(bounds.contains(100.0, 50.0));

		// A non-batchable emitter is drawn from the same CPU geometry.
		emitter.particles[0].x = 500.0;
		emitter.markGeometryDirty();
		emitter.__prepareStandaloneDraw();
		Assert.isFalse(emitter.geometryDirty);
	}

	static function texture():Texture
	{
		return new Texture(new TextureData(8, 8, null, false));
	}
}
