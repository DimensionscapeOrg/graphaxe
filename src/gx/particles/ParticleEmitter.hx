package gx.particles;

import gx.motion.IAdvanceable;
import gx.display.BlendMode;
import gx.display.Image;
import gx.display.MeshBatch;
import gx.math.Matrix;
import gx.math.Rectangle;
import gx.particles._internal.Particle;
import gx.particles._internal.ParticleVariantLayout;
import gx.rendering.RenderContext;
import gx.rendering.TextureBatchMode;
import gx.rendering.VertexData;
import gx.textures.Texture;
import gx.textures.TextureArrayFamily;

/**
 * Lightweight particle emitter rendered through a {@link MeshBatch}.
 *
 * A particle can change over its life: its alpha fades from `alphaStart` to `alphaEnd` along `fadeCurve` (after an
 * optional `fadeIn`), its colour turns from the colour it was born with to `endColor` (`colorOverLife`), and its size
 * goes to `scaleEnd` times its size at birth, on top of its own drift (`scaleVelocityMin`, `scaleVelocityMax`). The
 * defaults are the emitter's older behaviour: a fade to nothing on the square of the life left, one colour, the size
 * drifting. Particles start anywhere in a rectangle, a filled ellipse or on an ellipse's edge (`emissionShape`),
 * turned anywhere round unless given a range (`rotationMin`, `rotationMax`), or pointing along their travel
 * (`alignToVelocity`).
 */
class ParticleEmitter extends MeshBatch implements IAdvanceable
{
	@:allow(gx.rendering.BatchProcessor)
	@:allow(gx._internal.lime.rendering.GLRenderContext)
	@:allow(gx._internal.lime.rendering.VulkanRenderContext)
	private static inline var INSTANCE_FLOATS:Int = 20;

	/** Whether emitted particles randomize across the configured texture variants. */
	public var randomizeTextureVariants:Bool = true;
	/** Read-only list of configured texture variants. */
	public var textureVariants(get, never):Array<Texture>;
	/** Starting alpha applied to newly emitted particles. */
	public var alphaStart:Float = 1.0;
	/** The alpha a particle has faded to when its life ends. */
	public var alphaEnd:Float = 0.0;
	/**
	 * How the fade runs: the alpha goes from `alphaStart` to `alphaEnd` as the life left (1 to 0) raised to this power.
	 * 2 drops quickly and lingers faint, 1 is even, below 1 holds bright and fades late.
	 */
	public var fadeCurve:Float = 2.0;
	/** The part of a particle's life (0 to 1) over which it fades in from nothing; 0 is born at full alpha. */
	public var fadeIn:Float = 0.0;
	/** Whether particles turn from the colour they're born with to `endColor` over their life (fire cooling, smoke greying). */
	public var colorOverLife:Bool = false;
	/** The colour particles turn to by the end of their life, with `colorOverLife`; fixed for each particle when it's born. */
	public var endColor:Int = 0xFFFFFF;
	/** A particle's size when its life ends, as a multiple of its size at birth (below 1 shrinks, above 1 spreads). */
	public var scaleEnd:Float = 1.0;
	/** The range of each particle's own size drift, per second, picked when it's born. */
	public var scaleVelocityMin:Float = -0.1375;
	public var scaleVelocityMax:Float = 0.4125;
	/** Where in the emission area particles start: anywhere in the rectangle, in the ellipse it bounds, or on that ellipse's edge. */
	public var emissionShape:ParticleEmissionShape = ParticleEmissionShape.RECTANGLE;
	/** Selects whether the emitter uses instanced or ordinary mesh batching. */
	public var drawMode(get, set):ParticleEmitterDrawMode;
	/** Emitter direction in radians. */
	public var angle:Float = -Math.PI * 0.5;
	/** Per-second drag factor applied to velocity. */
	public var drag:Float = 0.0;
	/** Height of the emission area (its ellipse's height for `ELLIPSE` and `RING`). */
	public var emissionAreaHeight:Float = 0.0;
	/** Width of the emission area (its ellipse's width for `ELLIPSE` and `RING`). */
	public var emissionAreaWidth:Float = 0.0;
	/**
	 * Whether particles point along their travel (raindrops, sparks, arrows) instead of starting between `rotationMin`
	 * and `rotationMax` and spinning. They turn as gravity bends their path, and one that stops keeps its angle.
	 */
	public var alignToVelocity:Bool = false;
	/** With `alignToVelocity`, the way the texture is drawn pointing, in radians: 0 is right, `Math.PI * 0.5` down. */
	public var textureAngle:Float = 0.0;
	/** Continuous emission rate in particles per second. */
	public var emissionRate:Float = 0.0;
	/** Emitter origin X coordinate. */
	public var emitterX:Float = 0.0;
	/** Emitter origin Y coordinate. */
	public var emitterY:Float = 0.0;
	/** Default particle color. */
	public var emitColor:Int = 0xFFFFFF;
	/** Gravity X acceleration. */
	public var gravityX:Float = 0.0;
	/** Gravity Y acceleration. */
	public var gravityY:Float = 24.0;
	/** Whether the system is currently emitting continuously. */
	public var isEmitting(default, null):Bool = false;
	/** Maximum particle lifetime in seconds. */
	public var lifeMax:Float = 0.8;
	/** Minimum particle lifetime in seconds. */
	public var lifeMin:Float = 0.3;
	/** Maximum live particles supported by the system. */
	public var maxParticles(default, null):Int;
	/** Maximum initial particle scale. */
	public var scaleMax:Float = 0.42;
	/** Minimum initial particle scale. */
	public var scaleMin:Float = 0.12;
	/** Maximum initial particle rotation, in radians. */
	public var rotationMax:Float = Math.PI * 2.0;
	/** Minimum initial particle rotation, in radians. */
	public var rotationMin:Float = 0.0;
	/** Maximum initial particle speed. */
	public var speedMax:Float = 70.0;
	/** Minimum initial particle speed. */
	public var speedMin:Float = 20.0;
	/** Maximum angular velocity. */
	public var spinMax:Float = 3.0;
	/** Minimum angular velocity. */
	public var spinMin:Float = -3.0;
	/** Angular spread around the emitter direction. */
	public var spread:Float = Math.PI * 0.35;

