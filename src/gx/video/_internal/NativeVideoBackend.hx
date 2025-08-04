package gx.video._internal;

#if cpp
import cpp.Pointer;
import cpp.UInt8;

@:headerInclude("NativeVideoBackend.h")
@:include("NativeVideoBackend.h")
@:build(gx.video._internal.NativeVideoBuildMacro.build())
@:dox(hide)
extern class NativeVideoBackend
{
	public static inline final SURFACE_KIND_CPU_RGBA:Int = 0;
	public static inline final SURFACE_KIND_GL_YUV_PLANES:Int = 1;
	public static inline final SURFACE_KIND_GL_RGBA_TEXTURE_2D:Int = 2;

	@:native("video_create") public static function videoCreate():Int;
	@:native("video_set_hardware_decoding_enabled") public static function videoSetHardwareDecodingEnabled(handle:Int, enabled:Bool):Void;
	@:native("video_unload") public static function videoUnload(handle:Int):Void;
	@:native("video_load") public static function videoLoad(handle:Int, path:String):Bool;
	@:native("video_update_frame") public static function videoUpdateFrame(handle:Int):Bool;
	@:native("video_update_yuv_frame") public static function videoUpdateYUVFrame(handle:Int, yBuffer:Pointer<UInt8>, yLength:Int, uvBuffer:Pointer<UInt8>,
		uvLength:Int):Bool;
	@:native("video_update_rgba_frame") public static function videoUpdateRGBAFrame(handle:Int, buffer:Pointer<UInt8>, length:Int):Bool;
	@:native("video_update_rgba_texture") public static function videoUpdateRGBATexture(handle:Int):Bool;
	@:native("video_shutdown") public static function videoShutdown(handle:Int):Void;
	@:native("video_get_surface_kind") public static function videoGetSurfaceKind(handle:Int):Int;
	@:native("video_gl_set_texture_id_y") public static function setTextureIdY(handle:Int, textureId:Int):Void;
	@:native("video_gl_set_texture_id_uv") public static function setTextureIdUV(handle:Int, textureId:Int):Void;
	@:native("video_gl_set_texture_id_rgba") public static function setTextureIdRGBA(handle:Int, textureId:Int):Void;
	@:native("video_gl_get_texture_id_y") public static function getTextureIdY(handle:Int):Int;
	@:native("video_gl_get_texture_id_uv") public static function getTextureIdUV(handle:Int):Int;
	@:native("video_gl_get_texture_id_rgba") public static function getTextureIdRGBA(handle:Int):Int;
	@:native("video_get_width") public static function videoGetWidth(handle:Int, path:String):Int;
	@:native("video_get_height") public static function videoGetHeight(handle:Int, path:String):Int;
	@:native("video_get_frame_width") public static function videoGetFrameWidth(handle:Int):Int;
	@:native("video_get_frame_height") public static function videoGetFrameHeight(handle:Int):Int;
	@:native("video_get_frame_rate") public static function videoGetFrameRate(handle:Int):Float;
	@:native("video_get_audio_channel_count") public static function videoGetAudioChannelCount(handle:Int):Int;
	@:native("video_get_audio_samples") public static function videoGetAudioSamples(handle:Int, buffer:Pointer<UInt8>, length:Int):Int;
	@:native("video_get_audio_sample_rate") public static function videoGetAudioSampleRate(handle:Int):Int;
	@:native("video_get_audio_bits_per_sample") public static function videoGetAudioBitsPerSample(handle:Int):Int;
	@:native("video_get_duration") public static function videoGetDuration(handle:Int):Int;
	@:native("video_get_audio_position") public static function videoGetAudioPosition(handle:Int):Int;
	@:native("video_get_video_position") public static function videoGetVideoPosition(handle:Int):Int;
	@:native("video_frames_seek_to") public static function videoFramesSeekTo(handle:Int, time:Int):Void;
}
#elseif hl
import haxe.io.Bytes;

class NativeVideoBackend
{
	public static inline final SURFACE_KIND_CPU_RGBA:Int = 0;
	public static inline final SURFACE_KIND_GL_YUV_PLANES:Int = 1;
	public static inline final SURFACE_KIND_GL_RGBA_TEXTURE_2D:Int = 2;

	@:hlNative("graphaxe_video", "hl_graphaxe_video_create") public static function videoCreate():Int
	{
		return 0;
	}

	@:hlNative("graphaxe_video", "hl_graphaxe_video_set_hardware_decoding_enabled") public static function videoSetHardwareDecodingEnabled(handle:Int, enabled:Bool):Void {}

	@:hlNative("graphaxe_video", "hl_graphaxe_video_unload") public static function videoUnload(handle:Int):Void {}

	@:hlNative("graphaxe_video", "hl_graphaxe_video_load") public static function videoLoad(handle:Int, path:String):Bool
	{
		return false;
	}

