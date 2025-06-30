package gx.assets;

/**
 * Single compressed-texture variant belonging to a packed texture family.
 */
class PackedTextureVariant
{
	/** Compression family used by the variant. */
	public var family:PackedTextureVariantFamily;
	/** Runtime path to the packed texture payload. */
	public var path:String;

	/**
	 * Creates a texture variant record.
	 *
	 * @param family Compression family for this variant.
	 * @param path Runtime path to the asset payload.
	 */
	public function new(family:PackedTextureVariantFamily, path:String)
	{
		this.family = family;
		this.path = path;
	}
}
