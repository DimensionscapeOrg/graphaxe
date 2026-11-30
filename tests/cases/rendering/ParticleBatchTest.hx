package cases.rendering;

import gx.display.BlendMode;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.particles.ParticleBatch;
import gx.particles.ParticleEmitter;
import gx.particles.ParticleEmitterDrawMode;
import gx.rendering.TextureBatchMode;
import gx.rendering.VertexData;
import gx.textures.Texture;
import gx.textures.TextureData;
import lime.utils.Float32Array;
import utest.Assert;
import utest.Test;

/**
 * Coverage for ParticleBatch, the drawing half of ParticleEmitter.
 *
 * - Every texture variant counted as a texture, so a sprite sheet with more frames than there are texture slots was
 *   never instanced, and was rebuilt through an image for each particle.
 * - The instanced path ignored that a packer may turn a region on its side, and drew such a frame askew.
 * - More particles than one mesh can number, on the batched path indexed past 16 bits, and the batcher threw.
 * - `start(prewarm)` emitted the prewarm's particles but never moved them on from their source.
 */
@:access(gx.particles.ParticleBatch)
@:access(gx.particles.ParticleEmitter)
@:access(gx.particles._internal.ParticleVariantLayout)
@:access(gx.display.MeshBatch)
class ParticleBatchTest extends Test
{
	public function testDrawsItsColumns():Void
	{
		var batch = new ParticleBatch(page(8, 8), 2);
		Assert.equals(BlendMode.NORMAL, batch.blendMode);
		Assert.equals(0, batch.numParticles);
		place(batch, 0, 10.0, 20.0, 0.0, 2.0, 0.5);
		batch.quads.alpha[0] = 0.5;
		batch.quads.green[0] = 0.25;
		batch.quads.count = 1;
		batch.setParticlesChanged();

		// 8 by 8, twice as wide and half as high, about its middle
		var bounds = batch.getLocalBounds();
		Assert.floatEquals(2.0, bounds.x);
		Assert.floatEquals(18.0, bounds.y);
		Assert.floatEquals(16.0, bounds.width);
		Assert.floatEquals(4.0, bounds.height);

		var vertices = batch.vertexData.rawData;
		Assert.equals(4, batch.numVertices);
		Assert.isTrue(batch.usesCanonicalQuadIndices());
		Assert.floatEquals(2.0, vertices[0]);
		Assert.floatEquals(18.0, vertices[1]);
		Assert.floatEquals(0.25, vertices[5]);
		Assert.floatEquals(0.5, vertices[7]);

		// An instance carries premultiplied colour, and the display list's alpha
		var data = new Float32Array(ParticleBatch.INSTANCE_FLOATS);
		Assert.equals(1, batch.__writeInstanceData(data, 0, new Matrix(1, 0, 0, 1, 100, 0), 0.5));
		Assert.floatEquals(2.0, data[0]);
		Assert.floatEquals(0.5, data[3]);
		Assert.floatEquals(110.0, data[4]);
		Assert.floatEquals(0.25 * 0.25, data[17]);
		Assert.floatEquals(0.25, data[19]);

		batch.quads.count = 0;
		batch.setParticlesChanged();
		Assert.equals(0, batch.numVertices);
	}

	public function testFramesOfOneAtlasPageAreOneTexture():Void
	{
		var sheet = page(64, 64);
		var batch = new ParticleBatch(sheet.subTexture(new Rectangle(0, 0, 8, 8)), 40);
		batch.drawMode = ParticleEmitterDrawMode.BATCHED;
		for (index in 1...40) batch.addTextureVariant(sheet.subTexture(new Rectangle((index % 8) * 8, Std.int(index / 8) * 8, 8, 8)));
		Assert.equals(40, batch.textureVariants.length);
		Assert.equals(1, batch.__getInstancedTextures().length);

		for (index in 0...40)
		{
			place(batch, index, index * 10.0, 0.0);
			batch.quads.frame[index] = index;
		}
		batch.quads.count = 40;
		batch.setParticlesChanged();
		// One mesh, with each particle's own frame
		Assert.equals(0, batch.activePacketCount);
		Assert.equals(160, batch.numVertices);
		Assert.floatEquals(0.0, batch.vertexData.rawData[2]);
		Assert.floatEquals(8 / 64, batch.vertexData.rawData[4 * VertexData.ELEMENTS_PER_VERTEX + 2]);
		var data = new Float32Array(ParticleBatch.INSTANCE_FLOATS * 40);
		Assert.equals(40, batch.__writeInstanceData(data, 0, new Matrix(), 1.0));
		Assert.floatEquals(0.0, data[6]);
		Assert.floatEquals(8 / 64, data[ParticleBatch.INSTANCE_FLOATS + 12]);
		Assert.floatEquals(0.0, data[ParticleBatch.INSTANCE_FLOATS + 6]);

		// A frame on another page is a second texture
		batch.addTextureVariant(page(8, 8));
		Assert.equals(2, batch.__getInstancedTextures().length);
	}

