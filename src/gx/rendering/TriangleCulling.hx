package gx.rendering;

/**
 * Triangle face-culling mode used by projected or custom-mesh rendering.
 */
enum abstract TriangleCulling(Int) from Int to Int
{
	/** Disable triangle culling. */
	var NONE = 0;
	/** Cull front-facing triangles. */
	var FRONT = 1;
	/** Cull back-facing triangles. */
	var BACK = 2;
	/** Cull all triangles. */
	var BOTH = 3;
	/** Alias for {@link BOTH}. */
	var FRONT_AND_BACK = 3;
}
