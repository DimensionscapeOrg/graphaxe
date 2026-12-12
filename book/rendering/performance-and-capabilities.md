# Performance And Capabilities

Graphaxe gives you real counters for both rendering and update work. Use them.

That is the big message of this chapter. The framework already exposes the data you need to answer
questions like:

- are batches fragmenting?
- are filters causing too many offscreen passes?
- is the time going into juggler work, movie clips, or draw submission?
- does this machine actually support the texture strategy I planned around?

## Turn Metrics On Deliberately

`FrameMetricsMode` controls how much profiling work Graphaxe performs:

- `OFF`
- `RENDER`
- `FULL`

Use:

- `RENDER` as a sensible default during development
- `FULL` when you need update timings too

The showcase sample uses `FrameMetricsMode.FULL` because it is meant to surface renderer and update
behavior clearly.

You can also switch this at runtime through `runtime.window.frameMetricsMode`, which is a practical
debug-menu lever in larger apps.

## A Very Fast Overlay: `StatsDisplay`

If you want immediate visual feedback, Graphaxe already ships a small runtime overlay:

```haxe
var stats = new StatsDisplay();
addChild(stats);
```

The showcase native relay window uses exactly this approach.

- the overlay shows FPS, memory and draw calls
- `advanced_stats` builds add VRAM, single-, multi- and array-texture batch counts, and advanced blend
  counters
- `compact = true` leaves only FPS and memory, `backgroundAlpha` fades its panel, and `addProvider(...)`
  adds rows of your own

That makes `StatsDisplay` a great first pass while a scene is still being shaped.

## What You Get From `RenderStats`

`GraphaxeRuntime.render(...)` returns `RenderStats`.

The most useful top-level counters are:

