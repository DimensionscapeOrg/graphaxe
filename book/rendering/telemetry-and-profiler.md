# Telemetry And Profiler

Graphaxe telemetry is meant to be useful without becoming permanent code soup.

That is the guiding rule for the current system:

- telemetry must compile out cleanly when it is not requested
- runtime code should touch telemetry through narrow internal seams
- profiler transport and viewer concerns should stay outside normal app logic

This chapter describes how the current system works and what shape we are trying to preserve as it
grows.

## Compile-Time Gating First

Telemetry is opt-in through the `telemetry` define.

In practice that means:

- telemetry-only event types only exist in telemetry builds
- telemetry bootstrap code only exists in telemetry builds
- render provenance capture only exists in telemetry builds
- non-telemetry builds should not pay for telemetry state, record generation, or transport work

This is why Graphaxe still uses explicit `#if telemetry` at important seams. That is not an
accident. It is how we keep the non-telemetry path honest.

## Why Not Hide Everything Behind Macros?

Macros may become more useful later, especially for timing annotations such as `@:profile` or other
instrumentation helpers.

But today the main goal is not "telemetry should be invisible." The main goal is:

- no runtime overhead when telemetry is off
- no accidental expensive argument evaluation in non-telemetry builds
- a clear, maintainable pattern in hot renderer code

So the current architecture prefers:

- `#if telemetry` around genuinely expensive capture seams
- internal hook classes that provide real behavior in telemetry builds
- inline no-op hook implementations in non-telemetry builds

That gives us a cleaner renderer without pretending compile-time instrumentation can magically erase
every concern.

## The Hook Pattern

The core pattern is:

- hot engine classes keep a tiny telemetry seam
- the telemetry behavior lives in an internal helper
- the helper has a real implementation in telemetry builds
- the helper becomes an inline no-op implementation otherwise

Current examples include:

- `gx.rendering._internal.PainterTelemetryHooks`
- `gx.rendering._internal.BatchProcessorTelemetryHooks`
- `gx.runtime._internal.GraphaxeRuntimeTelemetryHooks`

This pattern matters because it lets us:

- keep telemetry logic cohesive
- avoid polluting the public API surface
- keep the engine code readable
- preserve zero-cost or near-zero-cost non-telemetry builds

## Public Surface vs Internal Plumbing

The runtime-facing public API is intentionally small:

- `runtime.telemetry`
- `gx.telemetry.RuntimeTelemetry`
- `gx.telemetry.RuntimeTelemetryBinding`

That public surface is for attaching telemetry outputs.

The lower-level machinery is internal:

- router/session lifecycle
- NDJSON serialization
- file and browser sinks
- bootstrap logic
- telemetry envelope records

Those live under `gx.telemetry._internal`.

This split is intentional. Applications should not need to know how Graphaxe routes telemetry
internally in order to use it.

## What Happens In A Telemetry Build

When Graphaxe is built with `telemetry`:

1. the runtime bootstraps telemetry automatically
2. telemetry-capable render frames emit `RenderTelemetryEvent.FRAME`
3. the runtime telemetry router can attach one or more sinks
4. those sinks export telemetry records for profiler tooling

The current system also samples expensive draw-call provenance instead of capturing it every single
frame, which keeps telemetry useful without crushing runtime performance.

## Render Telemetry Model

The render telemetry path is centered around Graphaxe-owned information, not generic browser or VM
profiling.

The most important record today is the per-frame render payload, which includes:

- draw calls
- quads
- texture uploads
- display objects drawn, and left out for being off the screen
- how long the graphics card took, where it can say
- renderer metrics
- update metrics
- optional draw-call groups with object provenance

Those draw-call groups are now represented internally with typed telemetry models rather than raw
anonymous `Dynamic` blobs:

- `RenderBatchSourceTelemetry`
- `RenderBatchGroupTelemetry`
- `RenderFrameTelemetryPayload`

That typing matters because the profiler view is not just showing counters anymore. It can inspect:

- each draw-call group
- the textures and material involved
- the contributing display-object tree for that group

## Using The Profiler

Add `--profiler` to `graphaxe build` or `graphaxe test`:

```bash
graphaxe test windows --profiler
graphaxe test html5 --profiler
```

That builds with the `telemetry` define, starts the profiler companion (a small local server), and opens the
viewer in your browser. The app connects to the companion by itself and streams live:

