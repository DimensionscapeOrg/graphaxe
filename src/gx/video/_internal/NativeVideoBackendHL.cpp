#define HL_NAME(n) graphaxe_video_##n
#include <hl.h>
#include "NativeVideoBackend.h"

typedef vstring hl_vstring;

struct hl_graphaxe_video_bytes
{
	hl_type *t;
	int length;
	vbyte *b;
};

#define _TBYTES _OBJ (_I32 _BYTES)

static const char *graphaxe_video_hl_path(hl_vstring *path)
{
	return (path != nullptr) ? hl_to_utf8(path->bytes) : nullptr;
}

HL_PRIM int HL_NAME(hl_graphaxe_video_create)()
{
	return video_create();
}
DEFINE_PRIM(_I32, hl_graphaxe_video_create, _NO_ARG);

HL_PRIM void HL_NAME(hl_graphaxe_video_set_hardware_decoding_enabled)(int handle, bool enabled)
{
	video_set_hardware_decoding_enabled(handle, enabled);
}
DEFINE_PRIM(_VOID, hl_graphaxe_video_set_hardware_decoding_enabled, _I32 _BOOL);

HL_PRIM void HL_NAME(hl_graphaxe_video_unload)(int handle)
{
	video_unload(handle);
}
DEFINE_PRIM(_VOID, hl_graphaxe_video_unload, _I32);

HL_PRIM bool HL_NAME(hl_graphaxe_video_load)(int handle, hl_vstring *path)
{
	const char *utf8Path = graphaxe_video_hl_path(path);
	return utf8Path != nullptr ? video_load(handle, utf8Path) : false;
}
DEFINE_PRIM(_BOOL, hl_graphaxe_video_load, _I32 _STRING);

HL_PRIM bool HL_NAME(hl_graphaxe_video_update_frame)(int handle)
{
	return video_update_frame(handle);
}
DEFINE_PRIM(_BOOL, hl_graphaxe_video_update_frame, _I32);

HL_PRIM bool HL_NAME(hl_graphaxe_video_update_rgba_frame)(int handle, hl_graphaxe_video_bytes *buffer, int bufferSize)
{
	return video_update_rgba_frame(handle, buffer != nullptr ? buffer->b : nullptr, bufferSize);
}
DEFINE_PRIM(_BOOL, hl_graphaxe_video_update_rgba_frame, _I32 _TBYTES _I32);

HL_PRIM bool HL_NAME(hl_graphaxe_video_update_yuv_frame)(int handle, hl_graphaxe_video_bytes *yBuffer, int yBufferSize,
	hl_graphaxe_video_bytes *uvBuffer, int uvBufferSize)
{
	return video_update_yuv_frame(handle, yBuffer != nullptr ? yBuffer->b : nullptr, yBufferSize,
		uvBuffer != nullptr ? uvBuffer->b : nullptr, uvBufferSize);
}
DEFINE_PRIM(_BOOL, hl_graphaxe_video_update_yuv_frame, _I32 _TBYTES _I32 _TBYTES _I32);

HL_PRIM void HL_NAME(hl_graphaxe_video_shutdown)(int handle)
{
	video_shutdown(handle);
}
DEFINE_PRIM(_VOID, hl_graphaxe_video_shutdown, _I32);

HL_PRIM int HL_NAME(hl_graphaxe_video_get_surface_kind)(int handle)
{
	return video_get_surface_kind(handle);
}
DEFINE_PRIM(_I32, hl_graphaxe_video_get_surface_kind, _I32);

HL_PRIM void HL_NAME(hl_graphaxe_video_gl_set_texture_id_y)(int handle, int textureId)
{
	video_gl_set_texture_id_y(handle, static_cast<unsigned int>(textureId));
}
DEFINE_PRIM(_VOID, hl_graphaxe_video_gl_set_texture_id_y, _I32 _I32);

HL_PRIM void HL_NAME(hl_graphaxe_video_gl_set_texture_id_uv)(int handle, int textureId)
{
	video_gl_set_texture_id_uv(handle, static_cast<unsigned int>(textureId));
}
DEFINE_PRIM(_VOID, hl_graphaxe_video_gl_set_texture_id_uv, _I32 _I32);

HL_PRIM void HL_NAME(hl_graphaxe_video_gl_set_texture_id_rgba)(int handle, int textureId)
{
	video_gl_set_texture_id_rgba(handle, static_cast<unsigned int>(textureId));
}
DEFINE_PRIM(_VOID, hl_graphaxe_video_gl_set_texture_id_rgba, _I32 _I32);

