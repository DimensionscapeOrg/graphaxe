package gx.textures;

/**
 * Upload strategy used when a dynamic texture atlas builds or updates its pages.
 */
enum DynamicTextureAtlasBuildMode
{
	/** Choose the conservative production path. `AUTO` currently resolves to CPU-backed atlas pages. */
	AUTO;
	/** Rasterize and upload atlas pages through CPU-backed bitmap data. */
	CPU;
	/** Experimental: compose atlas pages directly on the GPU through direct texture writes. */
	GPU;
}
