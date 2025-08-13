package gx.video._internal;

/**
 * Internal override for native video render-path selection.
 */
@:dox(hide)
enum abstract NativeVideoRenderPreference(String) from String to String
{
	var AUTO = "auto";
	var FORCE_CPU_UPLOAD = "forceCpuUpload";
	var PREFER_GPU_COMPOSITE = "preferGpuComposite";
	var FORCE_GPU_COMPOSITE = "forceGpuComposite";
	var PREFER_DIRECT_YUV = "preferDirectYuv";
	var FORCE_DIRECT_YUV = "forceDirectYuv";
	var FORCE_NATIVE_RGBA_TEXTURE = "forceNativeRgbaTexture";
}
