# Troubleshooting And Diagnostics

Most Graphaxe problems stop feeling mysterious once you sort them into the right bucket.

The useful first question usually is not "what should we optimize?" It is:

- is the problem update-side or render-side?
- is this a capability mismatch or a logic bug?
- is the runtime faulted, or is the scene merely behaving badly?

Graphaxe already exposes enough diagnostics to answer those questions without guessing.

## Start With The Symptom, Not The Suspect

A very practical workflow is:

1. Describe the symptom in one sentence.
2. Turn on the smallest useful instrumentation.
3. Check the counter or capability query that matches that symptom.
4. Change one category of behavior at a time.

That sounds basic, but it is how you avoid spending two hours "optimizing rendering" when the real
problem is stale `ENTER_FRAME` listeners or a scene that never deactivated cleanly.

## Turn On The Smallest Useful Instrument

`FrameMetricsMode` is the first switch to remember:

- `OFF`
- `RENDER`
- `FULL`

Use:

- `RENDER` when you mainly need draw-call and batch visibility
- `FULL` when you need update timings too

The showcase project enables `FrameMetricsMode.FULL` in its project definition because it is
designed to surface runtime behavior during development.

You can also change the mode at runtime through `runtime.window.frameMetricsMode`, which is a nice
trick for debug menus and internal tools.

## The Fastest Sanity Check Is `StatsDisplay`

If you want immediate feedback without wiring a whole profiler flow, use `gx.core.StatsDisplay`.

```haxe
var stats = new StatsDisplay();
stats.x = stage.stageWidth - stats.width - 16.0;
stats.y = stage.stageHeight - stats.height - 16.0;
addChild(stats);
```

That gives you a small on-screen overlay driven by the live runtime.

- the overlay shows FPS, memory and draw calls (`2D calls`)
- `advanced_stats` builds add VRAM, batch counts (`s/m/a`: single, multi and array texture) and advanced blend counters
- `stats.compact = true` keeps only FPS and memory, and `stats.backgroundAlpha` sets how dark the panel is

That makes it a great first answer to "did this change obviously help or obviously hurt?"

### Extension metric providers

`StatsDisplay.addProvider(provider)` appends rows from `gx.core.IStatsProvider` without replacing
the built-in panel or introducing a dependency on an engine. `getRows()` returns single-line
`StatsRow` labels/formatted values at the normal half-second refresh. The panel expands vertically
for added rows; reuse a stable row array where practical. Null rows are skipped; multiline or null
labels/values are rejected. `removeProvider(provider)` removes the rows.

`setActive(active)` gates collection. An attached, visible panel activates its providers; hidden
ancestors/visibility changes deactivate them at the next panel frame, while stage removal,
provider removal and disposal release them immediately. Providers are caller-owned, and each
panel should have its own provider instance. Implementations must make activation idempotent.
Registration is duplicate-safe within a panel and order determines displayed row order.

For example, Graphaxe Engine supplies:

```haxe
var stats = new gx.core.StatsDisplay();
stats.addProvider(new gxe.rendering.StatsProvider3D(runtime));
addChild(stats);
```

The `2D calls` row counts core submissions, including render-view boundaries. It is not a
complete count of an extension renderer's internal GPU draws. Do not sum it blindly with
provider draws, which can describe overlapping work. `runtime.renderFrameIndex` identifies
main-stage rendering independently of detailed telemetry, allowing extensions to aggregate
multiple views and reset per-frame counters without scene-path collection.

## If The Frame Is Slow But Draw Calls Look Fine

This is usually an update-side problem, not a batching problem.

Check `runtime.lastUpdateMetrics`, especially:

- `totalUs`
- `jugglerUs`
- `enterFrameUs`
- `movieClipUs`
- `enterFrameListenerCount`
- `movieClipCount`

How to read that:

- high `enterFrameUs` plus a large listener count usually means too much per-frame object logic
- high `jugglerUs` usually means scene-local motion, tweens, delayed calls, or particle advancement
- high `movieClipUs` means timeline-style animation cost is becoming significant

This is where lifecycle discipline matters. A scene that is invisible but still advancing will often
show up here before it shows up anywhere else.

## If Draw Calls Jump Unexpectedly

Now you are in render-side territory.

Start with:

