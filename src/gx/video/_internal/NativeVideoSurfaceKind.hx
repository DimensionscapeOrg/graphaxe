package gx.video._internal;

/** Presentation resources, independent of decoder implementation. */
@:dox(hide)
enum abstract NativeVideoSurfaceKind(Int) from Int to Int
{
	var CPU_RGBA = 0;
	var YUV_PLANES = 1;
	var GL_RGBA_TEXTURE = 2;
}
