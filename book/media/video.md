# Video

`gx.video.Video` is the display-tree video type.

That means Graphaxe video is for the cases where video should behave like scene content:

- it should move with the scene
- it should respect transforms and alpha
- it should be composited like other display objects

If you need a host-owned overlay, a native or DOM-specific solution may still be the better fit.

## Quick Start

```haxe
import gx.video.Video;

var video = new Video(640, 360);
video.x = 80;
video.y = 48;
addChild(video);

video.load("assets/video/intro.mp4");
video.play();
```

That is intentionally simple. You create it, add it to the tree, load a source, and play it.

## What That Means In Practice

A `Video` can participate in:

- transforms
- alpha
- masking
- filters
- the normal display lifecycle

That makes it a strong fit for things like:

- in-scene screens
- cutscene panels
- dashboard media surfaces
- video content that should be captured into another texture path

## Important Properties

The main properties you will care about are:

- `currentTime`
- `duration`
- `loop`
- `smoothing`
- `source`
- `videoWidth`
- `videoHeight`
- `volume`
- `muted`
- `audioGroup`
- `isPlaying`

`audioGroup` is the mixer group the video's sound plays under, on native targets. `null` is the engine's master. In a
browser the mixer doesn't reach a video, so set `volume` and `muted`.

Passing `0` for width or height in the constructor enables natural-size behavior until metadata is
available, which is very useful when you want the source dimensions first.

## Important Methods

The lifecycle methods are:

- `load(path)`
- `reload(path, preservePlaybackState)`
- `play()`
- `pause()`
- `stop()`
- `close()`
- `dispose()`

And on native targets:

- `attachNativeVideo(...)`

The distinction between `stop()`, `close()`, and `dispose()` matters:

- `stop()` pauses and seeks back to the start
- `close()` unloads the source and releases backend resources
- `dispose()` closes the video and drops its listeners; `removeFromParent(true)` also takes it off the stage

If you create videos dynamically, treat them like real resources.

## A Real Example

The media showcase scene builds one shared video surface, keeps it offscreen, and captures it into a
render texture:

```haxe
var sharedVideo = new Video(VIDEO_VIEW_WIDTH, VIDEO_VIEW_HEIGHT);
sharedVideo.loop = true;
sharedVideo.muted = !audioEnabled;
sharedVideo.volume = audioEnabled ? 0.68 : 0.0;
sceneRoot.addChild(sharedVideo);

videoCaptureTexture = runtime.createRenderTexture(VIDEO_VIEW_WIDTH, VIDEO_VIEW_HEIGHT, true, false, 1.0);
```

That is a great example of Graphaxe composition at work: video behaves like a scene object, and the
rest of the rendering pipeline can build on top of it.

## Platform Shape

Video is platform-sensitive, and the framework is honest about that.

By target:

- HTML5 uses a browser video element path
- native targets use a thin `NativeVideo` adapter over Lime 8.4's `VideoSource`
- unsupported targets fail explicitly

That is good API behavior. Video should be planned as a feature with target expectations, not
assumed to be identical everywhere.

On the web, remember browser autoplay rules too. A `play()` call may still require a user gesture
unless the video is muted.

On native targets Lime owns codecs, audio output and playback timing. OpenGL borrows
Lime's GPU frame textures; Graphaxe never owns or deletes them. Other render paths can
request byte frames. Natural dimensions account for video rotation and pixel aspect
ratio. Graphaxe keeps playback positions and durations in seconds.

Lime chooses the decoding strategy; there is no switch for it.

Listen for `Event.COMPLETE` when non-looping playback ends, and `Video.ERROR` for a video that
can't be loaded or decoded (the event data is an error message). An error does not count as
completion.

A file that can't be opened shows up differently by target. On native targets `load` throws
`NotSupportedError` and leaves no source. In a browser `load` returns, and `Video.ERROR` comes later.

## Native Attachment

`attachNativeVideo(...)` is the advanced path for cases where another system already owns the native
player lifecycle and Graphaxe should only handle placement and scene integration.

Closing or disposing the display detaches an externally supplied player without
unloading it. Its owner must dispose that player explicitly. Displays created with
`load` own their player and release it on close. Share a player only within the same
native rendering context, as required by Lime's borrowed texture-frame lifetime.

Most projects should start with `load(...)` and only move to native attachment when they truly need
that level of host control.

## Tips

- Use `Video` when video is part of the scene, not outside it.
- Call `close()` or `dispose()` when dynamic video surfaces leave the app.
- Be explicit about autoplay expectations on HTML5.
- Consider render-texture capture when video needs to feed another effect or composition step.
