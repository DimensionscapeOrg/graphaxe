package gx.rendering;

/**
 * Why a batch was sent to the graphics card, and what came next was drawn on its own: see {@link RenderStats.batchEnds}.
 */
enum abstract BatchEndReason(String) to String
{
	/** What came next is blended differently. Keep what glows together, above or below what doesn't. */
	var BLEND_MODE = "blend_mode";
	/** What came next has another kind of material, such as a shader of its own. */
	var MATERIAL = "material";
	/** Letters or shapes drawn from a distance field, shown at another size than those before. */
	var MATERIAL_SCALE = "material_scale";
	/** One texture is smoothed for one thing and not for the next. */
	var SAMPLING = "sampling";
	/** Only one of the two is told where its picture ends on its page. */
	var SAMPLING_CONTRACT = "sampling_contract";
	/** All the textures that fit in a draw were in use. Put more of the pictures on shared pages. */
	var TEXTURE_SLOT_CAPACITY = "texture_slot_capacity";
	/** The two textures can't share a draw on this device: it takes only one, or one of them is in a texture array. */
	var TEXTURE_UPGRADE_UNAVAILABLE = "texture_upgrade_unavailable";
	/** A texture array met an ordinary texture, or another array. */
	var TEXTURE_ARRAY_FAMILY = "texture_array_family";
	/** The textures can't share a draw for some other reason. */
	var TEXTURE_COMPATIBILITY = "texture_compatibility";
	/** One of the materials never shares a draw with other textures. */
	var AUTOMATIC_BATCHING_UNSUPPORTED = "automatic_batching_unsupported";
	/** The materials ask to be kept apart, by their batch priority. */
	var PRIORITY_SPLIT = "priority_split";
	/** Geometry made for one way of batching textures met another. */
	var BATCH_MODE = "batch_mode";
	/** The batch was full: 65,535 corners, as many as `IndexData.MAX_VERTICES`. */
	var VERTEX_CAPACITY = "vertex_capacity";
	/** Particles came next. */
	var PARTICLE_BATCH = "particle_batch";
	/** Particles were followed by something else. */
	var DRAW_TYPE_CHANGE = "draw_type_change";
	/** Something seen in perspective came next. */
	var PROJECTION = "projection";
	/** A clip rectangle that cuts something started or stopped. */
	var CLIP_RECT = "clip_rect";
	/** A mask started or stopped. */
	var MASK_STATE = "mask_state";
	/** What came next is drawn into a texture first, for its filter. */
	var FILTER_CAPTURE = "filter_capture";
	/** The result of a filter was drawn. */
	var FILTER_PASS = "filter_pass";
	/** A container with `cacheMode` was drawn. */
	var SOURCE_CACHE = "source_cache";
	/** Something blended by a mode that looks at what is behind it was drawn. */
	var COMPOSITE_PASS = "composite_pass";
	/** Something flattened was drawn. */
	var FLATTENED_SNAPSHOT = "flattened_snapshot";
	/** A `RenderView` was drawn. */
	var RENDER_VIEW = "render_view";
	/** A video was drawn. */
	var VIDEO = "video";
	/** Something that keeps its own geometry on the graphics card was drawn: a `MeshBatch` that isn't batchable. */
	var STANDALONE_MESH_BATCH = "standalone_mesh_batch";
	/** A tile map drew itself: a draw for each chunk in view, layer and texture. Its mode is `DIRECT`, or more tiles were in view than one draw holds. */
	var TILE_MAP = "tile_map";
	/** A `Canvas` drew itself again. */
	var CANVAS = "canvas";
	/** Everything drawn into a texture was done. */
	var OFFSCREEN_PASS_END = "offscreen_pass_end";
	/** The frame was done. */
	var FRAME_END = "frame_end";
}