	private var emissionAccumulator:Float = 0.0;
	private var _drawMode:ParticleEmitterDrawMode = ParticleEmitterDrawMode.AUTO;
	private var geometryDirty:Bool = false;
	private var helperImage:Image;
	private var nextTextureVariantIndex:Int = 0;
	private var particleCount:Int = 0;
	private var preparedParticleIndexCount:Int = 0;
	private var particles:Array<Particle>;
	private var textureVariantList:Array<Texture>;
	private var texturePivotX:Float;
	private var texturePivotY:Float;
	private var variantArrayCompatible:Bool = false;
	private var variantArrayFamily:TextureArrayFamily;
	private var variantLayouts:Array<ParticleVariantLayout>;

	/**
	 * Creates a new particle emitter.
	 *
	 * @param texture Primary particle texture.
	 * @param maxParticles Maximum number of live particles.
	 */
	public function new(texture:Texture, maxParticles:Int = 256)
	{
		super();
		this.maxParticles = maxParticles > 0 ? maxParticles : 256;
		particles = [];
		particles.resize(this.maxParticles);
		for (index in 0...this.maxParticles)
		{
			particles[index] = new Particle();
		}
		helperImage = new Image(texture);
		textureVariantList = [texture];
		variantLayouts = [];
		texturePivotX = texture.frameWidth * 0.5;
		texturePivotY = texture.frameHeight * 0.5;
		interactive = false;
		blendMode = BlendMode.ADD;
		material.texture = texture;
		rebuildVariantLayouts();
	}

	/** @inheritDoc */
	public override function dispose():Void
	{
		if (helperImage != null)
		{
			helperImage.dispose();
			helperImage = null;
		}
		super.dispose();
	}

