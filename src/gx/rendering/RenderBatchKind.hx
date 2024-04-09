package gx.rendering;

@:dox(hide)
enum abstract RenderBatchKind(String) from String to String
{
	var TEXTURED_QUAD = "texturedQuad";
	var FILTERED_QUAD = "filteredQuad";
	var MESH_BATCH = "meshBatch";
	var STANDALONE_MESH_BATCH = "standaloneMeshBatch";
	var PARTICLE_BATCH = "particleBatch";
	var VIDEO = "video";
	var PROJECTED_VIDEO = "projectedVideo";
	var PASS_TRANSITION = "passTransition";
}
