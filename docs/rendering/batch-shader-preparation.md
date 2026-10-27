# Standard batch shader preparation

GX keeps lazy shader creation as its default. A caller that knows the next scene's
standard 2D batch requirements can use the optional
`gx.rendering.IBatchShaderPreparationContext` capability. It does not extend the
mandatory `RenderContext` contract or impose an engine scheduling policy.

`BatchShaderVariant` describes a transport and its required sampler count:

| Mode | Samplers |
| --- | --- |
| `SINGLE` | 1 |
| `MULTI_SAMPLER` | Required count, at least 2 |
| `TEXTURE_ARRAY` | 1 array |
| `MULTI_ARRAY_SAMPLER` | Required array count, at least 2 |

Descriptions are immutable, validated and independent of native program handles.
They do not describe SDF text, custom materials, filters, render-target presentation
or 3D shaders. Keys retain the requested count, independently of how the backend
stores compatible programs.

The GL backend groups the two multi-sampler transports into capacities 2, 4, 8,
and so on, capped at the active texture-slot limit. With an eight-slot limit,
requests for three and four samplers share a four-sampler program; five through
eight share an eight-sampler program. With a six-slot limit, five and six share
a six-sampler terminal program. Preparing three does not prepare two. Readiness
still checks the request's transport and capability limits before cache lookup;
a wider cached program cannot make an unsupported request ready.

This reduces duplicate built-in programs without adding an automatic warmup policy.
Single-texture, single-array, standalone quad, custom-material, particle and
Vulkan paths are unchanged by this preparation capability. Draws still submit only their live textures. Unused
sampler uniforms alias valid unit zero after narrower draws or render-state
invalidation, avoiding stale units from previous wider batches. Stable widths
do not repeat those unused-uniform resets.

Built-in SDF/MSDF multi-sampler draws also reuse compatible capacity buckets
internally, while preserving their effect and source-sampling contracts. This does
not add SDF descriptions to `BatchShaderVariant`. SDF/filter preparation uses the
separate optional [UI shader capability](ui-shader-preparation.md).
See [UI shader reuse validation](ui-shader-reuse-validation-2026-11-03.md) for the
separate lazy-path changes and pixel controls.

Rich texture-pressure observations carry `TextureBatchCapabilities.standardBatchShaders`.
The batcher sets this only for the exact standard `Material` path; SDF/custom paths
do not inherit it. The constructor defaults this fact to false for existing/custom
observers. It identifies a shader contract, not a request to compile or a GX
publication policy. An engine may use ordered evidence to forecast exact standard
variants for its own proposed texture replacements.

## Query and prepare

Check for the optional interface before using it. The Lime GL implementation
supports this capability, including its WebGL path; Vulkan has no adapter here.
Readiness/support queries inspect existing metadata without initializing GL,
compiling, uploading, drawing or querying native driver state.
`isBatchShaderPreparationAvailable()` is false before normal initialization has
established backend capabilities. This is not evidence of unsupported hardware.

```haxe
var context = runtime.context;
if (Std.isOfType(context, IBatchShaderPreparationContext)) {
    var preparation:IBatchShaderPreparationContext = cast context;
    var variant = new BatchShaderVariant(TextureBatchMode.MULTI_ARRAY_SAMPLER, 3);
    // At a controlled loading boundary with the owning context current:
    preparation.prepareBatchShader(variant);
    var ready = preparation.isBatchShaderReady(variant);
}
```

Preparation must run outside all render/capture scopes with the owning window/context
current. GX rejects preparation while this context is rendering; orchestration
across runtimes is the caller's responsibility. Preparation may perform normal
context initialization first, then creates the compatible missing standard
program through the same cache as drawing. It returns false for unsupported
variants, performs no draws or source texture uploads, and is idempotent.
The context owns programs; generation invalidation removes readiness. A failed
compile/link is not cached, and compile-source shader objects are released after
successful linking or failure.

## Optional observation

`batchShaderObserver` receives the selected mode/program capacity during rendering
(not the live texture count) and the CPU duration of newly compiled standard
programs. Hooks must not mutate GPU state
or trigger preparation during a callback. They may record bounded descriptions
for later work. Consumers replacing a hook should chain/restore the previous hook
without overriding later callers. GX installs no observer or background policy;
without an observer it does not collect compile durations.

`batchShaderCompilations` counts successful standard program creations;
`shaderProgramCompilations` counts successful context program creations including
capability probes. Both are cumulative diagnostic counters, not GPU timings,
program memory estimates or a count of currently resident programs.

## Limits

Compile/link is an indivisible driver operation. Linked-cache readiness does not
guarantee all deferred driver work has completed. Declaring requirements before
reveal avoids those exact lazy compile/link calls on first draw; it is not a general
hitch-free-startup guarantee. Undeclared variants retain the normal lazy path.
Native tests cover actual program reuse, pixels, generation invalidation, source
shader cleanup and active-scope rejection. `SamplerProgramWebGlTest` exercises
real WebGL/WebGL2 contexts when available, including narrower draws, mixed alpha
conventions and external-state invalidation. This is not cross-device execution
certification; first use of a new capacity can still link synchronously.