	public function testPagesKeepTheirOrderAndTexture():Void
	{
		var first = page(8, 8), second = page(8, 8);
		var batch = new ParticleBatch(first, 4);
		batch.drawMode = ParticleEmitterDrawMode.BATCHED;
		batch.addTextureVariant(second);
		var frames = [1, 1, 0, 1];
		for (index in 0...4)
		{
			place(batch, index, index * 10.0, 0.0);
			batch.quads.frame[index] = frames[index];
		}
		batch.quads.count = 4;
		batch.setParticlesChanged();
		Assert.equals(3, batch.activePacketCount);
		Assert.equals(first, batch.material.texture);
		Assert.equals(8, batch.packetMeshes[0].numVertices);
		Assert.same([second, first, second], [for (index in 0...3) batch.packetMeshes[index].material.texture]);

		// The batch's own look reaches every packet, and leaves each its texture
		batch.quads.count = 2;
		batch.setParticlesChanged();
		Assert.equals(1, batch.activePacketCount);
		batch.setMaterialChanged();
		batch.syncPacketPresentation();
		Assert.equals(second, batch.packetMeshes[0].material.texture);
	}

	public function testAFrameTurnedOnItsSideIsDrawnUpright():Void
	{
		// 6 wide and 4 high, trimmed from 10 by 10, and packed turned: 4 wide and 6 high on the page
		var upright = new Texture(new TextureData(32, 32, null, false), new Rectangle(8, 2, 6, 4), new Rectangle(-1, -3, 10, 10));
		var turned = new Texture(new TextureData(32, 32, null, false), new Rectangle(8, 2, 4, 6), new Rectangle(-1, -3, 10, 10), true, true);
		for (texture in [upright, turned])
		{
			var batch = new ParticleBatch(texture, 1);
			place(batch, 0, 100.0, 50.0, 0.7, 2.0, 3.0);
			batch.quads.count = 1;
			batch.setParticlesChanged();
			var data = new Float32Array(ParticleBatch.INSTANCE_FLOATS);
			batch.__writeInstanceData(data, 0, new Matrix(), 1.0);

			// Each corner of the mesh is a corner of the instance, with the same place on the page
			for (corner in 0...4)
			{
				var at = corner * VertexData.ELEMENTS_PER_VERTEX;
				var x = batch.vertexData.rawData[at], y = batch.vertexData.rawData[at + 1];
				var across = (batch.vertexData.rawData[at + 2] - data[12]) / data[14], down = (batch.vertexData.rawData[at + 3] - data[13]) / data[15];
				var localX = data[8] + across * data[10], localY = data[9] + down * data[11];
				Assert.floatEquals(x, data[0] * localX + data[2] * localY + data[4], 1e-3);
				Assert.floatEquals(y, data[1] * localX + data[3] * localY + data[5], 1e-3);
			}
			// The left of the art: 1 in from its frame's left, 5 left of the middle
			Assert.floatEquals(100.0 + Math.cos(0.7) * -4.0 * 2.0 - Math.sin(0.7) * -2.0 * 3.0, batch.vertexData.rawData[0], 1e-3);
		}
	}

