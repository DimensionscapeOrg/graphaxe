package gx.textures;

/**
 * Shared semantic change types used by texture-resource change events.
 *
 * `TextureTreeEvent` and `TextureStreamEvent` both use this enum, while each event still carries
 * type-specific context such as pages, resident levels, request counts, or errors.
 */
enum TextureResourceChangeType
{
	/** A page was added to a texture collection. */
	PAGE_ADDED;
	/** Existing page contents changed. */
	PAGE_UPDATED;
	/** A page was removed from a texture collection. */
	PAGE_REMOVED;
	/** A new logical entry was registered and is now addressable. */
	ENTRY_ADDED;
	/** An existing entry was removed and is no longer addressable. */
	ENTRY_REMOVED;
	/**
	 * An existing entry is on another page of the collection now. Its texture is still the same object, and says where it is
	 * (`Texture.placementRevision`): only what was made from its `data`, `region` or UVs has to be made again.
	 */
	ENTRY_MOVED;
	/** Request or prefetch demand changed for an entry. */
	REQUEST_UPDATED;
	/** Loading started for a source level. */
	LOAD_STARTED;
	/** The resolved resident level changed for an entry. */
	RESIDENT_CHANGED;
	/** A resident level was evicted. */
	EVICTED;
	/** Loading failed for an entry. */
	LOAD_FAILED;
	/** The collection cleared some or all of its contents. */
	CLEARED;
}
