# Native OpenGL video validation

An opt-in standalone GX application, using the normal Lime host and real OpenGL
window. It does not load game assets, accounts, settings or server connections.
Its `graphaxe_video_playback_tests` compile flag and explicit output directory
enable application-owned capture and results. It closes its own window afterward.

Use matching Lime 8.4 Haxe sources/native libraries and these existing Lime
`tests/unit/assets` fixtures: `video.mp4`, `video-rotated.mp4`,
`video-anamorphic.mp4`, `video-odd.mp4`, `video-noaudio.mp4`.
Media and generated artifacts are not copied into the GX repository.

From the GX repository root, on Windows:

```powershell
$gxSource = Join-Path $PWD 'src'
$limeRoot = 'C:/path/to/current/lime'
$env:GRAPHAXE_VIDEO_TEST_FIXTURES = "$limeRoot/tests/unit/assets"
$env:GRAPHAXE_VIDEO_TEST_SCENARIO = 'playback'
$env:GRAPHAXE_VIDEO_TEST_OUTPUT = Join-Path $PWD 'bin/test/video-review-hl'
New-Item -ItemType Directory -Path $env:GRAPHAXE_VIDEO_TEST_OUTPUT -Force | Out-Null

haxe tests/native/video-playback/build.hxml -cp $gxSource
# Use a matching lime.hdll. An isolated rebuild output can replace this search path.
$env:PATH = "$limeRoot/ndll/Windows64;$env:PATH"
& "$limeRoot/templates/bin/hl/Windows64/hl.exe" bin/test/video-playback.hl

$result = Get-Content "$env:GRAPHAXE_VIDEO_TEST_OUTPUT/result.json" -Raw | ConvertFrom-Json
if (!$result.complete -or !$result.success -or !$result.hostFrameVerified) { throw 'Video validation failed' }
```

For C++:

```powershell
haxe tests/native/video-playback/build-cpp.hxml -cp $gxSource
Copy-Item "$limeRoot/ndll/Windows64/lime.ndll" bin/test/video-playback-cpp/lime.ndll
Push-Location bin/test/video-playback-cpp
haxelib run hxcpp Build.xml -DHXCPP_M64 -Dwindows -Drelease -DHXCPP_CONSOLE
# Set GRAPHAXE_VIDEO_TEST_OUTPUT to a different existing directory for each run.
./Main.exe
Pop-Location
```

`playback` runs eight real-file profiles, alternating ordinary/projected drawing.
It checks GPU-frame borrowing, pixel orientation including rotated red/blue
markers, clipping and immediate UI continuation, mute/gain/pan, pause/seek/reload,
loop/completion/error separation, generation reopen, missing-file cleanup and
shared external ownership. Releasing GX video surfaces must not delete Lime's
borrowed texture. The host's own capture additionally verifies red/blue pixels
from a scene-tree video and renders a text status afterward.

For focused renderer regressions, select one of `video_compositor`, `capture`,
`target_failures`, `target_lifetime`, `copy_lifetime`, `backdrop_copy` using
`GRAPHAXE_VIDEO_TEST_SCENARIO`. C++ also supports `capability_probe`; its allocation
fault injector does not currently support HL. Run each in a fresh process/window
with a distinct output directory. These low-level probes deliberately manipulate
or retire the host's render state; they are not freely interleavable renderers.
Their JSON results need `complete` and `success`, but not `hostFrameVerified`.

`renderer_chain` deliberately chains six separately cached renderers on the same
native GL context, recording attribute state at draw/disposal boundaries. It
regresses the dangling default-VAO attribute crash. `vertex_retirement` checks
owned versus foreign buffers/VAOs/divisors, retained-buffer fallback and live
survivor continuation. Both scenarios run on C++ and HL. C++ also provides
`geometry_layout`, `vertex_attributes` and `draw_submission` fault/recovery cases.

`binding_ownership` checks all six native GL object types without letting binding
queries adopt raw resources. It covers registered identity, borrowed restoration,
nested GPUView snapshots, legacy/core texture-array probe state, teardown and full
GC; C++ also exercises NanoVG's snapshot functions. It runs on C++ and HL.

`native_context_ownership` is C++ / Windows only. It creates, destroys and replaces
unshared WGL test contexts without destroying the application's original context.
It checks loss-time native wrapper/finalizer abandonment with no current GL
context, seven object types, deliberately reused IDs, GC, explicit retirement,
late-registration rejection and a surviving foreign host texture. The JSON reports
`physicalContextLoss:true` only after three actual context replacements and labels
the scope as object ownership, **not full renderer recovery**. To reproduce the
unsafe baseline, compile with `-D graphaxe_test_skip_gl_abandonment`; that opt-in
test-only variant is expected to fail. Run each variant in a fresh process.
See [the ownership contract](../../../docs/rendering/native-context-ownership.md)
for the remaining renderer/producer integration work.

