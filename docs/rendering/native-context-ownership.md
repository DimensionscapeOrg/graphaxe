# Native GL resource ownership

## Loss-time contract

Lime registers native GL wrappers by resource type and numeric name. Dropping a
wrapper can queue that name for deletion by a later GL call. A replacement context
can reuse the number before that queue drains. Ordinary cache invalidation is not
a safe substitute for loss-time ownership cleanup.

`gx._internal.lime.rendering.NativeGLResources` provides the native-only ownership
primitive. It does not select a renderer, allocate storage or issue GL commands.

- Add each resource allocated by the owner, with its `GLObjectType`. Borrowed
  binding snapshots, Lime video frames and other owners' resources do not belong
  in the set. Duplicate additions are idempotent.
- Keep the set alive for that generation. Its references prevent early GC from
  queuing deletions while the resource still belongs to the owner.
- After normal explicit deletion, remove the wrapper from the set.
  The renderer's `GLResourceOwner` adapter uses `retire()` to remove it and make
  outstanding aliases inert after the driver deletion succeeds.
- After the namespace is lost, call `abandon()` **before replacement allocations
  are registered**. It deregisters native finalizers, zeros old wrapper IDs and
  releases their internal references. Held aliases cannot address reused names.
- Abandonment is idempotent. A conflicting replacement registration rejects the
  entire operation before mutation; late cleanup must not erase its registry
  entry. It cannot undo deletion requests already queued before ownership began.

Registry results are converted to typed `GLObject` values before identity checks;
on C++, the raw CFFI `cpp.Object` return is not an interchangeable comparison operand.

## Verified foundation, not full renderer recovery

The opt-in C++ Windows `native_context_ownership` scenario creates unshared WGL
contexts on the existing window DC. It destroys the original test context,
abandons its ownership set while **no context is current**, then creates a new
test context and deliberately allocates the same numbers. The application's
original context remains alive and is restored afterward. No SDL or Lime source,
driver settings or desktop configuration is changed.

Verified on 2026-11-06 with Haxe 4.3.7, the Lime 8.4.0 source checkout at
`efcde1f6823bcb0af081bd915728d654e4008ed0` and its current Windows64 `lime.ndll`,
the isolated libhxcpp 6.0.0 QA runtime and Windows x64 / NVIDIA RTX 5070:

- With abandonment omitted: **42 failed checks**, three actual namespace
  replacements, 21 deliberately reused names. Old aliases and registrations
  remain. This intentionally broken baseline exits with failure.
- With abandonment enabled: **204 checks pass** across buffers, textures,
  framebuffers, renderbuffers, programs, shaders and VAOs. Coverage includes
  duplicate addition, rejection of borrowed handles, atomic rejection of late
  abandonment, explicit retirement, old-alias invalidation, registry identity
  after GC and survival of the application's foreign texture.
- Existing native binding ownership: **174 checks pass**. Live-context host
  lifecycle: **31 checks pass**, still explicitly `physicalContextLoss:false`.
- Browser runtime: **308,251 successes**, zero errors/failures, one ignored test.

The test's `physicalContextLoss:true` certifies destruction of its isolated native
contexts, **not** a GPU reset, sleep/wake recovery or full GX/GXE scene recovery.
Application-owned capture confirms the host still renders after the probes.

## GX renderer integration

All seven allocation/deletion types in `GLRenderContext` now pass through its
`GLResourceOwner` owner, including retained geometry, standalone mesh buffers, probes,
temporary render targets, shader failure cleanup and GX-owned video composition
surfaces. Borrowed binding snapshots and Lime decoder textures are not adopted.
The browser adapter inlines the existing GL calls without a native ownership map.

Normal invalidation/disposal deletes remaining owned native storage, including
base buffers/programs previously only dropped from caches, and makes external
aliases inert. A mesh retains its originating owner for explicit disposal;
resetting a generation cannot delete a newly reused ID through its old handles.
Native default-VAO retirement includes all owned buffers. Resource owners and
individual meshes still need their ordinary explicit disposal; ownership is not
a replacement for that lifecycle.

