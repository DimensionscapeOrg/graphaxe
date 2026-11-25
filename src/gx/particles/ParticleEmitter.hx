package gx.particles;

import gx.motion.IAdvanceable;
import gx.display.BlendMode;
import gx.textures.Texture;
import haxe.ds.Vector;

/**
 * Lightweight particle emitter: a {@link ParticleBatch} that moves its own particles.
 *
 * A particle can change over its life: its alpha fades from `alphaStart` to `alphaEnd` along `fadeCurve` (after an
 * optional `fadeIn`), its colour turns from the colour it was born with to `endColor` (`colorOverLife`), and its size
 * goes to `scaleEnd` times its size at birth, on top of its own drift (`scaleVelocityMin`, `scaleVelocityMax`). The
 * defaults are the emitter's older behaviour: a fade to nothing on the square of the life left, one colour, the size
 * drifting. Particles start anywhere in a rectangle, a filled ellipse or on an ellipse's edge (`emissionShape`),
 * turned anywhere round unless given a range (`rotationMin`, `rotationMax`), or pointing along their travel
 * (`alignToVelocity`).
 */
class ParticleEmitter extends ParticleBatch implements IAdvanceable
{
	/** The longest step of a prewarm, in seconds. */
	private static inline var PREWARM_STEP:Float = 1.0 / 30.0;

	/** Whether emitted particles randomize across the configured texture variants. */
	public var randomizeTextureVariants:Bool = true;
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
	private var nextTextureVariantIndex:Int = 0;

	// Each particle's other numbers, beside its place, rotation and texture in `quads`
	private var velocityX:Vector<Float>;
	private var velocityY:Vector<Float>;
	private var spin:Vector<Float>;
	private var life:Vector<Float>;
	private var maxLife:Vector<Float>;
	private var sizes:Vector<Float>;
	private var scaleVelocity:Vector<Float>;
	private var bornAlpha:Vector<Float>;
	private var bornColor:Vector<Int>;
	/** The colour it turns to by the end of its life (its `bornColor` when it doesn't change). */
	private var lastColor:Vector<Int>;

	/**
	 * Creates a new particle emitter.
	 *
	 * @param texture Primary particle texture.
	 * @param maxParticles Maximum number of live particles.
	 */
	public function new(texture:Texture, maxParticles:Int = 256)
	{
		super(texture, maxParticles);
		velocityX = column();
		velocityY = column();
		spin = column();
		life = column();
		maxLife = column();
		sizes = column();
		scaleVelocity = column();
		bornAlpha = column();
		bornColor = new Vector<Int>(this.maxParticles);
		lastColor = new Vector<Int>(this.maxParticles);
		blendMode = BlendMode.ADD;
	}

	/** @inheritDoc */
	public function advanceTime(time:Float):Void
	{
		if (time > 0.0 && simulate(time)) refreshGeometry();
	}

	/** Emits and moves particles for `time` seconds. Returns whether there were any to move. */
	private function simulate(time:Float):Bool
	{
		if (isEmitting && emissionRate > 0.0 && quads.count < maxParticles)
		{
			emissionAccumulator += time * emissionRate;
			while (emissionAccumulator >= 1.0 && quads.count < maxParticles)
			{
				emitConfiguredParticle();
				emissionAccumulator -= 1.0;
			}
		}

		var changed = quads.count > 0;
		var x = quads.x, y = quads.y, rotation = quads.rotation, velocityX = velocityX, velocityY = velocityY, life = life, sizes = sizes;
		var dragFactor = Math.max(0.0, 1.0 - drag * time);
		var index = quads.count - 1;
		while (index >= 0)
		{
			life[index] -= time;

			if (life[index] <= 0.0)
			{
				removeParticle(index);
			}
			else
			{
				var vx = (velocityX[index] + gravityX * time) * dragFactor;
				var vy = (velocityY[index] + gravityY * time) * dragFactor;
				velocityX[index] = vx;
				velocityY[index] = vy;
				x[index] += vx * time;
				y[index] += vy * time;
				if (!alignToVelocity) rotation[index] += spin[index] * time;
				else if (vx != 0.0 || vy != 0.0) rotation[index] = Math.atan2(vy, vx) - textureAngle;
				var size = sizes[index] + scaleVelocity[index] * time;
				sizes[index] = size < 0.01 ? 0.01 : size;
			}

			index--;
		}

		return changed;
	}

	/** Closes the gap a dead particle leaves with the last live one. */
	private function removeParticle(index:Int):Void
	{
		var last = --quads.count;
		if (index == last) return;
		quads.copy(last, index);
		velocityX[index] = velocityX[last];
		velocityY[index] = velocityY[last];
		spin[index] = spin[last];
		life[index] = life[last];
		maxLife[index] = maxLife[last];
		sizes[index] = sizes[last];
		scaleVelocity[index] = scaleVelocity[last];
		bornAlpha[index] = bornAlpha[last];
		bornColor[index] = bornColor[last];
		lastColor[index] = lastColor[last];
	}

	/** Removes all live particles immediately. */
	public function clearParticles():Void
	{
		if (quads.count == 0)
		{
			if (vertexData.numVertices > 0) clearGeometry();
			return;
		}

		quads.count = 0;
		emissionAccumulator = 0.0;
		clearGeometry();
	}

