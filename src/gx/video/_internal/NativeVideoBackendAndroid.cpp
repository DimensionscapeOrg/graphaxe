#include <hxcpp.h>
#include <cstring>
#include <memory>
#include <mutex>
#include <string>
#include <unordered_map>
#include "NativeVideoBackend.h"

#include <android/log.h>
#include <media/NdkMediaExtractor.h>
#include <media/NdkMediaFormat.h>

struct AndroidVideoState
{
	bool hardwareDecodingEnabled = true;
	std::string sourcePath;
	int frameWidth = 0;
	int frameHeight = 0;
	float frameRate = 0.0f;
	int durationMs = 0;
	std::mutex mutex;
};

static std::mutex gAndroidVideoStatesMutex;
static std::unordered_map<int, std::shared_ptr<AndroidVideoState>> gAndroidVideoStates;
static int gAndroidNextVideoHandle = 1;

static std::shared_ptr<AndroidVideoState> getAndroidVideoState(int handle)
{
	std::lock_guard<std::mutex> lock(gAndroidVideoStatesMutex);
	auto it = gAndroidVideoStates.find(handle);
	return it != gAndroidVideoStates.end() ? it->second : nullptr;
}

extern "C" int video_create()
{
	std::lock_guard<std::mutex> lock(gAndroidVideoStatesMutex);
	int handle = gAndroidNextVideoHandle++;
	gAndroidVideoStates[handle] = std::make_shared<AndroidVideoState>();
	return handle;
}

extern "C" void video_set_hardware_decoding_enabled(int handle, bool enabled)
{
	auto state = getAndroidVideoState(handle);
	if (!state) return;
	std::lock_guard<std::mutex> lock(state->mutex);
	state->hardwareDecodingEnabled = enabled;
}

extern "C" void video_unload(int handle)
{
	auto state = getAndroidVideoState(handle);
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
	auto state = getAndroidVideoState(handle);
	if (!state || path == nullptr || path[0] == '\0') return false;

	AMediaExtractor *extractor = AMediaExtractor_new();
	if (extractor == nullptr)
	{
		return false;
	}

	media_status_t status = AMediaExtractor_setDataSource(extractor, path);
	if (status != AMEDIA_OK)
	{
		AMediaExtractor_delete(extractor);
		return false;
	}

	int width = 0;
	int height = 0;
	float frameRate = 0.0f;
	int durationMs = 0;

	size_t trackCount = AMediaExtractor_getTrackCount(extractor);
	for (size_t i = 0; i < trackCount; i++)
	{
		AMediaFormat *format = AMediaExtractor_getTrackFormat(extractor, i);
		if (format == nullptr) continue;

		const char *mime = nullptr;
		if (AMediaFormat_getString(format, AMEDIAFORMAT_KEY_MIME, &mime) && mime != nullptr && strncmp(mime, "video/", 6) == 0)
		{
			AMediaFormat_getInt32(format, AMEDIAFORMAT_KEY_WIDTH, &width);
			AMediaFormat_getInt32(format, AMEDIAFORMAT_KEY_HEIGHT, &height);
			int32_t frameRateInt = 0;
			if (AMediaFormat_getInt32(format, AMEDIAFORMAT_KEY_FRAME_RATE, &frameRateInt))
			{
				frameRate = (float)frameRateInt;
			}
			int64_t durationUs = 0;
			if (AMediaFormat_getInt64(format, AMEDIAFORMAT_KEY_DURATION, &durationUs))
			{
				durationMs = (int)(durationUs / 1000);
			}
			AMediaFormat_delete(format);
			break;
		}

		AMediaFormat_delete(format);
	}

	AMediaExtractor_delete(extractor);

	{
		std::lock_guard<std::mutex> lock(state->mutex);
		state->sourcePath = path;
		state->frameWidth = width;
		state->frameHeight = height;
		state->frameRate = frameRate;
		state->durationMs = durationMs;
	}

	// The MediaExtractor/MediaCodec metadata probe is in place, but the decode path
	// has not been completed yet. Fail cleanly until the real frame/audio reader lands.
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
	std::lock_guard<std::mutex> lock(gAndroidVideoStatesMutex);
	gAndroidVideoStates.erase(handle);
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
	(void)path;
	return 0;
}

extern "C" int video_get_height(int handle, const char *path)
{
	(void)handle;
	(void)path;
	return 0;
}

extern "C" int video_get_frame_width(int handle)
{
	auto state = getAndroidVideoState(handle);
	if (!state) return 0;
	std::lock_guard<std::mutex> lock(state->mutex);
	return state->frameWidth;
}

extern "C" int video_get_frame_height(int handle)
{
	auto state = getAndroidVideoState(handle);
	if (!state) return 0;
	std::lock_guard<std::mutex> lock(state->mutex);
	return state->frameHeight;
}

extern "C" float video_get_frame_rate(int handle)
{
	auto state = getAndroidVideoState(handle);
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
	auto state = getAndroidVideoState(handle);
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
