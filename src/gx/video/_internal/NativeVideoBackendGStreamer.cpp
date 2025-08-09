#include <hxcpp.h>
#include <memory>
#include <mutex>
#include <string>
#include <unordered_map>
#include "NativeVideoBackend.h"

#include <gst/app/gstappsink.h>
#include <gst/gst.h>
#include <gst/pbutils/gstdiscoverer.h>

struct GStreamerVideoState
{
	bool hardwareDecodingEnabled = true;
	std::string sourcePath;
	int frameWidth = 0;
	int frameHeight = 0;
	float frameRate = 0.0f;
	int durationMs = 0;
	std::mutex mutex;
};

static std::mutex gGStreamerVideoStatesMutex;
static std::unordered_map<int, std::shared_ptr<GStreamerVideoState>> gGStreamerVideoStates;
static int gGStreamerNextVideoHandle = 1;
static std::once_flag gGStreamerInitOnce;

static void initGStreamerOnce()
{
	std::call_once(gGStreamerInitOnce, []()
	{
		int argc = 0;
		char **argv = nullptr;
		gst_init(&argc, &argv);
	});
}

static std::shared_ptr<GStreamerVideoState> getGStreamerVideoState(int handle)
{
	std::lock_guard<std::mutex> lock(gGStreamerVideoStatesMutex);
	auto it = gGStreamerVideoStates.find(handle);
	return it != gGStreamerVideoStates.end() ? it->second : nullptr;
}

extern "C" int video_create()
{
	initGStreamerOnce();

	std::lock_guard<std::mutex> lock(gGStreamerVideoStatesMutex);
	int handle = gGStreamerNextVideoHandle++;
	gGStreamerVideoStates[handle] = std::make_shared<GStreamerVideoState>();
	return handle;
}

extern "C" void video_set_hardware_decoding_enabled(int handle, bool enabled)
{
	auto state = getGStreamerVideoState(handle);
	if (!state) return;
	std::lock_guard<std::mutex> lock(state->mutex);
	state->hardwareDecodingEnabled = enabled;
}

extern "C" void video_unload(int handle)
{
	auto state = getGStreamerVideoState(handle);
	if (!state) return;
	std::lock_guard<std::mutex> lock(state->mutex);
	state->sourcePath.clear();
	state->frameWidth = 0;
	state->frameHeight = 0;
	state->frameRate = 0.0f;
	state->durationMs = 0;
}

extern "C" bool video_load(int handle, const char *path)
{
	auto state = getGStreamerVideoState(handle);
	if (!state || path == nullptr || path[0] == '\0') return false;

	initGStreamerOnce();

	GError *error = nullptr;
	gchar *uri = gst_filename_to_uri(path, &error);
	if (uri == nullptr)
	{
		if (error != nullptr) g_error_free(error);
		return false;
	}

	GstDiscoverer *discoverer = gst_discoverer_new(5 * GST_SECOND, &error);
	if (discoverer == nullptr)
	{
		g_free(uri);
		if (error != nullptr) g_error_free(error);
		return false;
	}

	GstDiscovererInfo *info = gst_discoverer_discover_uri(discoverer, uri, &error);
	g_free(uri);
	if (info == nullptr)
	{
		gst_object_unref(discoverer);
		if (error != nullptr) g_error_free(error);
		return false;
	}

	GstCaps *caps = nullptr;
	GstDiscovererStreamInfo *streamInfo = gst_discoverer_info_get_stream_info(info);
	if (streamInfo != nullptr)
	{
		caps = gst_discoverer_stream_info_get_caps(streamInfo);
		gst_discoverer_stream_info_unref(streamInfo);
	}

	int width = 0;
	int height = 0;
	float frameRate = 0.0f;
	if (caps != nullptr && gst_caps_get_size(caps) > 0)
	{
		GstStructure *structure = gst_caps_get_structure(caps, 0);
		gst_structure_get_int(structure, "width", &width);
		gst_structure_get_int(structure, "height", &height);
		int fpsNum = 0;
		int fpsDen = 1;
		if (gst_structure_get_fraction(structure, "framerate", &fpsNum, &fpsDen) && fpsDen != 0)
		{
			frameRate = (float)fpsNum / (float)fpsDen;
		}
		gst_caps_unref(caps);
	}

	GstClockTime duration = gst_discoverer_info_get_duration(info);

	{
		std::lock_guard<std::mutex> lock(state->mutex);
		state->sourcePath = path;
		state->frameWidth = width;
		state->frameHeight = height;
		state->frameRate = frameRate;
		state->durationMs = GST_CLOCK_TIME_IS_VALID(duration) ? (int)(duration / GST_MSECOND) : 0;
	}

	gst_discoverer_info_unref(info);
	gst_object_unref(discoverer);
	// The GStreamer metadata probe is in place, but the appsink decode path has not
	// been completed yet. Fail cleanly until the real frame/audio reader lands.
	return false;
}