	public function testMoreParticlesThanAMeshHoldsAreDrawnInParts():Void
	{
		var texture = page(4, 4);
		var batch = new ParticleBatch(texture, 40000);
		batch.drawMode = ParticleEmitterDrawMode.BATCHED;
		for (index in 0...40000) place(batch, index, index, 0.0);
		batch.quads.count = 40000;
		batch.setParticlesChanged();
		Assert.equals(3, batch.activePacketCount);
		Assert.same([65532, 65532, 160000 - 131064], [for (index in 0...3) batch.packetMeshes[index].numVertices]);
		Assert.floatEquals(16383 - 2, batch.packetMeshes[1].vertexData.rawData[0]);
		Assert.equals(texture, batch.packetMeshes[2].material.texture);
		Assert.floatEquals(-2.0, batch.getLocalBounds().x);
		Assert.floatEquals(40003.0, batch.getLocalBounds().width);

		// Few enough again, it is one mesh
		batch.quads.count = 10;
		batch.setParticlesChanged();
		Assert.equals(0, batch.activePacketCount);
		Assert.equals(40, batch.numVertices);
		Assert.isTrue(batch.usesCanonicalQuadIndices());
	}

	public function testBoundsHoldTurnedParticles():Void
	{
		var batch = new ParticleBatch(page(10, 4), 1);
		place(batch, 0, 0.0, 0.0, Math.PI * 0.5);
		batch.quads.count = 1;
		batch.setParticlesChanged();
		Assert.floatEquals(4.0, batch.getLocalBounds().width, 1e-5);
		Assert.floatEquals(10.0, batch.getLocalBounds().height, 1e-5);
	}

	public function testAnEmittersDeadLeaveTheRestWhole():Void
	{
		var emitter = new ParticleEmitter(page(8, 8), 60);
		emitter.gravityX = emitter.gravityY = 0.0;
		emitter.speedMin = 10.0;
		emitter.speedMax = 100.0;
		emitter.lifeMin = 0.1;
		emitter.lifeMax = 1.0;
		emitter.spinMin = emitter.spinMax = 0.0;
		emitter.alignToVelocity = true;
		for (_ in 0...60) emitter.emitConfiguredParticle();
		// Each particle's alpha at birth, kept to tell it by
		for (index in 0...60) emitter.bornAlpha[index] = emitter.maxLife[index];
		var left = 60;
		for (_ in 0...70)
		{
			emitter.advanceTime(1 / 60);
			Assert.isTrue(emitter.numParticles <= left);
			left = emitter.numParticles;
			for (index in 0...left)
			{
				var age = emitter.maxLife[index] - emitter.life[index];
				Assert.equals(emitter.maxLife[index], emitter.bornAlpha[index]);
				Assert.floatEquals(emitter.velocityX[index] * age, emitter.quads.x[index], 1e-6);
				Assert.floatEquals(emitter.velocityY[index] * age, emitter.quads.y[index], 1e-6);
				Assert.floatEquals(Math.atan2(emitter.velocityY[index], emitter.velocityX[index]), emitter.quads.rotation[index]);
			}
		}
		Assert.equals(0, emitter.numParticles);
	}

	public function testPrewarmingLooksAlreadyRunning():Void
	{
		var emitter = new ParticleEmitter(page(8, 8), 200);
		emitter.emissionRate = 60.0;
		emitter.gravityX = emitter.gravityY = 0.0;
		emitter.speedMin = emitter.speedMax = 100.0;
		emitter.angle = 0.0;
		emitter.spread = 0.0;
		emitter.lifeMin = emitter.lifeMax = 1.0;
		emitter.start(2.0);

		// About a second's worth are alive, spread along their second of travel
		Assert.isTrue(emitter.isEmitting);
		Assert.isTrue(emitter.numParticles > 50 && emitter.numParticles <= 60);
		var nearest = 1000.0, furthest = 0.0;
		for (index in 0...emitter.numParticles)
		{
			var x = emitter.quads.x[index];
			Assert.floatEquals(x, (1.0 - emitter.life[index]) * 100.0, 1e-6);
			nearest = Math.min(nearest, x);
			furthest = Math.max(furthest, x);
		}
		Assert.isTrue(nearest < 10.0);
		Assert.isTrue(furthest > 90.0);
	}

	static function place(batch:ParticleBatch, index:Int, x:Float, y:Float, rotation:Float = 0.0, scaleX:Float = 1.0, scaleY:Float = 1.0):Void
	{
		batch.quads.x[index] = x;
		batch.quads.y[index] = y;
		batch.quads.rotation[index] = rotation;
		batch.quads.scaleX[index] = scaleX;
		batch.quads.scaleY[index] = scaleY;
	}

	static function page(width:Int, height:Int):Texture
	{
		return new Texture(new TextureData(width, height, null, false));
	}
}