	/** @inheritDoc */
	public function advanceTime(time:Float):Void
	{
		if (time <= 0.0)
		{
			return;
		}

		if (isEmitting && emissionRate > 0.0 && particleCount < maxParticles)
		{
			emissionAccumulator += time * emissionRate;
			while (emissionAccumulator >= 1.0 && particleCount < maxParticles)
			{
				emitConfiguredParticle();
				emissionAccumulator -= 1.0;
			}
		}

		var changed = false;
		var index = particleCount - 1;
		while (index >= 0)
		{
			var particle = particles[index];
			particle.life -= time;

			if (particle.life <= 0.0)
			{
				var lastIndex = particleCount - 1;
				if (index != lastIndex)
				{
					var swap = particles[lastIndex];
					particles[lastIndex] = particle;
					particles[index] = swap;
				}
				particleCount--;
				changed = true;
			}
			else
			{
				particle.vx += gravityX * time;
				particle.vy += gravityY * time;
				if (drag != 0.0)
				{
					var dragFactor = Math.max(0.0, 1.0 - drag * time);
					particle.vx *= dragFactor;
					particle.vy *= dragFactor;
				}

				particle.x += particle.vx * time;
				particle.y += particle.vy * time;
				if (!alignToVelocity) particle.rotation += particle.spin * time;
				else if (particle.vx != 0.0 || particle.vy != 0.0) particle.rotation = Math.atan2(particle.vy, particle.vx) - textureAngle;
				particle.scale += particle.scaleVelocity * time;
				if (particle.scale < 0.01) particle.scale = 0.01;
				changed = true;
			}

			index--;
		}

		if (changed)
		{
			refreshGeometry();
		}
	}

	/** Removes all live particles immediately. */
	public function clearParticles():Void
	{
		if (particleCount == 0)
		{
			if (vertexData.numVertices > 0)
			{
				if (shouldUseInstancedPathForCurrentRuntime()) markGeometryDirty();
				else clear();
			}
			return;
		}

		particleCount = 0;
		emissionAccumulator = 0.0;
		if (shouldUseInstancedPathForCurrentRuntime()) markGeometryDirty();
		else clear();
	}

	/**
	 * Starts continuous emission.
	 *
	 * @param prewarmSeconds Optional amount of simulated time to prewarm immediately.
	 */
	public function start(prewarmSeconds:Float = 0.0):Void
	{
		isEmitting = true;
		if (prewarmSeconds > 0.0 && emissionRate > 0.0)
		{
			emissionAccumulator += prewarmSeconds * emissionRate;
			while (emissionAccumulator >= 1.0 && particleCount < maxParticles)
			{
				emitConfiguredParticle();
				emissionAccumulator -= 1.0;
			}
			refreshGeometry();
		}
	}

	/**
	 * Stops continuous emission.
	 *
	 * @param clearExistingParticles When `true`, also removes currently active particles.
	 */
	public function stop(clearExistingParticles:Bool = false):Void
	{
		isEmitting = false;
		emissionAccumulator = 0.0;
		if (clearExistingParticles) clearParticles();
	}

	/** Adds another texture variant for emitted particles. */
	public function addTextureVariant(texture:Texture):Void
	{
		if (texture == null) return;
		textureVariantList.push(texture);
		rebuildVariantLayouts();
		if (particleCount > 0) refreshGeometry();
	}

	/** Clears all extra texture variants, keeping the primary texture. */
	public function clearTextureVariants():Void
	{
		var primary = textureVariantList.length > 0 ? textureVariantList[0] : material.texture;
		textureVariantList.resize(0);
		nextTextureVariantIndex = 0;
		if (primary == null) return;
		// Through the texture setter: a variant rebuild can leave the material with no texture or another variant's,
		// and the helper image with another variant's size and pivot.
		this.texture = primary;
	}

	/** Replaces the full texture variant list. */
	public function setTextureVariants(textures:Array<Texture>):Void
	{
		textureVariantList.resize(0);
		if (textures != null)
		{
			for (texture in textures)
			{
				if (texture != null) textureVariantList.push(texture);
			}
		}

		if (textureVariantList.length == 0 && material.texture != null)
		{
			textureVariantList.push(material.texture);
		}
		if (textureVariantList.length == 0)
		{
			return;
		}

		nextTextureVariantIndex = 0;
		this.texture = textureVariantList[0];
	}

