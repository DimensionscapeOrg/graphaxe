#include <hxcpp.h>
#include <algorithm>
#include <cmath>
#include <memory>
#include <mutex>
#include <string>
#include <unordered_map>
#include "NativeVideoBackend.h"

#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>

struct AppleVideoState
{
	bool hardwareDecodingEnabled = true;
	std::string sourcePath;
	int frameWidth = 0;
	int frameHeight = 0;
	float frameRate = 0.0f;
	int durationMs = 0;
	std::mutex mutex;
};

static std::mutex gAppleVideoStatesMutex;
static std::unordered_map<int, std::shared_ptr<AppleVideoState>> gAppleVideoStates;
static int gAppleNextVideoHandle = 1;

static std::shared_ptr<AppleVideoState> getAppleVideoState(int handle)
{
	std::lock_guard<std::mutex> lock(gAppleVideoStatesMutex);
	auto it = gAppleVideoStates.find(handle);
	return it != gAppleVideoStates.end() ? it->second : nullptr;
}

extern "C" int video_create()
{
	std::lock_guard<std::mutex> lock(gAppleVideoStatesMutex);
	int handle = gAppleNextVideoHandle++;
	gAppleVideoStates[handle] = std::make_shared<AppleVideoState>();
	return handle;
}

extern "C" void video_set_hardware_decoding_enabled(int handle, bool enabled)
{
	auto state = getAppleVideoState(handle);
	if (!state) return;
	std::lock_guard<std::mutex> lock(state->mutex);
	state->hardwareDecodingEnabled = enabled;
}

extern "C" void video_unload(int handle)
{
	auto state = getAppleVideoState(handle);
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
	auto state = getAppleVideoState(handle);
	if (!state || path == nullptr || path[0] == '\0') return false;

	@autoreleasepool
	{
		NSString *nsPath = [NSString stringWithUTF8String:path];
		NSURL *url = [NSURL fileURLWithPath:nsPath];
		AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url options:nil];
		NSArray<AVAssetTrack *> *videoTracks = [asset tracksWithMediaType:AVMediaTypeVideo];
		if (videoTracks == nil || videoTracks.count == 0)
		{
			return false;
		}

		AVAssetTrack *videoTrack = videoTracks.firstObject;
		CGSize size = videoTrack.naturalSize;
		Float64 durationSeconds = CMTimeGetSeconds(asset.duration);
		Float64 nominalRate = videoTrack.nominalFrameRate;

		std::lock_guard<std::mutex> lock(state->mutex);
		state->sourcePath = path;
		state->frameWidth = (int)std::max<CGFloat>(0.0, fabs(size.width));
		state->frameHeight = (int)std::max<CGFloat>(0.0, fabs(size.height));
		state->frameRate = nominalRate > 0.0 ? (float)nominalRate : 0.0f;
		state->durationMs = durationSeconds > 0.0 ? (int)llround(durationSeconds * 1000.0) : 0;
	}

	// The AVFoundation decode path is scaffolded, but frame/audio extraction has not
	// been completed yet. Fail cleanly until the real reader path lands.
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
	std::lock_guard<std::mutex> lock(gAppleVideoStatesMutex);
	gAppleVideoStates.erase(handle);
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

	@autoreleasepool
	{
		NSString *nsPath = [NSString stringWithUTF8String:path];
		NSURL *url = [NSURL fileURLWithPath:nsPath];
		AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url options:nil];
		NSArray<AVAssetTrack *> *videoTracks = [asset tracksWithMediaType:AVMediaTypeVideo];
		if (videoTracks == nil || videoTracks.count == 0)
		{
			return -1;
		}

		CGSize size = videoTracks.firstObject.naturalSize;
		return (int)std::max<CGFloat>(0.0, fabs(size.width));
	}
}

extern "C" int video_get_height(int handle, const char *path)
{
	(void)handle;
	if (path == nullptr || path[0] == '\0') return -1;

	@autoreleasepool
	{
		NSString *nsPath = [NSString stringWithUTF8String:path];
		NSURL *url = [NSURL fileURLWithPath:nsPath];
		AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url options:nil];
		NSArray<AVAssetTrack *> *videoTracks = [asset tracksWithMediaType:AVMediaTypeVideo];
		if (videoTracks == nil || videoTracks.count == 0)
		{
			return -1;
		}

		CGSize size = videoTracks.firstObject.naturalSize;
		return (int)std::max<CGFloat>(0.0, fabs(size.height));
	}
}

extern "C" int video_get_frame_width(int handle)
{
	auto state = getAppleVideoState(handle);
	if (!state) return 0;
	std::lock_guard<std::mutex> lock(state->mutex);
	return state->frameWidth;
}

extern "C" int video_get_frame_height(int handle)
{
	auto state = getAppleVideoState(handle);
	if (!state) return 0;
	std::lock_guard<std::mutex> lock(state->mutex);
	return state->frameHeight;
}

extern "C" float video_get_frame_rate(int handle)
{
	auto state = getAppleVideoState(handle);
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
	auto state = getAppleVideoState(handle);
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
