package cases.rendering;

import gx.display.BlendMode;
import gx.math.Matrix;
import gx.particles.ParticleBatch;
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
@:access(gx.particles.ParticleBatch)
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
		new OneParticle(emitter, 0).x = 300.0;
		emitter.markGeometryDirty();
		var bounds = emitter.getLocalBounds();
		Assert.isTrue(bounds.contains(300.0, 50.0));
		Assert.isFalse(bounds.contains(100.0, 50.0));

		// A non-batchable emitter is drawn from the same CPU geometry.
		new OneParticle(emitter, 0).x = 500.0;
		emitter.markGeometryDirty();
		emitter.__prepareStandaloneDraw();
		Assert.isFalse(emitter.geometryDirty);
	}

	public function testDefaultsKeepTheOlderFadeOneColourAndSize():Void
	{
		var emitter = new ParticleEmitter(texture(), 4);
		var particle = born(emitter, 0x336699, 0.8);
		particle.life = 0.5;
		Assert.floatEquals(0.8 * 0.25, emitter.alphaOf(particle.index));
		Assert.equals(0x336699, emitter.colorOf(particle.index));
		Assert.floatEquals(particle.scale, emitter.scaleOf(particle.index));
	}

	public function testFadeRunsToItsEndAlongItsCurveAfterFadingIn():Void
	{
		var emitter = new ParticleEmitter(texture(), 4);
		emitter.alphaEnd = 0.2;
		emitter.fadeCurve = 1.0;
		var particle = born(emitter, 0xFFFFFF, 1.0);
		particle.life = 0.5;
		Assert.floatEquals(0.6, emitter.alphaOf(particle.index));
		particle.life = 0.0;
		Assert.floatEquals(0.2, emitter.alphaOf(particle.index));
		// Fading in over the first fifth of its life: a tenth in, half way up
		emitter.fadeIn = 0.2;
		particle.life = 0.9;
		Assert.floatEquals((0.2 + 0.8 * 0.9) * 0.5, emitter.alphaOf(particle.index));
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
		Assert.equals(0x7F007F, emitter.colorOf(particle.index));
		particle.life = 0.0;
		Assert.equals(0x0000FF, emitter.colorOf(particle.index));
	}

	public function testSizeGoesToItsEndMultiple():Void
	{
		var emitter = new ParticleEmitter(texture(), 4);
		emitter.scaleEnd = 0.25;
		var particle = born(emitter, 0xFFFFFF, 1.0);
		particle.scale = 2.0;
		particle.life = 0.0;
		Assert.floatEquals(0.5, emitter.scaleOf(particle.index));
		particle.life = 0.5;
		Assert.floatEquals(2.0 * (1 - 0.75 * 0.5), emitter.scaleOf(particle.index));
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
			var p = new OneParticle(emitter, i);
			var dx = (p.x - 100) / 40, dy = (p.y - 50) / 20;
			if (Math.abs(dx * dx + dy * dy - 1) > 1e-6) onEdge = false;
		}
		Assert.isTrue(onEdge);
		emitter.emissionShape = ParticleEmissionShape.ELLIPSE;
		for (_ in 0...200) emitter.emitConfiguredParticle();
		for (i in 200...400)
		{
			var p = new OneParticle(emitter, i);
			var dx = (p.x - 100) / 40, dy = (p.y - 50) / 20;
			if (dx * dx + dy * dy > 1 + 1e-6) inside = false;
		}
		Assert.isTrue(inside);
		emitter.emissionShape = ParticleEmissionShape.RECTANGLE;
		for (_ in 0...200) emitter.emitConfiguredParticle();
		var corner = false;
		for (i in 400...600)
		{
			var p = new OneParticle(emitter, i);
			Assert.isTrue(Math.abs(p.x - 100) <= 40 && Math.abs(p.y - 50) <= 20);
			var dx = (p.x - 100) / 40, dy = (p.y - 50) / 20;
			if (dx * dx + dy * dy > 1) corner = true;
		}
		// A rectangle reaches its corners, past the ellipse
		Assert.isTrue(corner);
	}

	public function testParticlesStartAnywhereRoundUnlessGivenARange():Void
	{
		var emitter = new ParticleEmitter(texture(), 400);
		var quarters = [0, 0, 0, 0];
		for (_ in 0...200) emitter.emitConfiguredParticle();
		for (i in 0...200) quarters[Std.int(new OneParticle(emitter, i).rotation / (Math.PI * 0.5))]++;
		for (count in quarters) Assert.isTrue(count > 0);

		emitter.clearParticles();
		emitter.rotationMin = -0.2;
		emitter.rotationMax = 0.3;
		for (_ in 0...100) emitter.emitConfiguredParticle();
		// A burst starts its particles in the same range
		emitter.emitBurst(0.0, 0.0, 100);
		var least = 1.0, most = -1.0;
		for (i in 0...200)
		{
			var rotation = new OneParticle(emitter, i).rotation;
			least = Math.min(least, rotation);
			most = Math.max(most, rotation);
		}
		Assert.isTrue(least >= -0.2 && least < 0.0);
		Assert.isTrue(most <= 0.3 && most > 0.1);
	}

	public function testAlignedParticlesPointAlongTheirTravel():Void
	{
		var emitter = new ParticleEmitter(texture(), 8);
		emitter.alignToVelocity = true;
		emitter.speedMin = emitter.speedMax = 100.0;
		emitter.angle = 0.6;
		emitter.spread = 0.0;
		emitter.spinMin = emitter.spinMax = 9.0;
		emitter.gravityX = 0.0;
		emitter.gravityY = 400.0;
		emitter.fadeCurve = 0.0;
		var particle = born(emitter, 0xFFFFFF, 1.0);
		// From its first frame, before it has moved
		Assert.floatEquals(0.6, particle.rotation);
		particle.scale = 1.0;
		particle.scaleVelocity = 0.0;

		// Falling turns it, and spin doesn't
		emitter.advanceTime(0.25);
		var heading = Math.atan2(Math.sin(0.6) * 100.0 + 100.0, Math.cos(0.6) * 100.0);
		Assert.floatEquals(heading, particle.rotation);
		var data = new Float32Array(ParticleBatch.INSTANCE_FLOATS);
		emitter.__writeInstanceData(data, 0, new Matrix(), 1.0);
		Assert.floatEquals(Math.cos(heading), data[0], 1e-5);
		Assert.floatEquals(Math.sin(heading), data[1], 1e-5);

		// Art drawn pointing down leads with its bottom
		emitter.textureAngle = Math.PI * 0.5;
		emitter.advanceTime(0.001);
		Assert.floatEquals(Math.atan2(particle.vy, particle.vx) - Math.PI * 0.5, particle.rotation);

		// A burst points outwards; a particle thrown backwards faces the way it goes
		emitter.textureAngle = 0.0;
		emitter.emitBurst(0.0, 0.0, 4);
		for (i in 1...5)
		{
			var each = new OneParticle(emitter, i);
			Assert.floatEquals(Math.atan2(each.vy, each.vx), each.rotation);
		}
		emitter.speedMin = emitter.speedMax = -100.0;
		var backwards = born(emitter, 0xFFFFFF, 1.0);
		Assert.floatEquals(Math.atan2(backwards.vy, backwards.vx), backwards.rotation);
	}

	public function testAnAlignedParticleThatStopsKeepsItsAngle():Void
	{
		var emitter = new ParticleEmitter(texture(), 2);
		emitter.alignToVelocity = true;
		emitter.speedMin = emitter.speedMax = 0.0;
		emitter.angle = -1.2;
		emitter.spread = 0.0;
		emitter.gravityY = 0.0;
		// Born still, it points the way it was sent
		var particle = born(emitter, 0xFFFFFF, 1.0);
		Assert.floatEquals(-1.2, particle.rotation);
		emitter.advanceTime(0.1);
		Assert.floatEquals(-1.2, particle.rotation);
		particle.vx = -10.0;
		emitter.advanceTime(0.1);
		Assert.floatEquals(Math.PI, particle.rotation);
		// Drag strong enough to stop it outright
		emitter.drag = 100.0;
		emitter.advanceTime(0.1);
		Assert.equals(0.0, particle.vx);
		Assert.floatEquals(Math.PI, particle.rotation);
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
		var data = new Float32Array(ParticleBatch.INSTANCE_FLOATS);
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
	static function born(emitter:ParticleEmitter, color:Int, alpha:Float):OneParticle
	{
		emitter.lifeMin = emitter.lifeMax = 1.0;
		emitter.emitColor = color;
		emitter.alphaStart = alpha;
		emitter.emitConfiguredParticle();
		return new OneParticle(emitter, emitter.numParticles - 1);
	}

	static function texture():Texture
	{
		return new Texture(new TextureData(8, 8, null, false));
	}
}