The private native abandonment path clears registered GX names and CPU caches
without GL calls. **Production native `abandonContext()` still returns false**:
the test enables that private path only in an opt-in subclass. The native
ownership path now also abandons the matching NanoVG cache, as covered below;
the original GX-only fixture does not draw Canvas content.

`native_renderer_ownership` adds **5,865 passing checks**, three actual WGL context
replacements and **63 reused GX resource IDs**. It checks exact texture/source-cache/
glyph/standalone-mesh pixels, one generation increment, registry and GPU-storage
survival after GC, immediate mesh-buffer retirement, normal context disposal and
failed texture-upload cleanup/retry. It reserves separate raw names around the
surviving host's registry entries; it does not reset that host or the GPU driver.
Its JSON labels the scope as GX-owned resources, excluding NanoVG, GXE and native
video producers. The original 204-check ownership test also still passes.

The final C++ native matrix passes binding ownership 174, lifecycle 31, retirement
115, renderer chain 2,094, geometry layout 559, vertex attributes 2,220, submission
364, target failures 68, target lifetime 109, copy lifetime 56, capability probing
976 and video composition 640 checks. All eight native video profiles pass 1,037
checks including the host's capture pixels. HL compilation succeeds; no new HL
physical-context-recreation run is claimed. Browser runtime still passes 308,251
successes with zero errors/failures and one ignored test.
GXE's real WebGL recovery extension now passes 158 checks. Its Neko recovery,
renderer lifecycle, batch-warmup and publication smoke tests pass 140/11/38/144
checks respectively; these compatibility runs do not certify native 3D recovery.

## GXE 3D integration

`gx.rendering.GLResourceOwner` is now a reusable lower-level public helper instead
of a private GX renderer implementation type. Allocation/deletion methods inline
ordinary GL calls on browsers; the native-only `dispose`, `abandon` and `buffers`
operations manage Lime's wrapper/finalizer hazard. This is explicit ownership,
not automatic residency or batching policy. Native bulk disposal unbinds a current
owned program before deletion so a later state snapshot cannot borrow a
pending-deleted program. Foreign current programs are preserved.

The runtime supplies two non-bubbling lifecycle notifications to external owners:

- `Event.CONTEXT_LOST`: after GPU work is suspended, before backend abandonment
  and replacement allocations. Listeners may perform CPU-only abandonment, never
  GL calls or window activation. Repeated loss signals do not redispatch it.
- `Event.CONTEXT_INVALIDATING`: before a live reset or runtime disposal. Listeners
  release normally against the owning current context. It is not sent at loss.

Listeners must not suppress delivery to other resource owners. A thrown loss-time
cleanup error follows the host's existing `contextLoss` error boundary and leaves
the runtime suspended; restoration is rejected rather than resuming with stale
handles. This does not certify recovery from failed cleanup.

`Basic3DRenderer` uses the shared owner for shader programs, temporary shader
objects, cached vertex/index buffers, fallback buffers and instance data. It
subscribes on adoption, abandons names and cache/budget bookkeeping immediately at
loss, and rebuilds lazily when its unchanged view redraws. Explicit model-shader
preparation and automatic warmup refuse lost contexts. Live resets delete storage
normally, remove subscriptions until readoption, and preserve the CPU staging
association for memory inspection. Disposal removes subscriptions and preserves
caller-owned textures/source geometry. Shader-source and program-link exceptions
retire partial allocations and allow retry.