- native apps over TCP, to `tcp://127.0.0.1:17455`
- html5 apps over WebSocket, to `ws://127.0.0.1:17456/profiler`

The live link is built on the `crossbyte` haxelib, which the CLI adds to profiler builds only. Graphaxe
itself, and every build without `--profiler`, still depends on Lime alone.

For native targets the companion is compiled with hxcpp the first time you profile, which takes a minute or
two, and cached under Graphaxe's `.graphaxe/tools/profiler/companion`. Later runs reuse it until Graphaxe's
tool sources or Crossbyte change; `graphaxe rebuild tools` rebuilds it on demand. When it cannot be compiled
(no C++ toolchain), the CLI prints why and runs the companion on the Haxe interpreter instead, without
allocation tracking. html5 profiling always uses the interpreter companion, so it needs no C++ compiler.

`graphaxe profile windows` starts only the companion and viewer, for an app you launch yourself (from an
IDE, for example). Any telemetry build connects to a companion that is running, and keeps trying while none
is: you can start, stop and restart the companion while the app runs.

If a port is busy, the companion picks another for native apps and prints it. Start a native app with
`GRAPHAXE_PROFILER_URI=tcp://127.0.0.1:<port>`, or open an html5 app with
`?gxProfilerUri=ws://127.0.0.1:<port>/profiler`.

The companion writes everything it receives to `bin/telemetry/<target>/trace/live.ndjson`. That file is a
recording: load it into the viewer later with Load Sessions. To write a trace without the companion, set
`GRAPHAXE_TELEMETRY_FILE=<path>` before starting the app.

### What the viewer shows

The viewer is one screen, built around frames:

- **Frame strip** (top): one bar per frame, stacked by Graphaxe phase: update, scene, other render work,
  profiler overhead, GC, and the idle wait for the next frame. "Work" scales the bars to the time spent
  working (the default); "Frame time" shows whole frames against the 60 and 30 fps budgets. Frames over the
  30 fps budget are marked red in both. Drag to select frames, wheel to zoom, shift+wheel to pan; the minimap
  below covers the whole session.
- **Timeline** (middle): the selected frames in real time. Zones are drawn where they ran, nested by depth,
  with GPU time, draw calls, quads, texture uploads and heap as tracks on the same time axis. Wheel zooms, dragging
  pans, clicking a zone inspects it, double-click (or F) fits the selection.
- **Inspector** (right): the selection's frame times, how they split into phases, what the renderer did, and
  memory; or, with a zone focused, that zone across the selection.
- **Dock** (bottom): Zones (statistics), Hotspots (CPU functions, call tree and flame graph, for
  `--profiler-cpu` builds), Draw calls (a frame's batches, why they split, their textures and the display
  objects that fed them), Memory (heap and GC), Records, and System.

Draw-call detail is captured every 30th frame; turn on "Draw detail every frame" in the top bar to capture
it on every frame. Press `?` in the viewer for keyboard shortcuts, and drop a trace file on the page to open
it. Save writes the session as a trace (`.gxtrace.ndjson`) in the same format as `live.ndjson`.

### The graphics card's time

Zones time the processor. A frame can also be slow on the graphics card, where a screen-sized filter or
too many layers drawn over each other show up and nowhere else. **GPU time**, in the inspector and on the
timeline, is how long the card worked on each frame. It can be asked on Windows, on Linux and in Chromium
browsers; elsewhere it isn't shown. Times on a fast card are too small to compare when its clock is idling,
so make the scene heavy enough to keep it busy, or measure on the slowest card you mean to support.

### What memory is made of

The Memory tab's chart follows the program's memory frame by frame. Under it is what that memory is made of,
from a report the app makes after 30 frames and then every 300:

- the **whole program**, as the operating system counts it (Windows and Linux)
- the **Haxe heap** or the JavaScript heap, and how much of it is in use
- **font files** in memory, with the largest
- **pictures** kept in memory beside their textures
- **everything else**: the graphics driver, sounds and libraries
- the **largest textures** on the graphics card
- the **largest blocks of memory** (Windows). Each is usually one file or one picture, so a size you recognize
  often names it

### Zones