	/**
	 * Emits a one-shot radial burst of particles.
	 */
	public function emitBurst(x:Float, y:Float, count:Int, color:Int = 0xFFFFFF, speedMin:Float = 20.0, speedMax:Float = 70.0, lifeMin:Float = 0.3,
			lifeMax:Float = 0.8, scaleMin:Float = 0.12, scaleMax:Float = 0.42, alpha:Float = 1.0):Void
	{
		if (count <= 0 || particleCount >= maxParticles)
		{
			return;
		}

		var available = maxParticles - particleCount;
		if (count > available) count = available;

		for (index in 0...count)
		{
			var angle = (Math.PI * 2.0 / count) * index + (Math.random() - 0.5) * 0.35;
			emitParticle(x, y, angle, color, speedMin, speedMax, lifeMin, lifeMax, scaleMin, scaleMax, alpha, -6.0, 6.0);
		}

		refreshGeometry();
	}

	private inline function lerp(min:Float, max:Float, ratio:Float):Float
	{
		return min + (max - min) * ratio;
	}

	/** `particle`'s alpha now: its fade (`alphaEnd`, `fadeCurve`) and any fade-in. */
	private inline function alphaOf(particle:Particle):Float
	{
		var left = particle.life / particle.maxLife;
		var along = fadeCurve == 2.0 ? left * left : (fadeCurve == 1.0 ? left : Math.pow(left, fadeCurve));
		var alpha = alphaEnd + (particle.alpha - alphaEnd) * along;
		if (fadeIn > 0.0 && 1.0 - left < fadeIn) alpha *= (1.0 - left) / fadeIn;
		return alpha;
	}

	/** `particle`'s colour now: the colour it was born with, turning to its end colour as it ages. */
	private inline function colorOf(particle:Particle):Int
	{
		var from = particle.color, to = particle.endColor;
		if (from == to) return from;
		var age = 1.0 - particle.life / particle.maxLife;
		var r = Std.int(((from >> 16) & 0xFF) + ((((to >> 16) & 0xFF) - ((from >> 16) & 0xFF)) * age));
		var g = Std.int(((from >> 8) & 0xFF) + ((((to >> 8) & 0xFF) - ((from >> 8) & 0xFF)) * age));
		var b = Std.int((from & 0xFF) + (((to & 0xFF) - (from & 0xFF)) * age));
		return (r << 16) | (g << 8) | b;
	}

	/** `particle`'s size now: its own (with its drift), going to `scaleEnd` times that by the end of its life. */
	private inline function scaleOf(particle:Particle):Float
	{
		return scaleEnd == 1.0 ? particle.scale : particle.scale * (1.0 + (scaleEnd - 1.0) * (1.0 - particle.life / particle.maxLife));
	}

	private inline function emitConfiguredParticle():Void
	{
		var localX:Float, localY:Float;
		if (emissionShape == ParticleEmissionShape.RECTANGLE)
		{
			localX = emitterX + (Math.random() - 0.5) * emissionAreaWidth;
			localY = emitterY + (Math.random() - 0.5) * emissionAreaHeight;
		}
		else
		{
			// Even over the ellipse's area (the square root), or on its edge
			var around = Math.random() * Math.PI * 2.0;
			var out = emissionShape == ParticleEmissionShape.RING ? 0.5 : Math.sqrt(Math.random()) * 0.5;
			localX = emitterX + Math.cos(around) * out * emissionAreaWidth;
			localY = emitterY + Math.sin(around) * out * emissionAreaHeight;
		}
		var emissionAngle = angle + (Math.random() - 0.5) * spread;
		emitParticle(localX, localY, emissionAngle, emitColor, speedMin, speedMax, lifeMin, lifeMax, scaleMin, scaleMax, alphaStart, spinMin, spinMax);
	}

