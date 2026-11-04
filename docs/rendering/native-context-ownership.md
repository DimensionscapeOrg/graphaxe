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

## Integration still required

The primitive is deliberately not yet used to enable native
`GLRenderContext.abandonContext()`. Its restore-time fallback is unchanged.

1. Combine GXE, NanoVG and native-video producers in one physical recreation
   scene. Separate passing producer fixtures do not certify their joint lifecycle.
2. Evaluate native recovery enablement only after that combined pass, with the
   required Lime guard present. Coordinate a real sleep/wake run separately.

Ownership bookkeeping belongs on allocation and retirement paths, not per draw.
This mechanism supplies GX's lower-level ownership contract; it imposes no GXE
asset-residency or automatic-batching policy on GX users.