The C++ `engine_context_ownership` extension passes **6,108 checks** across three
real WGL namespace replacements, with **91 reused GX/GXE IDs**. It uses the same
GX fixture/driver, adds visible instanced `Mesh3D` geometry to its offscreen
`View3D`, verifies nonblank 3D output and exact whole-scene pixel parity, and checks
GPU storage plus registry identity after GC. It also exercises a live reset with
an owned program deliberately left current, actual storage deletion, shader
failure/retry and listener cleanup. Disposing an already-abandoned second renderer
is checked with GL queries/deletions forbidden, without removing the first
renderer's subscriptions. The fixture clears the fallback `Window.current`
while its separate WGL context is active, so explicit warmup cannot accidentally
activate the application's surviving host context.

Native GXE lifecycle and geometry-residency tests pass **27,701 / 129,120 checks**.
GX's 5,865/204-check native ownership tests and the renderer/video regression
matrix still pass, including eight real-file video profiles and host capture.
GX browser runtime passes **308,269 successes**, zero errors/failures, one ignored
test, including lifecycle ordering, duplicate loss, live invalidation/disposal and
failed-cleanup guards. GXE's actual WebGL loss extension also remains passing.

## Window-close ownership regression

Closing a 2D-only GXE game reproduced `Release 3D resources with their owning
window current.` in all four primary/secondary and current/inactive close-path
cases. `GameApplication` includes a default empty 3D view; no 3D shaders need to
be compiled for its renderer to subscribe to runtime lifecycle notifications.
The window wrapper was detached/unregistered before those notifications ran.

Primary and secondary teardown now activate the owner, release the runtime and
device while its window identity remains available, then unregister it and
activate any survivor. The renderer's owning-context guard is unchanged.
`engine_window_close` passes 24 checks on a live GL context; browser lifecycle
coverage passes 308,313 successes with zero errors/failures. Native renderer,
context-recreation and video regressions also pass. This validates close paths,
not automated OS close gestures or new device-loss scenarios.

## NanoVG and Canvas integration

NanoVG owns raw GL names, not Lime wrappers. Its bridge now has a CPU-only
`abandon` operation: clear backend names, then use NanoVG's existing destructor
to free font/path/image bookkeeping without calling GL. Ordinary live teardown
still deletes its owned GPU storage and preserves `IMAGE_NODELETE` imports.
The vendored NanoVG sources are unchanged.

Canvas caches are keyed by the actual `GLRenderContext`, not a window ID or a
global fallback bucket. Device invalidation/disposal releases only that cache;
loss abandons only that cache. Removing the last Canvas no longer deletes other
windows' resources. The unused process-global texture-drawing helper was removed
after checking its call sites. No production path called it.

Canvas surfaces now track texture generations and replay unchanged commands
after a generation change. Pending geometry is flushed before the recovery-only
offscreen replay; ordinary Canvas presentation remains batched. The existing
render-target object is reused without pretending its lost pixels survived.

The C++ Windows `nanovg_ownership` scenario passes **2,947 checks**, three actual
WGL replacements and **51 deliberately reused NanoVG names**. It covers CPU
abandonment with no current context, repeated cleanup, late native abandonment
with replacement names already live, exact rectangle/circle pixel parity without
editing commands, live invalidation, borrowed textures, Canvas/device disposal,
GC/registry survival and an unrelated live host's NanoVG storage. Raw-name
inspection is compiled only into the opt-in native test build. The intentionally
unsafe ordinary-delete variant fails **27 checks**, confirming the fixture
detects reused-name deletion. Its program/shader allocation plan respects their
shared namespace; generated-but-unbound buffers/VAOs are not treated as live
host storage.

GX's browser suite passes **308,315 successes**, zero errors/failures, one ignored
test. GXE's actual WebGL recovery extension passes **160 checks** with Canvas in
the shared scene. Native GX/GXE ownership, renderer lifecycle, window-close,
binding, callback lifecycle, renderer-chain and all eight video profiles remain
green, including video host-capture pixels. HL compilation succeeds; no new HL
runtime or physical-recreation coverage is claimed.

## Native video integration

