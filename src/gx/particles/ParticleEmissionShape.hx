package gx.particles;

/**
 * Where in its emission area (`emissionAreaWidth` by `emissionAreaHeight`, about the emitter's origin) a
 * {@link ParticleEmitter} starts its particles.
 */
enum abstract ParticleEmissionShape(Int)
{
	/** Anywhere in the rectangle. */
	var RECTANGLE = 0;

	/** Anywhere in the ellipse the rectangle bounds, evenly over its area. */
	var ELLIPSE = 1;

	/** On that ellipse's edge: a ring around the origin (an aura, a halo, a shockwave). */
	var RING = 2;
}