	private inline function emitParticle(x:Float, y:Float, angle:Float, color:Int, speedMin:Float, speedMax:Float, lifeMin:Float, lifeMax:Float, scaleMin:Float,
			scaleMax:Float, alpha:Float, spinMin:Float, spinMax:Float):Void
	{
		if (particleCount >= maxParticles) return;

		var speed = lerp(speedMin, speedMax, Math.random());
		var life = lerp(lifeMin, lifeMax, Math.random());
		var scale = lerp(scaleMin, scaleMax, Math.random());
		var scaleVelocity = lerp(scaleVelocityMin, scaleVelocityMax, Math.random());
		var vx = Math.cos(angle) * speed;
		var vy = Math.sin(angle) * speed;
		// One born still points the way it was sent
		var rotation = alignToVelocity ? (speed != 0.0 ? Math.atan2(vy, vx) : angle) - textureAngle : lerp(rotationMin, rotationMax, Math.random());
		var spin = lerp(spinMin, spinMax, Math.random());
		var particle = particles[particleCount];
		particle.setTo(x, y, vx, vy, life, scale, scaleVelocity, rotation, spin, color,
			colorOverLife ? endColor : color, alpha, resolveTextureVariantIndex());
		particleCount++;
	}

	private function rebuildBatch():Void
	{
		if (particleCount == 0)
		{
			clear();
			geometryDirty = false;
			return;
		}

		if (textureVariantList.length > 1)
		{
			rebuildVariantBatch();
			geometryDirty = false;
			return;
		}

		var template = helperImage.vertexData.rawData;
		var targetVertices = vertexData;
		var rawVertices = ensureParticleVertexCapacity(particleCount);
		ensureParticleIndexCapacity(particleCount);

		for (particleIndex in 0...particleCount)
		{
			var particle = particles[particleIndex];
			var drawAlpha = alphaOf(particle);
			var color = colorOf(particle);
			// Straight colour, as on the variant path: the material premultiplies vertex colour when the batch is
			// built. (The instanced path writes straight to the GPU, so it premultiplies itself.)
			var red = ((color >> 16) & 0xFF) / 255.0;
			var green = ((color >> 8) & 0xFF) / 255.0;
			var blue = (color & 0xFF) / 255.0;
			var drawScale = scaleOf(particle);
			var cos = Math.cos(particle.rotation) * drawScale;
			var sin = Math.sin(particle.rotation) * drawScale;
			var a = cos;
			var b = sin;
			var c = -sin;
			var d = cos;
			var tx = particle.x - texturePivotX * a - texturePivotY * c;
			var ty = particle.y - texturePivotX * b - texturePivotY * d;
			var vertexOffset = particleIndex * 4 * VertexData.ELEMENTS_PER_VERTEX;

			writeParticleVertex(rawVertices, vertexOffset, template, 0, a, b, c, d, tx, ty, red, green, blue, drawAlpha);
			writeParticleVertex(rawVertices, vertexOffset + VertexData.ELEMENTS_PER_VERTEX, template, VertexData.ELEMENTS_PER_VERTEX, a, b, c, d, tx, ty, red, green,
				blue, drawAlpha);
			writeParticleVertex(rawVertices, vertexOffset + VertexData.ELEMENTS_PER_VERTEX * 2, template, VertexData.ELEMENTS_PER_VERTEX * 2, a, b, c, d, tx, ty, red,
				green, blue, drawAlpha);
			writeParticleVertex(rawVertices, vertexOffset + VertexData.ELEMENTS_PER_VERTEX * 3, template, VertexData.ELEMENTS_PER_VERTEX * 3, a, b, c, d, tx, ty, red,
				green, blue, drawAlpha);
		}

		targetVertices.setNumVertices(particleCount * 4);
		setVertexDataChanged();
		geometryDirty = false;
	}

	private function rebuildVariantBatch():Void
	{
		clear();
		syncHelperMaterial();
		// The first addMeshAt after clear() adopts the mesh's blend mode; give the helper the emitter's own.
		helperImage.blendMode = blendMode;

		for (particleIndex in 0...particleCount)
		{
			var particle = particles[particleIndex];
			var drawAlpha = alphaOf(particle);
			var texture = getTextureVariant(particle.textureIndex);
			if (texture == null) continue;

			helperImage.texture = texture;
			texturePivotX = texture.frameWidth * 0.5;
			texturePivotY = texture.frameHeight * 0.5;
			helperImage.pivotX = texturePivotX;
			helperImage.pivotY = texturePivotY;
			helperImage.x = particle.x;
			helperImage.y = particle.y;
			helperImage.rotation = particle.rotation;
			var drawScale = scaleOf(particle);
			helperImage.scaleX = drawScale;
			helperImage.scaleY = drawScale;
			helperImage.color = colorOf(particle);
			helperImage.alpha = 1.0;
			addMeshAt(helperImage, -1, -1, null, drawAlpha);
		}

		geometryDirty = false;
	}

