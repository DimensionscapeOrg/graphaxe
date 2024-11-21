package gx.particles;

/**
 * Selects how a {@link ParticleEmitter} submits particles for rendering.
 */
enum abstract ParticleEmitterDrawMode(String) from String to String
{
	/** Choose the most efficient supported path automatically. */
	var AUTO = "auto";

	/** Prefer the specialized instanced particle path when the runtime supports it. */
	var INSTANCED = "instanced";

	/** Force ordinary mesh batching so particles can cross-batch with scene content. */
	var BATCHED = "batched";

	/**
	 * Normalizes invalid values to a supported draw mode.
	 *
	 * @param value Candidate draw mode.
	 * @return A supported draw mode.
	 */
	public static inline function normalize(value:ParticleEmitterDrawMode):ParticleEmitterDrawMode
	{
		return value == INSTANCED || value == BATCHED ? value : AUTO;
	}
}
