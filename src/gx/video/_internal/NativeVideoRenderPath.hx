package gx.video._internal;

/**
 * Internal presentation path used to render native video frames.
 */
@:dox(hide)
enum abstract NativeVideoRenderPath(String) from String to String
{
	var CPU_UPLOAD = "cpuUpload";
	var GPU_COMPOSITE = "gpuComposite";
	var DIRECT_YUV = "directYuv";
	var NATIVE_RGBA_TEXTURE = "nativeRgbaTexture";

	public inline function getFrameMode():NativeVideoFrameMode
	{
		return switch (this)
		{
			case CPU_UPLOAD: NativeVideoFrameMode.CPU_UPLOAD;
			case NATIVE_RGBA_TEXTURE: NativeVideoFrameMode.NATIVE_RGBA_TEXTURE;
			default: NativeVideoFrameMode.GPU_SURFACE;
		};
	}

	public inline function usesOutputSurface():Bool
	{
		return this == CPU_UPLOAD || this == GPU_COMPOSITE;
	}

	public inline function isGpuPath():Bool
	{
		return this != CPU_UPLOAD;
	}
}