	private function ensureParticleVertexCapacity(particleCount:Int):lime.utils.Float32Array
	{
		var requiredVertices = particleCount * 4;
		if (vertexData.numVertices != requiredVertices)
		{
			vertexData.setNumVertices(requiredVertices);
		}

		return vertexData.rawData;
	}

	private function ensureParticleIndexCapacity(particleCount:Int):lime.utils.UInt16Array
	{
		var requiredIndices = particleCount * 6;
		if (indexData.numIndices != requiredIndices)
		{
			indexData.setNumIndices(requiredIndices);
		}

		if (preparedParticleIndexCount < particleCount)
		{
			var rawIndices = indexData.rawData;
			var vertexID = preparedParticleIndexCount * 4;
			var indexOffset = preparedParticleIndexCount * 6;
			for (_ in preparedParticleIndexCount...particleCount)
			{
				rawIndices[indexOffset] = vertexID;
				rawIndices[indexOffset + 1] = vertexID + 1;
				rawIndices[indexOffset + 2] = vertexID + 2;
				rawIndices[indexOffset + 3] = vertexID;
				rawIndices[indexOffset + 4] = vertexID + 2;
				rawIndices[indexOffset + 5] = vertexID + 3;
				vertexID += 4;
				indexOffset += 6;
			}
			preparedParticleIndexCount = particleCount;
		}

		return indexData.rawData;
	}

	private inline function writeParticleVertex(target:lime.utils.Float32Array, targetOffset:Int, template:lime.utils.Float32Array, templateOffset:Int, a:Float, b:Float,
			c:Float, d:Float, tx:Float, ty:Float, red:Float, green:Float, blue:Float, alpha:Float):Void
	{
		var localX = template[templateOffset];
		var localY = template[templateOffset + 1];

		target[targetOffset] = a * localX + c * localY + tx;
		target[targetOffset + 1] = b * localX + d * localY + ty;
		target[targetOffset + 2] = template[templateOffset + 2];
		target[targetOffset + 3] = template[templateOffset + 3];
		target[targetOffset + 4] = red;
		target[targetOffset + 5] = green;
		target[targetOffset + 6] = blue;
		target[targetOffset + 7] = alpha;
	}

	private inline function getTextureVariant(index:Int):Texture
	{
		if (textureVariantList.length == 0) return material.texture;
		if (index < 0 || index >= textureVariantList.length) return textureVariantList[0];
		return textureVariantList[index];
	}

	private inline function getVariantLayout(index:Int):ParticleVariantLayout
	{
		if (variantLayouts.length == 0) return null;
		if (index < 0 || index >= variantLayouts.length) return variantLayouts[0];
		return variantLayouts[index];
	}

	private inline function resolveTextureVariantIndex():Int
	{
		if (textureVariantList.length <= 1) return 0;
		if (randomizeTextureVariants) return Std.random(textureVariantList.length);

		var index = nextTextureVariantIndex;
		nextTextureVariantIndex = (nextTextureVariantIndex + 1) % textureVariantList.length;
		return index;
	}

	private function syncHelperMaterial():Void
	{
		if (material == null) return;
		if (helperImage.material == null || !helperImage.material.hasSameMaterialType(material))
		{
			helperImage.material = material.clone();
		}
		else
		{
			helperImage.material.copyFrom(material);
		}
	}

	private function get_textureVariants():Array<Texture>
	{
		return textureVariantList;
	}

	private inline function get_drawMode():ParticleEmitterDrawMode
	{
		return _drawMode;
	}

	private function set_drawMode(value:ParticleEmitterDrawMode):ParticleEmitterDrawMode
	{
		var resolved = ParticleEmitterDrawMode.normalize(value);
		if (_drawMode == resolved) return resolved;
		_drawMode = resolved;
		if (particleCount > 0) refreshGeometry();
		return resolved;
	}

