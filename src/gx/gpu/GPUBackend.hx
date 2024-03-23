package gx.gpu;

/**
 * Rendering backend identifier for a {@link GPUContext}.
 */
enum abstract GPUBackend(String) to String
{
	/** Backend could not be determined. */
	var UNKNOWN = "unknown";
	/** Native OpenGL or OpenGL ES backend. */
	var OPENGL = "opengl";
	/** Native Vulkan backend. */
	var VULKAN = "vulkan";
	/** WebGL backend running in the browser. */
	var WEBGL = "webgl";
}