/** One of an emitter's particles: its numbers, from the columns they are kept in. **/
@:access(gx.particles.ParticleEmitter)
private class OneParticle
{
	public final index:Int;
	public var x(get, set):Float;
	public var y(get, never):Float;
	public var vx(get, set):Float;
	public var vy(get, never):Float;
	public var rotation(get, set):Float;
	public var life(get, set):Float;
	public var scale(get, set):Float;
	public var scaleVelocity(never, set):Float;

	final emitter:ParticleEmitter;

	public function new(emitter:ParticleEmitter, index:Int)
	{
		this.emitter = emitter;
		this.index = index;
	}

	function get_x():Float return emitter.quads.x[index];
	function set_x(value:Float):Float return emitter.quads.x[index] = value;
	function get_y():Float return emitter.quads.y[index];
	function get_vx():Float return emitter.velocityX[index];
	function set_vx(value:Float):Float return emitter.velocityX[index] = value;
	function get_vy():Float return emitter.velocityY[index];
	function get_rotation():Float return emitter.quads.rotation[index];
	function set_rotation(value:Float):Float return emitter.quads.rotation[index] = value;
	function get_life():Float return emitter.life[index];
	function set_life(value:Float):Float return emitter.life[index] = value;
	function get_scale():Float return emitter.sizes[index];
	function set_scale(value:Float):Float return emitter.sizes[index] = value;
	function set_scaleVelocity(value:Float):Float return emitter.scaleVelocity[index] = value;
}