extern "C" bool video_update_frame(int handle)
{
	(void)handle;
	return false;
}

extern "C" bool video_update_rgba_frame(int handle, unsigned char *outBuffer, int bufferSize)
{
	(void)handle;
	(void)outBuffer;
	(void)bufferSize;
	return false;
}

extern "C" bool video_update_yuv_frame(int handle, unsigned char *outYBuffer, int yBufferSize, unsigned char *outUVBuffer, int uvBufferSize)
{
	(void)handle;
	(void)outYBuffer;
	(void)yBufferSize;
	(void)outUVBuffer;
	(void)uvBufferSize;
	return false;
}

extern "C" void video_shutdown(int handle)
{
	std::lock_guard<std::mutex> lock(gGStreamerVideoStatesMutex);
	gGStreamerVideoStates.erase(handle);
}

extern "C" int video_get_surface_kind(int handle)
{
	(void)handle;
	return VIDEO_SURFACE_CPU_RGBA;
}

extern "C" void video_gl_set_texture_id_y(int handle, unsigned int textureId)
{
	(void)handle;
	(void)textureId;
}

extern "C" void video_gl_set_texture_id_uv(int handle, unsigned int textureId)
{
	(void)handle;
	(void)textureId;
}

extern "C" void video_gl_set_texture_id_rgba(int handle, unsigned int textureId)
{
	(void)handle;
	(void)textureId;
}

extern "C" unsigned int video_gl_get_texture_id_y(int handle)
{
	(void)handle;
	return 0;
}

extern "C" unsigned int video_gl_get_texture_id_uv(int handle)
{
	(void)handle;
	return 0;
}

extern "C" unsigned int video_gl_get_texture_id_rgba(int handle)
{
	(void)handle;
	return 0;
}

extern "C" int video_get_width(int handle, const char *path)
{
	(void)handle;
	if (path == nullptr || path[0] == '\0') return -1;
	return 0;
}

extern "C" int video_get_height(int handle, const char *path)
{
	(void)handle;
	if (path == nullptr || path[0] == '\0') return -1;
	return 0;
}

extern "C" int video_get_frame_width(int handle)
{
	auto state = getGStreamerVideoState(handle);
	if (!state) return 0;
	std::lock_guard<std::mutex> lock(state->mutex);
	return state->frameWidth;
}

extern "C" int video_get_frame_height(int handle)
{
	auto state = getGStreamerVideoState(handle);
	if (!state) return 0;
	std::lock_guard<std::mutex> lock(state->mutex);
	return state->frameHeight;
}

extern "C" float video_get_frame_rate(int handle)
{
	auto state = getGStreamerVideoState(handle);
	if (!state) return 0.0f;
	std::lock_guard<std::mutex> lock(state->mutex);
	return state->frameRate;
}

extern "C" int video_get_audio_channel_count(int handle)
{
	(void)handle;
	return 0;
}

extern "C" int video_get_audio_samples(int handle, unsigned char *outBuffer, int bytesLength)
{
	(void)handle;
	(void)outBuffer;
	(void)bytesLength;
	return 0;
}

extern "C" int video_get_audio_sample_rate(int handle)
{
	(void)handle;
	return 0;
}

extern "C" int video_get_audio_bits_per_sample(int handle)
{
	(void)handle;
	return 16;
}

extern "C" int video_get_duration(int handle)
{
	auto state = getGStreamerVideoState(handle);
	if (!state) return 0;
	std::lock_guard<std::mutex> lock(state->mutex);
	return state->durationMs;
}

extern "C" int video_get_audio_position(int handle)
{
	(void)handle;
	return 0;
}

extern "C" int video_get_video_position(int handle)
{
	(void)handle;
	return 0;
}

extern "C" void video_frames_seek_to(int handle, int targetMs)
{
	(void)handle;
	(void)targetMs;
}