	/**
	 * Starts continuous emission.
	 *
	 * @param prewarmSeconds Optional amount of time to simulate immediately, so the effect looks as if it had already been running.
	 */
	public function start(prewarmSeconds:Float = 0.0):Void
	{
		isEmitting = true;
		if (prewarmSeconds > 0.0 && emissionRate > 0.0)
		{
			var left = prewarmSeconds;
			while (left > 0.0)
			{
				simulate(left < PREWARM_STEP ? left : PREWARM_STEP);
				left -= PREWARM_STEP;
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

	/** @inheritDoc */
	public override function clearTextureVariants():Void
	{
		nextTextureVariantIndex = 0;
		super.clearTextureVariants();
	}

	/** @inheritDoc */
	public override function setTextureVariants(textures:Array<Texture>):Void
	{
		nextTextureVariantIndex = 0;
		super.setTextureVariants(textures);
	}

	/**
	 * Emits a one-shot radial burst of particles.
	 */
	public function emitBurst(x:Float, y:Float, count:Int, color:Int = 0xFFFFFF, speedMin:Float = 20.0, speedMax:Float = 70.0, lifeMin:Float = 0.3,
			lifeMax:Float = 0.8, scaleMin:Float = 0.12, scaleMax:Float = 0.42, alpha:Float = 1.0):Void
	{
		if (count <= 0 || quads.count >= maxParticles)
		{
			return;
		}

		var available = maxParticles - quads.count;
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

	/** A particle's alpha now: its fade (`alphaEnd`, `fadeCurve`) and any fade-in. */
	private inline function alphaOf(index:Int):Float
	{
		var left = life[index] / maxLife[index];
		var along = fadeCurve == 2.0 ? left * left : (fadeCurve == 1.0 ? left : Math.pow(left, fadeCurve));
		var alpha = alphaEnd + (bornAlpha[index] - alphaEnd) * along;
		if (fadeIn > 0.0 && 1.0 - left < fadeIn) alpha *= (1.0 - left) / fadeIn;
		return alpha;
	}

	/** A particle's colour now: the colour it was born with, turning to its end colour as it ages. */
	private inline function colorOf(index:Int):Int
	{
		var from = bornColor[index], to = lastColor[index];
		if (from == to) return from;
		var age = 1.0 - life[index] / maxLife[index];
		var r = Std.int(((from >> 16) & 0xFF) + ((((to >> 16) & 0xFF) - ((from >> 16) & 0xFF)) * age));
		var g = Std.int(((from >> 8) & 0xFF) + ((((to >> 8) & 0xFF) - ((from >> 8) & 0xFF)) * age));
		var b = Std.int((from & 0xFF) + (((to & 0xFF) - (from & 0xFF)) * age));
		return (r << 16) | (g << 8) | b;
	}

	/** A particle's size now: its own (with its drift), going to `scaleEnd` times that by the end of its life. */
	private inline function scaleOf(index:Int):Float
	{
		return scaleEnd == 1.0 ? sizes[index] : sizes[index] * (1.0 + (scaleEnd - 1.0) * (1.0 - life[index] / maxLife[index]));
	}

	private inline function setColor(index:Int, color:Int):Void
	{
		quads.red[index] = ((color >> 16) & 0xFF) / 255.0;
		quads.green[index] = ((color >> 8) & 0xFF) / 255.0;
		quads.blue[index] = (color & 0xFF) / 255.0;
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
		if (quads.count >= maxParticles) return;

		var index = quads.count++;
		var speed = lerp(speedMin, speedMax, Math.random());
		maxLife[index] = life[index] = lerp(lifeMin, lifeMax, Math.random());
		sizes[index] = lerp(scaleMin, scaleMax, Math.random());
		scaleVelocity[index] = lerp(scaleVelocityMin, scaleVelocityMax, Math.random());
		var vx = Math.cos(angle) * speed;
		var vy = Math.sin(angle) * speed;
		velocityX[index] = vx;
		velocityY[index] = vy;
		quads.x[index] = x;
		quads.y[index] = y;
		// One born still points the way it was sent
		quads.rotation[index] = alignToVelocity ? (speed != 0.0 ? Math.atan2(vy, vx) : angle) - textureAngle : lerp(rotationMin, rotationMax,
			Math.random());
		spin[index] = lerp(spinMin, spinMax, Math.random());
		bornAlpha[index] = alpha;
		bornColor[index] = color;
		lastColor[index] = colorOverLife ? endColor : color;
		setColor(index, color);
		quads.frame[index] = resolveTextureVariantIndex();
	}

	/** A particle's fade, colour and size follow from its age, and are worked out as it is drawn. */
	override private function updateQuads():Void
	{
		var scaleX = quads.scaleX, scaleY = quads.scaleY, alpha = quads.alpha;
		for (index in 0...quads.count)
		{
			var size = scaleOf(index);
			scaleX[index] = size;
			scaleY[index] = size;
			alpha[index] = alphaOf(index);
			if (bornColor[index] != lastColor[index]) setColor(index, colorOf(index));
		}
	}

	private function column():Vector<Float>
	{
		var column = new Vector<Float>(maxParticles);
		for (index in 0...maxParticles) column[index] = 0.0;
		return column;
	}

	private inline function resolveTextureVariantIndex():Int
	{
		if (textureVariantList.length <= 1) return 0;
		if (randomizeTextureVariants) return Std.random(textureVariantList.length);

		var index = nextTextureVariantIndex;
		nextTextureVariantIndex = (nextTextureVariantIndex + 1) % textureVariantList.length;
		return index;
	}
}