Scene-tree `Video` now associates its `NativeVideo` producer with the drawing
runtime. Loss/live-invalidation notifications immediately invalidate borrowed
frames and close the Lime session, before replacement allocations. They do not
activate windows or adopt/delete decoder-owned textures through GX. The source,
position, playback intent, natural dimensions and sound transform remain as CPU
state. The next draw reopens lazily; pause/seek/stop/play during suspension update
that state without reopening. Explicit unload/disposal clears pending recovery
and subscriptions. Runtime disposal retires playback but does not take ownership
of an externally attached source. Detached low-level renderer calls retain the
existing generation-reopen fallback; their caller supplies the context lifecycle.

The C++ Windows `native_video_ownership` scenario extends the existing physical
recreation fixture, with bounded waits for asynchronous real-file frames. It
passes **23,772 checks** across native RGBA textures, CPU RGBA upload, direct YUV
and GPU composition: **12 actual context replacements**, **282 reused GX/video
names**, exact whole-scene pixel parity, producer borrowing without finalizer
adoption, paused position/gain/pan preservation, live reset and external-source
disposal. An additional 11-check transport case covers playing intent, metadata,
commands during suspension, muted audio-source reopening and listener cleanup;
that transport case keeps the context alive and is explicitly labelled as such.
The pre-fix adapter fails 32 lifecycle checks: frames/sessions remain at loss,
live invalidation and runtime disposal. That baseline did not demonstrate a
deleted replacement texture, and is not reported as such.

Native source review also found that Media Foundation's texture-unlock path did
not check its owning WGL context, unlike its deletion path. Lime commit
`9b617a837991119cd4dcdd3831074254ffeb18fb` adds that guard. The recreated-context
and regression tests use its rebuilt Windows64 `lime.ndll`, SHA-256
`64a0279e04f5b768bc04e6546bd3a7918e6611e6720de50ce9638a155a090730`.
The local build overrides `STAGEWEBVIEW_PATH` and `NATIVE_DESKTOP_PATH` to their
current GitHub checkouts; no haxelib registrations were changed. The NanoVG
fixture's Windows headers are now confined to its C++ translation unit, avoiding
macro leakage into generated OpenAL headers when the video transport test is linked.

Native renderer/GXE ownership, lifecycle, window-close, NanoVG, binding and
renderer-chain tests pass again. All eight real-file playback profiles and host
capture pixels pass. GX browser coverage remains green at 308,315 successes;
HL compilation succeeds. This is not a perceptual A/V-sync, remote-stream,
HL-runtime, cross-platform, sleep/wake or audio-device-loss certification.

## Combined producer validation

`engine_combined_recovery` composes the existing GXE and native-video extensions
in GX's physical recreation fixture, without a second WGL driver or production
renderer path. One 96x64 scene contains normal textures, source-cached 2D content,
glyph text, standalone mesh buffers, four textured/instanced `Mesh3D` nodes in an
unchanged offscreen `View3D`, a NanoVG Canvas, two generated Button skins (atlas
and paged-atlas themes), and real native video. The video extension accepts a
test layout rather than overlapping the 3D view.

The C++ Windows run passes **26,063 checks**: four video paths, **12 actual WGL
context replacements**, **598 reused GX/GXE/NanoVG/video names**, exact whole-scene
pixel recovery, ordinary live reset, listener cleanup and explicit disposal.
After each restore/reset, the video clock advances and another real frame is
decoded before the fixture pauses/seeks back to its deterministic comparison
position. Baseline and first-restored scene captures are made by the application;
the native-RGBA PNGs are byte-identical. The normal host still draws its PASS
frame afterward. Theme cache checks confirm actual atlas/paged backings, not
fallback skins. No ship artwork or game/server state is used.

The shared allocator now respects GL's combined program/shader namespace when
forcing reuse, including NanoVG's raw shader names. This is a driver-checked
fixture assumption, not a production allocation policy. The other resource
types retain their independent namespaces. An intentionally hidden-Canvas
control fails **12 whole-scene pixel checks** while the other producers recover;
it hides presentation only, without manufacturing invalid GPU handles.

