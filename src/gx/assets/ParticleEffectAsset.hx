package gx.assets;

import gx.textures.Texture;

/**
 * Fully resolved particle effect companion asset.
 */
class ParticleEffectAsset
{
	/** Particle config XML. */
	public var config(default, null):Xml;
	/** Particle texture used by the effect. */
	public var texture(default, null):Texture;

	/**
	 * Creates a particle effect asset bundle.
	 *
	 * @param config Particle config XML.
	 * @param texture Particle texture.
	 */
	public function new(config:Xml, texture:Texture)
	{
		this.config = config;
		this.texture = texture;
	}
}