HL_PRIM int HL_NAME(hl_graphaxe_video_get_width)(int handle, hl_vstring *path)
{
	const char *utf8Path = graphaxe_video_hl_path(path);
	return utf8Path != nullptr ? video_get_width(handle, utf8Path) : -1;
}
DEFINE_PRIM(_I32, hl_graphaxe_video_get_width, _I32 _STRING);

HL_PRIM int HL_NAME(hl_graphaxe_video_get_height)(int handle, hl_vstring *path)
{
	const char *utf8Path = graphaxe_video_hl_path(path);
	return utf8Path != nullptr ? video_get_height(handle, utf8Path) : -1;
}
DEFINE_PRIM(_I32, hl_graphaxe_video_get_height, _I32 _STRING);

HL_PRIM int HL_NAME(hl_graphaxe_video_get_frame_width)(int handle)
{
	return video_get_frame_width(handle);
}
DEFINE_PRIM(_I32, hl_graphaxe_video_get_frame_width, _I32);

HL_PRIM int HL_NAME(hl_graphaxe_video_get_frame_height)(int handle)
{
	return video_get_frame_height(handle);
}
DEFINE_PRIM(_I32, hl_graphaxe_video_get_frame_height, _I32);

HL_PRIM int HL_NAME(hl_graphaxe_video_gl_get_texture_id_y)(int handle)
{
	return static_cast<int>(video_gl_get_texture_id_y(handle));
}
DEFINE_PRIM(_I32, hl_graphaxe_video_gl_get_texture_id_y, _I32);

HL_PRIM int HL_NAME(hl_graphaxe_video_gl_get_texture_id_uv)(int handle)
{
	return static_cast<int>(video_gl_get_texture_id_uv(handle));
}
DEFINE_PRIM(_I32, hl_graphaxe_video_gl_get_texture_id_uv, _I32);

HL_PRIM int HL_NAME(hl_graphaxe_video_gl_get_texture_id_rgba)(int handle)
{
	return static_cast<int>(video_gl_get_texture_id_rgba(handle));
}
DEFINE_PRIM(_I32, hl_graphaxe_video_gl_get_texture_id_rgba, _I32);

HL_PRIM double HL_NAME(hl_graphaxe_video_get_frame_rate)(int handle)
{
	return static_cast<double>(video_get_frame_rate(handle));
}
DEFINE_PRIM(_F64, hl_graphaxe_video_get_frame_rate, _I32);

HL_PRIM int HL_NAME(hl_graphaxe_video_get_audio_channel_count)(int handle)
{
	return video_get_audio_channel_count(handle);
}
DEFINE_PRIM(_I32, hl_graphaxe_video_get_audio_channel_count, _I32);

HL_PRIM int HL_NAME(hl_graphaxe_video_get_audio_samples)(int handle, hl_graphaxe_video_bytes *buffer, int bytesLength)
{
	return video_get_audio_samples(handle, buffer != nullptr ? buffer->b : nullptr, bytesLength);
}
DEFINE_PRIM(_I32, hl_graphaxe_video_get_audio_samples, _I32 _TBYTES _I32);

HL_PRIM int HL_NAME(hl_graphaxe_video_get_audio_sample_rate)(int handle)
{
	return video_get_audio_sample_rate(handle);
}
DEFINE_PRIM(_I32, hl_graphaxe_video_get_audio_sample_rate, _I32);

HL_PRIM int HL_NAME(hl_graphaxe_video_get_audio_bits_per_sample)(int handle)
{
	return video_get_audio_bits_per_sample(handle);
}
DEFINE_PRIM(_I32, hl_graphaxe_video_get_audio_bits_per_sample, _I32);

HL_PRIM int HL_NAME(hl_graphaxe_video_get_duration)(int handle)
{
	return video_get_duration(handle);
}
DEFINE_PRIM(_I32, hl_graphaxe_video_get_duration, _I32);

HL_PRIM int HL_NAME(hl_graphaxe_video_get_audio_position)(int handle)
{
	return video_get_audio_position(handle);
}
DEFINE_PRIM(_I32, hl_graphaxe_video_get_audio_position, _I32);

HL_PRIM int HL_NAME(hl_graphaxe_video_get_video_position)(int handle)
{
	return video_get_video_position(handle);
}
DEFINE_PRIM(_I32, hl_graphaxe_video_get_video_position, _I32);

HL_PRIM void HL_NAME(hl_graphaxe_video_frames_seek_to)(int handle, int targetMs)
{
	video_frames_seek_to(handle, targetMs);
}
DEFINE_PRIM(_VOID, hl_graphaxe_video_frames_seek_to, _I32 _I32);
