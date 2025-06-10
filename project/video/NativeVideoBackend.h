#ifndef GRAPHAXE_NATIVE_VIDEO_BACKEND_H
#define GRAPHAXE_NATIVE_VIDEO_BACKEND_H

#ifdef __cplusplus
extern "C" {
#endif

enum
{
	VIDEO_SURFACE_CPU_RGBA = 0,
	VIDEO_SURFACE_GL_YUV_PLANES = 1,
	VIDEO_SURFACE_GL_RGBA_TEXTURE_2D = 2
};

int video_create();
void video_set_hardware_decoding_enabled(int handle, bool enabled);
void video_unload(int handle);
bool video_load(int handle, const char *path);
bool video_update_frame(int handle);
bool video_update_yuv_frame(int handle, unsigned char *outYBuffer, int yBufferSize, unsigned char *outUVBuffer, int uvBufferSize);
bool video_update_rgba_frame(int handle, unsigned char *outBuffer, int bufferSize);
bool video_update_rgba_texture(int handle);
void video_shutdown(int handle);
int video_get_surface_kind(int handle);
void video_gl_set_texture_id_y(int handle, unsigned int textureId);
void video_gl_set_texture_id_uv(int handle, unsigned int textureId);
void video_gl_set_texture_id_rgba(int handle, unsigned int textureId);
unsigned int video_gl_get_texture_id_y(int handle);
unsigned int video_gl_get_texture_id_uv(int handle);
unsigned int video_gl_get_texture_id_rgba(int handle);
int video_get_width(int handle, const char *path);
int video_get_height(int handle, const char *path);
int video_get_frame_width(int handle);
int video_get_frame_height(int handle);
float video_get_frame_rate(int handle);
int video_get_audio_channel_count(int handle);
int video_get_audio_samples(int handle, unsigned char *outBuffer, int bytesLength);
int video_get_audio_sample_rate(int handle);
int video_get_audio_bits_per_sample(int handle);
int video_get_duration(int handle);
int video_get_audio_position(int handle);
int video_get_video_position(int handle);
void video_frames_seek_to(int handle, int targetMs);

#ifdef __cplusplus
}
#endif

#endif
