package gx.ui;

/**
 * Backing texture strategy for theme-generated skins.
 */
enum ThemeTextureMode
{
	/** Pack generated skins into one atlas texture per runtime scale. */
	ATLAS;
	/** Pack generated skins into managed paged atlas pages for multi-texture batching. */
	PAGED_ATLAS;
}
