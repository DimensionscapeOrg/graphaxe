package cases.rendering;

import gx.display.BlendMode;
import gx.math.Matrix;
import gx.particles.ParticleEmissionShape;
import gx.particles.ParticleEmitter;
import gx.rendering.BatchTextureInfo;
import gx.rendering.TextureBatchMode;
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
@:access(gx.particles._internal.Particle)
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

	public function testDefaultsKeepTheOlderFadeOneColourAndSize():Void
	{
		var emitter = new ParticleEmitter(texture(), 4);
		var particle = born(emitter, 0x336699, 0.8);
		particle.life = 0.5;
		Assert.floatEquals(0.8 * 0.25, emitter.alphaOf(particle));
		Assert.equals(0x336699, emitter.colorOf(particle));
		Assert.floatEquals(particle.scale, emitter.scaleOf(particle));
	}

	public function testFadeRunsToItsEndAlongItsCurveAfterFadingIn():Void
	{
		var emitter = new ParticleEmitter(texture(), 4);
		emitter.alphaEnd = 0.2;
		emitter.fadeCurve = 1.0;
		var particle = born(emitter, 0xFFFFFF, 1.0);
		particle.life = 0.5;
		Assert.floatEquals(0.6, emitter.alphaOf(particle));
		particle.life = 0.0;
		Assert.floatEquals(0.2, emitter.alphaOf(particle));
		// Fading in over the first fifth of its life: a tenth in, half way up
		emitter.fadeIn = 0.2;
		particle.life = 0.9;
		Assert.floatEquals((0.2 + 0.8 * 0.9) * 0.5, emitter.alphaOf(particle));
	}

	public function testColourTurnsToTheEndColourItWasBornWith():Void
	{
		var emitter = new ParticleEmitter(texture(), 4);
		emitter.colorOverLife = true;
		emitter.endColor = 0x0000FF;
		var particle = born(emitter, 0xFF0000, 1.0);
		// Changing the emitter's end colour later leaves a live particle's alone
		emitter.endColor = 0x00FF00;
		particle.life = 0.5;
		Assert.equals(0x7F007F, emitter.colorOf(particle));
		particle.life = 0.0;
		Assert.equals(0x0000FF, emitter.colorOf(particle));
	}

	public function testSizeGoesToItsEndMultiple():Void
	{
		var emitter = new ParticleEmitter(texture(), 4);
		emitter.scaleEnd = 0.25;
		var particle = born(emitter, 0xFFFFFF, 1.0);
		particle.scale = 2.0;
		particle.life = 0.0;
		Assert.floatEquals(0.5, emitter.scaleOf(particle));
		particle.life = 0.5;
		Assert.floatEquals(2.0 * (1 - 0.75 * 0.5), emitter.scaleOf(particle));
	}

	public function testEmissionShapes():Void
	{
		var emitter = new ParticleEmitter(texture(), 600);
		emitter.emitterX = 100;
		emitter.emitterY = 50;
		emitter.emissionAreaWidth = 80;
		emitter.emissionAreaHeight = 40;
		emitter.emissionShape = ParticleEmissionShape.RING;
		for (_ in 0...200) emitter.emitConfiguredParticle();
		var inside = true, onEdge = true;
		for (i in 0...200)
		{
			var p = emitter.particles[i];
			var dx = (p.x - 100) / 40, dy = (p.y - 50) / 20;
			if (Math.abs(dx * dx + dy * dy - 1) > 1e-6) onEdge = false;
		}
		Assert.isTrue(onEdge);
		emitter.emissionShape = ParticleEmissionShape.ELLIPSE;
		for (_ in 0...200) emitter.emitConfiguredParticle();
		for (i in 200...400)
		{
			var p = emitter.particles[i];
			var dx = (p.x - 100) / 40, dy = (p.y - 50) / 20;
			if (dx * dx + dy * dy > 1 + 1e-6) inside = false;
		}
		Assert.isTrue(inside);
		emitter.emissionShape = ParticleEmissionShape.RECTANGLE;
		for (_ in 0...200) emitter.emitConfiguredParticle();
		var corner = false;
		for (i in 400...600)
		{
			var p = emitter.particles[i];
			Assert.isTrue(Math.abs(p.x - 100) <= 40 && Math.abs(p.y - 50) <= 20);
			var dx = (p.x - 100) / 40, dy = (p.y - 50) / 20;
			if (dx * dx + dy * dy > 1) corner = true;
		}
		// A rectangle reaches its corners, past the ellipse
		Assert.isTrue(corner);
	}

	public function testInstancesCarryTheLifeCurves():Void
	{
		var emitter = new ParticleEmitter(texture(), 4);
		emitter.colorOverLife = true;
		emitter.endColor = 0x000000;
		emitter.fadeCurve = 1.0;
		var particle = born(emitter, 0xFFFFFF, 1.0);
		particle.life = 0.5;
		particle.rotation = 0.0;
		particle.scale = 1.0;
		emitter.scaleEnd = 3.0;
		var data = new Float32Array(ParticleEmitter.INSTANCE_FLOATS);
		Assert.equals(1, emitter.__writeInstanceData(data, 0, new Matrix(), 1.0));
		// Scale 1 going to 3: 2 half way; alpha half way; colour half way to black (premultiplied or not)
		Assert.floatEquals(2.0, data[0]);
		Assert.floatEquals(0.5, data[19]);
		Assert.isTrue(Math.abs(data[16] - 127 / 255) < 1e-6 || Math.abs(data[16] - 127 / 255 * 0.5) < 1e-6);
	}

	public function testABatchesTextureInfoIsSetAgainWhole():Void
	{
		var info = new BatchTextureInfo(TextureBatchMode.SINGLE, texture());
		info.samplingData = new Float32Array(6);
		info.samplingVertexCount = 1;
		info.sourceLocalSelectors = true;
		var textures = [texture()];
		Assert.equals(info, info.setTo(TextureBatchMode.MULTI_SAMPLER, null, textures, null, 0));
		Assert.isNull(info.texture);
		Assert.equals(textures, info.textures);
		Assert.isNull(info.samplingData);
		Assert.equals(0, info.samplingVertexCount);
		Assert.isFalse(info.sourceLocalSelectors);
		info.release();
		Assert.isNull(info.textures);
		Assert.equals(TextureBatchMode.SINGLE, info.mode);
	}

	/** One particle born now with `color` and `alpha`, a life of 1 s. **/
	static function born(emitter:ParticleEmitter, color:Int, alpha:Float):gx.particles._internal.Particle
	{
		emitter.lifeMin = emitter.lifeMax = 1.0;
		emitter.emitColor = color;
		emitter.alphaStart = alpha;
		emitter.emitConfiguredParticle();
		return emitter.particles[emitter.particleCount - 1];
	}

	static function texture():Texture
	{
		return new Texture(new TextureData(8, 8, null, false));
	}
}