- `drawCalls`
- `quads`
- `textureUploads`
- `drawnObjects` and `skippedObjects`: the display objects that were drawn, and those
  [left out for being off the screen](../display/display-tree.md#only-what-is-on-the-screen-is-drawn)
- `batchEnds`: [why each draw was a draw of its own](batching.md#what-usually-breaks-a-batch)
- `rendererMetrics`

And `rendererMetrics` gives the deeper detail you usually want when tuning batching or submission
cost, including:

- single-texture, multi-texture, and array-texture batch counts
- texture binds
- framebuffer switches
- render-target clears
- upload bytes
- scene build and submission timings

This is enough to tell whether a change helped or simply moved cost around.

## Update Metrics

`GraphaxeRuntime.lastUpdateMetrics` captures update-side timing when metrics are enabled.

The fields that matter most are:

- `totalUs`
- `enterFrameUs`
- `movieClipUs`
- `jugglerUs`
- `movieClipCount`
- `enterFrameListenerCount`
- `offscreenPassCount`
- `offscreenDrawCallCount`

That gives you a very practical split:

- display-list update work
- movie-clip work
- juggler and scheduler work
- offscreen rendering work

## Telemetry For External Profilers

If the build uses `-D telemetry`, Graphaxe can emit one telemetry event per rendered frame and can
route that data through built-in sinks.

That path includes:

- `RenderTelemetryEvent.FRAME`
- `runtime.telemetry`

`runtime.telemetry` is the runtime-facing telemetry facade. Sink wiring lives there, while routing,
session lifecycle, and host bootstrap plumbing stay internal to Graphaxe.

This is especially useful when you want:

- NDJSON traces on native targets
- browser-side live profiling on HTML5
- integration with external tooling

For how this is compiled, routed, and kept out of non-telemetry builds, read
[Telemetry And Profiler](telemetry-and-profiler.md).

## The Built-In Profiler Workflow

Graphaxe also has a profiler workflow in the CLI:

```bash
graphaxe build windows --profiler
graphaxe test windows --profiler
graphaxe profile windows
```

This is one of the nicest quality-of-life features in the tooling because it turns telemetry from
"something we could wire up later" into "something we can actually use while iterating."

It works for native and HTML5 targets. Only `--profiler-cpu` needs a native one. See
[Using The Profiler](telemetry-and-profiler.md#using-the-profiler).

## Useful Runtime Queries

The runtime exposes a lot of practical helpers, including:

- `getDrawCallCount()`
- `getGPUBackend()`
- `getMaxTextureSize()`
- `getMaxBatchTextureSlots()`
- `getProfileTextureSlotCap()`
- `supportsTextureArrays()`
- `supportsPackedTextureFamily(...)`
- `supportsParticleInstancing()`
- `getDetectedGraphicsProfile()`
- `getResolvedGraphicsProfile()`
- `getGraphicsProfileSummary()`
- `getTextureArraySupportReason()`

These are exactly the kinds of questions larger apps end up asking at startup.

For a screenshot, `runtime.capture()` gives the stage as a `BitmapData`.

They also matter for effect-heavy scenes. If you are leaning on multi-variant particle systems, the
combination of `supportsParticleInstancing()`, `supportsTextureArrays()`, and
`getMaxBatchTextureSlots()` tells you a lot about which rendering path is realistically available.

## Prime Capability Detection Early

`primeGraphicsCapabilities()` forces the runtime to probe and cache the important renderer
capability summaries early.

This is a good idea when:

- the app chooses rendering features up front
- you want capability information visible before building heavy scenes
- you want clearer logs and debugging during startup

The showcase root does this immediately, which is a good model for renderer-aware apps.

## Graphics Profiles

`GraphicsProfile` is Graphaxe's public hardware contract.

That matters because it is more meaningful than just asking "how many texture slots are there?"
The profile reflects:

- the exposed GL surface family
- validated renderer features
- important hardware limits

If your content strategy depends on texture arrays, advanced batching, or other capability-sensitive
paths, check the resolved profile and the raw support queries together.

## Practical Performance Strategy

Watch `drawCalls` and the batch counters when:

- scene complexity grows
- material or shader state changes frequently
- you suspect texture strategy is fragmenting batches

Watch `offscreenPassCount` when:

- using filters heavily
- flattening large subtrees
- source-caching lots of UI
- drawing into render textures

Watch `jugglerUs`, `movieClipUs`, and `enterFrameUs` when:

- the frame is heavy even though draw calls look stable
- animation logic or scene updates are getting expensive

## Slow Graphics Cards, And Smooth Edges

Where the graphics card is what's slow, draw the stage smaller. Where it has time to spare, smooth its
edges:

```haxe
runtime.renderScale = 0.75;      // 0.25 to 1: the stage is drawn smaller and stretched
hud.nativeResolution = true;     // this layer stays sharp
runtime.antialiasMode = AntialiasMode.MSAA(4); // or FXAA(FXAAQuality.HIGH), SMAA(SMAAQuality.HIGH), OFF
```

What has `nativeResolution` is drawn over the finished scene, above everything else, so set it on a whole
layer such as a HUD, not on one field in the middle of a scene.

## Idle Windows: Skip Unchanged Frames

By default a window draws and presents every frame, even when nothing on screen changed. For apps that are
mostly still (tools, editors, chat clients) that is wasted work: a desktop chat window measured about a
quarter of a CPU core while idle. Turn on `runtime.skipUnchangedFrames` and Graphaxe draws a frame only when
the stage was invalidated, a render texture was drawn, or the window was exposed, restored, resized or
focused; otherwise it leaves the last frame on screen. Updates, timers, tweens and input still run every
frame, so anything that changes the display list still shows on the next frame. As a safety net a frame is
presented at least every `runtime.unchangedFrameKeepAlive` seconds (1 by default). Call
`runtime.requestPresent()` when something outside the display list changes what should be on screen.

In the chat window above, idle CPU dropped from about 22% to under 5% of a core.

What is left is the main loop itself: updates, timers and event polling still run at the frame rate. Set
`runtime.idleFrameRate` (10, say) and the application drops to that rate once the window has had no input
for `runtime.idleFrameRateDelay` seconds (1 by default) and nothing is animating. A change presented on
back-to-back frames counts as an animation; a caret blink or a clock that changes a few times a second does
not. Input, `requestPresent()` or an animation restores the full rate at once: raising Lime's frame rate
makes the next frame due immediately, so a woken window answers without waiting out an idle frame. Timers
and work polled from the main loop run at the idle rate while it lasts. Lime's frame rate belongs to the
application, so only the main window's runtime paces it.

In the same chat window this took idle CPU from 3-4% to under 1% of a core.

## Real Optimization Levers

In this codebase, the biggest levers tend to be:

- keep materials and shader state batch-compatible
- choose the right texture strategy for the actual hardware contract
- keep particle variant counts aligned with the hardware path you actually have
- use caching only for subtrees that are expensive and stable enough
- keep offscreen work intentional
- separate update cost from render cost before optimizing blindly

## Tips

- Turn metrics on before guessing.
- Compare before-and-after counters every time you change batching or caching strategy.
- Prime capabilities early in feature-rich apps.
- Use telemetry while the project is still growing, not only after performance is already a crisis.

For a symptom-driven debugging workflow, read
[Troubleshooting And Diagnostics](../runtime/troubleshooting-and-diagnostics.md).