```haxe
import gx.telemetry.Profile;

class Physics
{
	static final ZONE_STEP:Int = Profile.zone("game.physics.step");

	public function step(dt:Float):Void
	{
		Profile.begin(ZONE_STEP);
		// ...
		Profile.end(ZONE_STEP);
	}
}
```

Zones are main-thread only and nest. Every `begin` needs an `end` with the same id; an unbalanced pair shows
up as a mismatch in the zones panel. Without `-D telemetry` every `Profile` call is empty and compiles away,
so zones can stay in shipping code.

### CPU sampling

```bash
graphaxe test windows --profiler-cpu
```

`--profiler-cpu` adds `telemetry_cpu` and hxcpp's `HXCPP_TELEMETRY` and `HXCPP_STACK_TRACE`. hxcpp then
samples the main thread's Haxe call stack every millisecond. Stack tracking slows the whole app down, so
compare relative costs between functions rather than absolute times, and use zones for precise timings.
Samples are 1 ms apart, so select a range of frames rather than a single one. Time spent outside Haxe code
(Lime's native loop, the GPU driver, waiting for vsync) appears as `(outside haxe)`.

When switching a project between `--profiler-cpu` and other builds, build with `-clean` once: hxcpp can reuse
objects compiled without stack tracking, and the link step then fails.

hxcpp samples every Haxe thread, but only the main thread hands its samples over. A thread you create
yourself keeps collecting samples for as long as it runs, so call `Profile.excludeCurrentThread()` first
thing on it. It is empty in every other build.

### Allocation tracking

With a `--profiler-cpu` build and the compiled companion, the Allocations option in the viewer records every
allocation on the main thread: its type, size and call stack, and when the GC frees it. The Memory tab then
lists allocations by type and by call stack for the selected frames, how many were allocated and freed,
and how many tracked objects were still live at the end. The profiler's own per-frame work is left out, so
what you see is your app's.

Tracking slows the app considerably, so switch it on for the frames you want to study. Once switched on it
can be paused but not fully switched off until the app restarts. A frame with more than about 200,000
allocations, or a GC that frees more than about 500,000 objects, keeps the first ones and reports the rest
as truncated; the live totals then start over from that frame. The option is greyed out when the companion
runs on the interpreter, which cannot keep up with an allocation stream.

### When something does not connect

- `The Graphaxe live profiler needs the crossbyte haxelib`: run `haxelib install crossbyte`.
- An html5 app does not appear: check that the companion printed `ws://127.0.0.1:17456`. Without a companion
  the browser console shows one failed WebSocket connection per retry; that is expected.
- A native app crashes at startup with `Could not find primitive lime_...`: Lime's native library is older
  than Lime's Haxe sources. Run `lime rebuild windows`.

## Build Ownership

Profiler and telemetry tooling should be built once at the framework level and cached there.

That is why the direction is:

- `graphaxe rebuild tools`
- `graphaxe setup`
- cached profiler assets in the Graphaxe repo/tool cache

and not:

- rebuilding a profiler into every project output
- copying viewer bundles into sample or user project bins by default

Telemetry belongs to the framework. Projects opt into it, but they do not own the profiler tool.

## Logging And Connection Lifecycle

For native profiling, the server side should be explicit about lifecycle state.

Even with polling or file-following, the profiler should still surface:

- viewer connected
- runtime connected
- viewer disconnected
- runtime disconnected

Those are operational lifecycle logs for the profiler/server terminal. They are not meant to spam
per-poll noise into telemetry output.

This matters because a profiler that silently sits there is hard to trust.

## Where This Will Likely Grow

Natural next steps:

- macro-assisted instrumentation (`@:profile` on a method) where zones by hand get repetitive
- JavaScript stack sampling through the Chrome DevTools Protocol
- GPU timer queries next to the CPU zones

The implementation plan and the reasoning behind the current design are in
`docs/profiler/built-in-profiler-design.md`.

## Tips

- Treat `telemetry` as a real build flavor, not as something to casually leave on everywhere.
- Keep expensive telemetry capture behind explicit compile-time or helper seams.
- Prefer the hook pattern over sprinkling profiler logic through hot engine code.
- Keep internal telemetry types internal unless applications genuinely need them.
- Document the architecture as it changes. Telemetry gets messy quickly if the intent is not written down.

For the broader metrics and capability story, also read
[Performance And Capabilities](performance-and-capabilities.md).