	@:hlNative("graphaxe_video", "hl_graphaxe_video_update_frame") public static function videoUpdateFrame(handle:Int):Bool
	{
		return false;
	}

	@:hlNative("graphaxe_video", "hl_graphaxe_video_update_yuv_frame") public static function videoUpdateYUVFrame(handle:Int, yBuffer:Bytes, yLength:Int,
			uvBuffer:Bytes, uvLength:Int):Bool
	{
		return false;
	}

	@:hlNative("graphaxe_video", "hl_graphaxe_video_update_rgba_frame") public static function videoUpdateRGBAFrame(handle:Int, buffer:Bytes, length:Int):Bool
	{
		return false;
	}

	@:hlNative("graphaxe_video", "hl_graphaxe_video_update_rgba_texture") public static function videoUpdateRGBATexture(handle:Int):Bool
	{
		return false;
	}

	@:hlNative("graphaxe_video", "hl_graphaxe_video_shutdown") public static function videoShutdown(handle:Int):Void {}

	@:hlNative("graphaxe_video", "hl_graphaxe_video_get_surface_kind") public static function videoGetSurfaceKind(handle:Int):Int
	{
		return SURFACE_KIND_CPU_RGBA;
	}

	@:hlNative("graphaxe_video", "hl_graphaxe_video_gl_set_texture_id_y") public static function setTextureIdY(handle:Int, textureId:Int):Void {}

	@:hlNative("graphaxe_video", "hl_graphaxe_video_gl_set_texture_id_uv") public static function setTextureIdUV(handle:Int, textureId:Int):Void {}

	@:hlNative("graphaxe_video", "hl_graphaxe_video_gl_set_texture_id_rgba") public static function setTextureIdRGBA(handle:Int, textureId:Int):Void {}

	@:hlNative("graphaxe_video", "hl_graphaxe_video_gl_get_texture_id_y") public static function getTextureIdY(handle:Int):Int
	{
		return 0;
	}

	@:hlNative("graphaxe_video", "hl_graphaxe_video_gl_get_texture_id_uv") public static function getTextureIdUV(handle:Int):Int
	{
		return 0;
	}

	@:hlNative("graphaxe_video", "hl_graphaxe_video_gl_get_texture_id_rgba") public static function getTextureIdRGBA(handle:Int):Int
	{
		return 0;
	}

	@:hlNative("graphaxe_video", "hl_graphaxe_video_get_width") public static function videoGetWidth(handle:Int, path:String):Int
	{
		return -1;
	}

	@:hlNative("graphaxe_video", "hl_graphaxe_video_get_height") public static function videoGetHeight(handle:Int, path:String):Int
	{
		return -1;
	}

	@:hlNative("graphaxe_video", "hl_graphaxe_video_get_frame_width") public static function videoGetFrameWidth(handle:Int):Int
	{
		return 0;
	}

	@:hlNative("graphaxe_video", "hl_graphaxe_video_get_frame_height") public static function videoGetFrameHeight(handle:Int):Int
	{
		return 0;
	}

	@:hlNative("graphaxe_video", "hl_graphaxe_video_get_frame_rate") public static function videoGetFrameRate(handle:Int):Float
	{
		return -1.0;
	}

	@:hlNative("graphaxe_video", "hl_graphaxe_video_get_audio_channel_count") public static function videoGetAudioChannelCount(handle:Int):Int
	{
		return -1;
	}

	@:hlNative("graphaxe_video", "hl_graphaxe_video_get_audio_samples") public static function videoGetAudioSamples(handle:Int, buffer:Bytes, length:Int):Int
	{
		return -1;
	}

	@:hlNative("graphaxe_video", "hl_graphaxe_video_get_audio_sample_rate") public static function videoGetAudioSampleRate(handle:Int):Int
	{
		return -1;
	}

	@:hlNative("graphaxe_video", "hl_graphaxe_video_get_audio_bits_per_sample") public static function videoGetAudioBitsPerSample(handle:Int):Int
	{
		return -1;
	}

	@:hlNative("graphaxe_video", "hl_graphaxe_video_get_duration") public static function videoGetDuration(handle:Int):Int
	{
		return -1;
	}

	@:hlNative("graphaxe_video", "hl_graphaxe_video_get_audio_position") public static function videoGetAudioPosition(handle:Int):Int
	{
		return -1;
	}

	@:hlNative("graphaxe_video", "hl_graphaxe_video_get_video_position") public static function videoGetVideoPosition(handle:Int):Int
	{
		return -1;
	}

	@:hlNative("graphaxe_video", "hl_graphaxe_video_frames_seek_to") public static function videoFramesSeekTo(handle:Int, time:Int):Void {}
}
#else
class NativeVideoBackend
{
	public static inline final SURFACE_KIND_CPU_RGBA:Int = 0;
	public static inline final SURFACE_KIND_GL_YUV_PLANES:Int = 1;
	public static inline final SURFACE_KIND_GL_RGBA_TEXTURE_2D:Int = 2;
}
#end
