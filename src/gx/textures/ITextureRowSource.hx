package gx.textures;

import gx.rendering.TextureUploadSpec;

/** Reload recipe, not texture ownership. Implementations open independent bounded row readers.
 * No full image/payload may be materialized to implement this capability. Assets must remain
 * immutable for the recipe's lifetime; revoke valid before replacing or releasing the source.
 * spec must be stable; valid is an allocation-free metadata query, never IO or decoding.
 */
interface ITextureRowSource {
	var spec(get,never):TextureUploadSpec;
	var valid(get,never):Bool;
	function open():ITextureRowReader;
}
