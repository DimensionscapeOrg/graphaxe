package gx.video._internal;

/**
 * Internal frame acquisition mode for native video playback.
 */
@:dox(hide)
enum abstract NativeVideoFrameMode(String) from String to String
{
	var GPU_SURFACE = "gpuSurface";
	var CPU_UPLOAD = "cpuUpload";
	var CPU_YUV_UPLOAD = "cpuYuvUpload";
	var NATIVE_RGBA_TEXTURE = "nativeRgbaTexture";

	public inline function usesCpuConversion():Bool
	{
		return this == CPU_UPLOAD;
	}
}
