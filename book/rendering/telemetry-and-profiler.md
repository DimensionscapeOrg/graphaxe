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

## Current Native Profiler Flow

The current built-in profiler flow is still early, but the shape is clear:

- one Graphaxe-owned profiler tool
- one local server
- one HTML-based viewer hosted by that tool
- native telemetry written in a way the profiler can follow safely

At the moment the native flow is file-follow based. That is a pragmatic early transport, not the
final word on telemetry.

Important detail:

- HTML viewer is still a good fit for the profiler UI
- per-project profiler bundles are not the long-term model
- profiler tooling should belong to Graphaxe, not to each user project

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

The current system is intentionally scoped around Graphaxe-owned instrumentation first.

That means the next natural expansions are things like:

- better typed telemetry payloads outside render frames too
- manual markers or scoped timing
- annotation or macro-assisted instrumentation where it really helps
- stronger native profiler transport than simple file-following

What Graphaxe is not trying to solve first is full VM/runtime introspection on every target. The
current focus is:

- draw calls
- batching behavior
- object provenance
- Graphaxe-owned frame/update metrics

That keeps the profiler grounded in problems the framework can actually solve well across targets.

## Tips

- Treat `telemetry` as a real build flavor, not as something to casually leave on everywhere.
- Keep expensive telemetry capture behind explicit compile-time or helper seams.
- Prefer the hook pattern over sprinkling profiler logic through hot engine code.
- Keep internal telemetry types internal unless applications genuinely need them.
- Document the architecture as it changes. Telemetry gets messy quickly if the intent is not written down.

For the broader metrics and capability story, also read
[Performance And Capabilities](performance-and-capabilities.md).