- `runtime.getDrawCallCount()`
- in a `telemetry` build, `drawCalls`, `quads` and `textureUploads` of `RenderTelemetryEvent.FRAME`
- `runtime.getBatchEnds()`, which says [why each draw was a draw of its own](../rendering/batching.md#what-usually-breaks-a-batch)

Then check the deeper batch shape:

- `getSingleTextureBatchDrawCallCount()`
- `getMultiTextureBatchDrawCallCount()`
- `getArrayTextureBatchDrawCallCount()`
- `getMeshBatchDrawCallCount()`
- `getTexturedQuadDrawCallCount()`
- `getMultiBatchPrioritySplitCount()`

Useful interpretations:

- lots of single-texture draws can mean atlas or texture-tree opportunities are being missed
- low multi-texture or array-texture batching on capable hardware can mean your texture strategy is
  not lining up with the runtime's real feature path
- rising `textureUploads` often means churn, not just scene complexity
- nontrivial `multiBatchPrioritySplitCount` means compatible content is still being split by batch
  priority rules

This is one of the best places to compare "what we thought would batch" against "what the runtime
actually submitted."

## If Offscreen Work Is Secretly Eating The Frame

Graphaxe is honest about offscreen cost. Use that.

The quickest counters are:

- `runtime.lastUpdateMetrics.offscreenPassCount`
- `runtime.lastUpdateMetrics.offscreenDrawCallCount`

They count what is drawn into render textures: `RenderTexture.draw(...)`, `flatten()`, `RenderView` and `Canvas`. They
start again at each update, so read them after the frame is drawn.

Filters and source caches are not in them. For those, build with `telemetry` and use the `rendererMetrics` of
`RenderTelemetryEvent.FRAME`:

- `framebufferSwitchCount`
- `renderTargetClearCount`
- `renderTargetTextureBindCount`

When those numbers climb, the usual suspects are:

- filters and filter chains
- large cached subtrees that keep rebuilding
- frequent flattening or rebaking
- explicit render-texture pipelines
- `RenderView` surfaces running continuously

A good Graphaxe debugging habit is to disable one whole class of offscreen feature at a time instead
of changing five tiny things at once.

## If A Feature Path Changes Across Machines

This is where capability queries matter more than intuition.

Prime the capability cache early:

```haxe
runtime.primeGraphicsCapabilities();

trace(runtime.getGraphicsProfileSummary());
trace(runtime.getResolvedGraphicsProfile());
trace(runtime.supportsTextureArrays());
trace(runtime.getTextureArraySupportReason());
trace(runtime.supportsParticleInstancing());
```

The most useful runtime queries here are:

- `getDetectedGraphicsProfile()`
- `getResolvedGraphicsProfile()`
- `getGraphicsProfileSummary()`
- `supportsTextureArrays()`
- `getTextureArraySupportReason()`
- `supportsParticleInstancing()`
- `getMaxBatchTextureSlots()`
- `getProfileTextureSlotCap()`
- `getReportedTextureSlots()`

That combination is especially important when you are building around:

- texture-array batching
- particle instancing
- packed texture families
- capability-sensitive batching strategies

The important Graphaxe mental model is that "supported by the hardware" and "resolved into the
active runtime policy" are related, but not identical.

## If Input Or Focus Feels Wrong

Before you debug gesture math, check the boring things first.

For pointer problems:

- is the object on stage?
- is it `visible` and `interactive`?
- is a parent using `interactiveChildren = false`?
- is a `clipRect` or mask excluding the hit area?
- is another child above it in the tree?

For keyboard problems:

- does the expected object actually own `stage.focus`?
- is a parent relying on bubbling from the focused child?
- did a previous screen keep stage-level listeners alive?

Input bugs in Graphaxe are often tree bugs or lifecycle bugs wearing an input costume.

## If Assets Seem Present But The Scene Is Still Wrong

Keep asset lifetime and display lifetime separate in your head.

Useful reminders:

- removing an `Image` does not evict its texture
- disposing a screen root does not automatically `release(...)` a bundle
- manually disposing an asset-manager-owned texture is usually the wrong fix

If content varies strangely by target, also treat it as a capability question:

- the asset manager chooses packed texture variants through the active render context
- the runtime profile and support queries help explain which path was actually usable

When a scene is misbehaving after a transition, always check both:

- did the screen prepare and pin what it needed?
- did the old screen release what it no longer owns?

## If The Runtime Faults

Graphaxe exposes a very useful failure boundary here.

`GraphaxeRuntime` tracks:

- `faulted`
- `fatalError`
- `fatalErrorPhase`

And it dispatches `UncaughtErrorEvent.UNCAUGHT_ERROR`.

```haxe
runtime.addEventListener(UncaughtErrorEvent.UNCAUGHT_ERROR, function(event)
{
	trace("Graphaxe runtime error during " + event.phase + ": " + event.error);
	event.handle(); // keep the runtime going
});
```

The phase is especially helpful because it immediately narrows the search:

- `STARTUP`
- `UPDATE`
- `RENDER`
- `INPUT`
- `RESIZE`
- `CONTEXT_LOSS`
- `CONTEXT_RESTORE`
- `HOST`

A listener that calls `event.handle()`, or `preventDefault()`, keeps the runtime going: `faulted` stays
`false`. `fatalError` and `fatalErrorPhase` tell of the first error all the same, handled or not.

When nobody handles the error, Graphaxe logs the details (to `graphaxe-runtime-errors.log` on native targets), shows an
error dialog, sets `faulted`, and throws the error again. A faulted runtime no longer
updates or draws. With the `graphaxe_nonblocking_uncaught_errors` define, Graphaxe only logs.

## Telemetry Is The Next Step, Not The First Step

Once local counters are not enough, Graphaxe has a real telemetry path.

With `-D telemetry`, the framework can emit per-frame `RenderTelemetryEvent.FRAME` data and route it
through `runtime.telemetry`.

`runtime.telemetry` is intentionally the small public facade. The heavier routing and bootstrap
machinery stays internal so the runtime API stays cleaner.

That is the right next move when:

- you need a longer trace than an on-screen overlay can provide
- you want to compare frames over time
- you are integrating with internal diagnostics tools

`graphaxe test <target> --profiler` builds with telemetry, starts the profiler and opens its viewer, on native targets and
html5. `graphaxe profile <target>` starts only the profiler. See
[Telemetry And Profiler](../rendering/telemetry-and-profiler.md).

## Practical Habits Worth Repeating

- Turn on `RENDER` metrics before guessing about batching.
- Move to `FULL` metrics when the frame is heavy but draw calls look normal.
- Add a `StatsDisplay` overlay early in effect-heavy prototypes.
- Prime graphics capabilities near startup in renderer-aware apps.
- Log the resolved graphics profile when capability-sensitive features matter.
- Treat input bugs as tree or lifecycle problems until proven otherwise.
- Check `faulted`, `fatalError`, and `fatalErrorPhase` immediately after uncaught runtime failures.

## The Main Thing To Remember

Graphaxe already gives you a strong debugging surface.

The trick is not memorizing every counter. The trick is building the habit of matching each symptom
to the right layer: update, render, capability, asset lifetime, input routing, or runtime faulting.
Once you do that, the framework becomes much easier to reason about under pressure.