`native_renderer_ownership` extends the physical recreation test to GX-owned
renderer allocations: textures, source caches, glyph pages and standalone meshes
must recover identical pixels. It checks GC survival of unrelated replacement
GPU objects, normal disposal, mesh-buffer retirement and texture upload failure/
retry. This C++ Windows-only fixture enables private native abandonment in an
opt-in test subclass; production still uses its native fallback pending native
video and combined producer coverage. This GX-only scene does not certify external owners,
GPU-only snapshot preservation, driver-reset recovery or sleep/wake behavior.

To include GXE, add its `src` and `tests` classpaths plus
`-D graphaxe_engine_context_tests` to the same C++ build. This adds
`engine_window_close`, `engine_context_ownership`, `engine_renderer_lifecycle` and
`engine_geometry_residency` scenarios without a GX production dependency on GXE.
It also adds `engine_combined_recovery`: one scene with GX/GXE meshes, text,
NanoVG Canvas, generated atlas/paged-atlas Button skins and video in all four
native paths. It checks three actual replacements per path, whole-scene pixels,
live reset, cleanup and continued frame decoding. `combined-<mode>-baseline.png`
and `combined-<mode>-restored.png` are application-owned scene captures.
`GRAPHAXE_COMBINED_HIDE_CANVAS=1` is an opt-in negative control that hides the
Canvas for each first recovered frame and must fail pixel parity; clear it for
normal runs. Program/shader name reuse follows the driver's checked shared
namespace allocation plan. This does not replace SDL host, sleep/wake or
cross-platform recovery validation.
GXE's separate `tests/native/sdl-host-recovery.hxml` now covers actual primary/
secondary SDL context replacement and native close calls; its accompanying guide
describes the opt-in Lime hook and injected-notification boundaries. It does not
use this runner's isolated WGL driver or enable production native recovery.
`engine_context_ownership` extends GX's native recreation fixture with real `View3D`/`Mesh3D` output,
shader/buffer recovery, live reset and deletion, failed shader setup/retry and
listener cleanup. It still excludes NanoVG and native video producers.

`engine_window_close` renders a 2D-only `GameApplication` on a live GL context
and exercises primary/secondary teardown with the owner current or inactive.
Its 24 checks retain window/runtime ownership through resource disposal and
verify cleanup of the default empty 3D view. These are close-path calls, not
automated OS close gestures or separate native-window/context creation.

`nanovg_ownership` covers three physical WGL replacements with real Canvas vector
pixels, NanoVG's raw shader/buffer/VAO/owned-image/font storage, exact unchanged
command replay, borrowed-image survival, scoped cleanup and an unrelated live
host's NanoVG cache. It requires C++ Windows; raw-name inspection is compiled
only into this opt-in runner. To demonstrate the unsafe ordinary-delete path,
set `GRAPHAXE_NANOVG_UNSAFE_BASELINE=1` for a separate run (expected to fail), then
clear it. The program/shader reuse plan checks this driver's sequential shared
namespace allocation; it is not a cross-driver allocation guarantee. Native video,
sleep/wake, device reset and production recovery enablement remain separate.

`native_video_ownership` extends the physical recreation fixture with actual
scene-tree playback in all four native render paths, producer texture borrowing,
reused names, exact pixel recovery, live reset and external-source cleanup. Its
bounded frame waits do not imply synchronous production decode. A separate
live-context transport case checks deferred controls, playing intent, metadata,
muted audio-state reopening and listener cleanup. It requires C++ Windows and
the matching rebuilt Lime library with its owning-context texture-unlock guard;
see `docs/rendering/native-context-ownership.md` for the tested commit and hash.
This does not certify perceptual A/V sync, remote streams or audio-device loss.

`context_lifecycle` checks primary/secondary loss/restore callbacks, suspension,
abandoned open bundles, one generation advance and recovered texture/cache/text
pixels. It deliberately keeps the native GL context alive; its JSON explicitly
reports `physicalContextLoss:false`. For real browser context loss, run the GX
runtime suite's `ContextRestoreWebGlTest`. Neither test certifies native device loss
or sleep/wake; see `docs/rendering/context-recovery-validation-2026-11-06.md`.

`review.png` comes from the application's capture API, not desktop/window scraping.
Inspect the JSON result as well as the image; process exit or window appearance
alone is not a pass. The runner is not a perceptual A/V-sync test, a real device-loss
test, a sleep/wake test, a cross-driver certification or a Vulkan test.
