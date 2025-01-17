package gx.text;

/**
 * Preferred rendering path for embedded fonts.
 */
abstract EmbeddedFontRenderMode(String) from String to String
{
	/** Let Graphaxe choose the best available embedded-font lane automatically. */
	public static inline final AUTO:EmbeddedFontRenderMode = "auto";
	/** Render embedded fonts through runtime alpha glyph atlases. */
	public static inline final RUNTIME_ALPHA:EmbeddedFontRenderMode = "runtimeAlpha";
	/** Render embedded fonts through generated MSDF atlases when available. */
	public static inline final ATLAS_MSDF:EmbeddedFontRenderMode = "atlasMsdf";
}