	override private function set_texture(value:Texture):Texture
	{
		var result = super.set_texture(value);
		if (textureVariantList.length == 0) textureVariantList.push(value);
		else textureVariantList[0] = value;
		helperImage.texture = value;
		texturePivotX = value.frameWidth * 0.5;
		texturePivotY = value.frameHeight * 0.5;
		rebuildVariantLayouts();
		if (particleCount > 0) refreshGeometry();
		return result;
	}

	private inline function refreshGeometry():Void
	{
		if (shouldUseInstancedPathForCurrentRuntime()) markGeometryDirty();
		else rebuildBatch();
	}

	private inline function shouldUseInstancedPathForCurrentRuntime():Bool
	{
		var resolvedDrawMode = ParticleEmitterDrawMode.normalize(_drawMode);
		if (resolvedDrawMode == ParticleEmitterDrawMode.BATCHED) return false;

		var activeRuntime = runtime;
		if (activeRuntime == null || !activeRuntime.supportsParticleInstancing()) return false;
		if (material == null || !material.supportsSingleFastPath()) return false;
		if (textureVariantList.length <= 1) return true;
		if (variantArrayCompatible && activeRuntime.supportsTextureArrays()) return true;
		return textureVariantList.length <= activeRuntime.getMaxBatchTextureSlots();
	}

	private inline function resolveInstancedBatchMode(context:RenderContext):Null<TextureBatchMode>
	{
		var resolvedDrawMode = ParticleEmitterDrawMode.normalize(_drawMode);
		if (resolvedDrawMode == ParticleEmitterDrawMode.BATCHED) return null;
		if (context == null || !context.supportsParticleInstancing()) return null;
		if (material == null || !material.supportsSingleFastPath()) return null;
		if (textureVariantList.length <= 1) return TextureBatchMode.SINGLE;
		if (variantArrayCompatible && context.supportsTextureArrays()) return TextureBatchMode.TEXTURE_ARRAY;
		return textureVariantList.length <= context.getMaxBatchTextureSlots() ? TextureBatchMode.MULTI_SAMPLER : null;
	}

	private inline function markGeometryDirty():Void
	{
		geometryDirty = true;
		setVertexDataChanged();
	}

	private function rebuildVariantLayouts():Void
	{
		variantLayouts.resize(0);
		variantArrayCompatible = textureVariantList.length <= 1;
		variantArrayFamily = null;

		for (texture in textureVariantList)
		{
			var layout = new ParticleVariantLayout(texture);
			variantLayouts.push(layout);

			var family = texture.data != null ? texture.data.arrayFamily : null;
			if (variantArrayFamily == null && family != null)
			{
				variantArrayFamily = family;
			}

			if (textureVariantList.length > 1)
			{
				if (family == null || layout.arrayLayer < 0 || variantArrayFamily != family)
				{
					variantArrayCompatible = false;
				}
			}
		}

		if (textureVariantList.length > 1 && !variantArrayCompatible)
		{
			variantArrayFamily = null;
		}
	}

	@:allow(gx.rendering.BatchProcessor)
	private inline function __getActiveParticleCount():Int
	{
		return particleCount;
	}

	@:allow(gx.rendering.BatchProcessor)
	private inline function __getInstancedPrimaryTexture():Texture
	{
		return getTextureVariant(0);
	}

	@:allow(gx.rendering.BatchProcessor)
	private inline function __getInstancedTextures():Array<Texture>
	{
		return textureVariantList;
	}

	@:allow(gx.rendering.BatchProcessor)
	private inline function __getInstancedArrayFamily():TextureArrayFamily
	{
		return textureVariantList.length > 1 ? variantArrayFamily : (__getInstancedPrimaryTexture() != null && __getInstancedPrimaryTexture().data != null
			? __getInstancedPrimaryTexture().data.arrayFamily
			: null);
	}

	@:allow(gx.rendering.BatchProcessor)
	private inline function __getInstancedPrimaryArrayLayer():Int
	{
		var texture = __getInstancedPrimaryTexture();
		return texture != null && texture.data != null ? texture.data.arrayFamilyLayer : -1;
	}