The rerun matrix passes: native primitive ownership 204, GX renderer ownership
5,859, GXE 3D ownership 6,102, renderer lifecycle 27,701, geometry residency
129,120, window close 24, NanoVG 2,947, native video 23,748, binding 174, live-context
callbacks 31 and renderer chain 2,094 checks. Ownership fixture totals changed
with the corrected shared-namespace allocation plan. All eight real-file playback
profiles and host video pixels remain passing. GX browser coverage passes
308,321 successes, zero errors/failures, one ignored test; the GXE WebGL recovery
extension passes 160. HL compilation succeeds; the combined native fixture is
C++ Windows only. The matching Lime library/guard provenance above is unchanged.

No production renderer change was required by this combined pass. The private
native abandonment path passes the integration gate on the tested Windows/driver
and Lime build. That does not establish a safe default for older Lime binaries,
other native platforms, arbitrary external GL producers, remote streams, real
driver resets or sleep/wake. The fixture recreates isolated contexts on the
window DC, not the SDL host's own window/context.

## Integration still required

### Actual SDL host validation (2026-11-07)

GXE's opt-in `EngineSdlHostRecoveryMain` now passes **222 checks** through a real
primary GraphaxeApplication window and a secondary gx.runtime.Window: three
whole-share-group losses, **six actual SDL GL context destructions/recreations**,
exact texture/cache/text/NanoVG/3D scene pixels, one generation advance per loss,
and actual secondary/primary native close calls. The primary keeps rendering
after the secondary closes. These are not isolated WGL contexts on a borrowed DC.

The live-window/close control passes 12 checks without destroying any context.
Omitting only the secondary loss callback produces 29 expected errors and stops
before any replacement allocation. No overlapping numeric owned names occurred
on this driver; the fixture records overlaps rather than reserving names to hide
them. This does not certify collision handling on other drivers.

Lime's `LIME_CONTEXT_RECOVERY_TESTS` build flag exposes a test-only primitive that
uses SDLWindow's own context storage and creation routine. Its isolated ndll was
built from Lime `3f43c1b56` plus the test-hook changes, SHA-256
`74C979B96C11DEF88FCD2B09DA85D870DE2D3201AB7DAB1102F65C47A1E78924`.
The installed ndll was not replaced (its hash remained
`4A8F3C11C283E221B16CFE9B55F484986C82A67C431DD91C24AA530ADEA7E499`).
See GXE's `tests/native/sdl-host-recovery.md` for reproduction.

The fixture still uses a private test adapter for native abandonment and injects
notifications into the real host listeners. It reconstructs Lime's Haxe context
wrappers itself: Lime's ordinary native reset handler currently clears them at
loss but dispatches restore without rebuilding them. Automatic host restoration
therefore remains an integration requirement, not a tested production feature.
This pass destroys all contexts in the shared group. Losing just one SDL context
while shared storage survives needs a separate retirement/recovery policy; it
cannot be assumed equivalent to whole-group namespace loss. Multiwindow native
video, actual sleep/wake and driver-reset detection are not certified here.

The primitive is deliberately not yet used to enable native
`GLRenderContext.abandonContext()`. Its restore-time fallback is unchanged.

1. Roll out native recovery only with a verified dependency contract for Lime's
   required guard; do not silently enable it for older native binaries.
2. Complete automatic Lime context-wrapper restoration and distinguish whole-group
   loss from one-window loss with surviving shared storage. The injected real-SDL
   primary/secondary path above is now validated; coordinate sleep/wake before
   broadening the default. Driver reset and other native platforms remain separate.

Ownership bookkeeping belongs on allocation and retirement paths, not per draw.
This mechanism supplies GX's lower-level ownership contract; it imposes no GXE
asset-residency or automatic-batching policy on GX users.
