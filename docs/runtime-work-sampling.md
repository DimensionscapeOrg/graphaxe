# Optional runtime work sampling

`GraphaxeRuntime.workObserver:IRuntimeWorkObserver` supplies coarse CPU wall-work samples
without imposing resource scheduling or a frame-pacing policy on GX. Standalone GX leaves
the hook null and does not read the additional work-sampling clocks. Detailed telemetry is
not required.

- `renderStarting(updateMilliseconds, targetFrameRate)` reports accumulated work inside
  `advanceTime` since the last main render: input, enter-frame listeners, movie clips and
  scheduler. Simulation delta is not work duration. Observer replacement resets accumulation;
  installation during an update cannot manufacture an epoch-sized sample.
- A positive target is the explicitly configured frame rate, not the observed callback rate.
  Inherited or uncapped pacing reports zero. Host callbacks, sleeping, vsync intervals and
  background throttling are not a source of available CPU time.
- `renderCompleted(cpuMilliseconds, successful)` measures the main runtime render scope,
  excluding the wall duration of painter and runtime-AA `context.endFrame` calls. That scope
  can submit/present/wait, so it is deliberately excluded. Work within other driver calls
  remains counted conservatively. This is not GPU execution timing or a hard frame deadline.
- Capture/offscreen entry points do not emit main-render callbacks. Nested work performed
  inside a main render is part of that render; nested painter end-frame calls are excluded too.
- Failed main renders invalidate the sample through `successful=false`. Observers must not
  throw or recursively render. Install higher-level observers before GXE attachment; GXE
  chains/restores the previous observer rather than replacing caller policy permanently.

GXE consumes this mechanism in its default engine asset residency policy. GX does not
infer headroom, allocate asset generations, or discover OS/VRAM pressure through this hook.

Verification: `tests/RuntimeWorkSmoke.hx` uses a Neko-only duck-typed context with a deliberate
six-millisecond end-frame wait. It checks exclusion, null-hook behavior, offscreen separation,
simulation-time independence, mid-update installation and uncapped targets. HTML5 compilation
checks the same API; this fixture is not a native GPU performance benchmark.