	@:allow(gx.rendering.BatchProcessor)
	private function __getInstancedBatchMode(context:RenderContext):Null<TextureBatchMode>
	{
		return resolveInstancedBatchMode(context);
	}

	@:allow(gx.rendering.BatchProcessor)
	private inline function __usesInstancedDrawPath(context:RenderContext):Bool
	{
		return resolveInstancedBatchMode(context) != null;
	}

	@:allow(gx.rendering.BatchProcessor)
	private function __ensureCpuGeometry():Void
	{
		if (geometryDirty) rebuildBatch();
	}

	/**
	 * The instanced path only marks the CPU geometry stale, but bounds (used by filters, clipping and hit tests) are
	 * measured from it.
	 */
	override private function getMeshBounds():Rectangle
	{
		__ensureCpuGeometry();
		return super.getMeshBounds();
	}

	/** A non-batchable emitter is drawn from its CPU geometry as is. */
	override private function __prepareStandaloneDraw():Void
	{
		__ensureCpuGeometry();
	}

	@:allow(gx.rendering.BatchProcessor)
	private function __writeInstanceData(target:lime.utils.Float32Array, startInstance:Int, transform:Matrix, alpha:Float, selectorOffset:Int = 0):Int
	{
		if (target == null || particleCount == 0 || transform == null) return 0;

		var targetOffset = startInstance * INSTANCE_FLOATS;
		var parentA = transform.a;
		var parentB = transform.b;
		var parentC = transform.c;
		var parentD = transform.d;
		var parentTx = transform.tx;
		var parentTy = transform.ty;
		var parentAlpha = alpha < 0.0 ? 0.0 : (alpha > 1.0 ? 1.0 : alpha);
		var premultiplyVertexColor = material != null && material.usesPremultipliedVertexColor();
		var written = 0;

		for (particleIndex in 0...particleCount)
		{
			var particle = particles[particleIndex];
			var layout = getVariantLayout(particle.textureIndex);
			if (layout == null) continue;

			var drawAlpha = alphaOf(particle) * parentAlpha;
			var drawScale = scaleOf(particle);
			var cos = Math.cos(particle.rotation) * drawScale;
			var sin = Math.sin(particle.rotation) * drawScale;
			var localA = cos;
			var localB = sin;
			var localC = -sin;
			var localD = cos;
			var worldA = parentA * localA + parentC * localB;
			var worldB = parentB * localA + parentD * localB;
			var worldC = parentA * localC + parentC * localD;
			var worldD = parentB * localC + parentD * localD;
			var worldTx = parentA * particle.x + parentC * particle.y + parentTx;
			var worldTy = parentB * particle.x + parentD * particle.y + parentTy;
			var color = colorOf(particle);
			var red = ((color >> 16) & 0xFF) / 255.0;
			var green = ((color >> 8) & 0xFF) / 255.0;
			var blue = (color & 0xFF) / 255.0;
			if (premultiplyVertexColor)
			{
				red *= drawAlpha;
				green *= drawAlpha;
				blue *= drawAlpha;
			}

			target[targetOffset] = worldA;
			target[targetOffset + 1] = worldB;
			target[targetOffset + 2] = worldC;
			target[targetOffset + 3] = worldD;
			target[targetOffset + 4] = worldTx;
			target[targetOffset + 5] = worldTy;
			target[targetOffset + 6] = particle.textureIndex + selectorOffset;
			target[targetOffset + 7] = layout.arrayLayer >= 0 ? layout.arrayLayer : 0.0;
			target[targetOffset + 8] = layout.localX;
			target[targetOffset + 9] = layout.localY;
			target[targetOffset + 10] = layout.localWidth;
			target[targetOffset + 11] = layout.localHeight;
			target[targetOffset + 12] = layout.u;
			target[targetOffset + 13] = layout.v;
			target[targetOffset + 14] = layout.du;
			target[targetOffset + 15] = layout.dv;
			target[targetOffset + 16] = red;
			target[targetOffset + 17] = green;
			target[targetOffset + 18] = blue;
			target[targetOffset + 19] = drawAlpha;
			targetOffset += INSTANCE_FLOATS;
			written++;
		}

		return written;
	}
}
