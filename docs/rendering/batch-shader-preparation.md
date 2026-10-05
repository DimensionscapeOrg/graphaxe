# Standard batch shader preparation

GX keeps lazy shader creation as its default. A caller that knows the next scene's
standard 2D batch requirements can use the optional
`gx.rendering.IBatchShaderPreparationContext` capability. It does not extend the
mandatory `RenderContext` contract or impose an engine scheduling policy.

`BatchShaderVariant` describes an exact transport:

| Mode | Samplers |
| --- | --- |
| `SINGLE` | 1 |
| `MULTI_SAMPLER` | Exact count, at least 2 |
| `TEXTURE_ARRAY` | 1 array |
| `MULTI_ARRAY_SAMPLER` | Exact array count, at least 2 |

Descriptions are immutable, validated and independent of native program handles.
They do not describe SDF text, custom materials, filters, render-target presentation
or 3D shaders. A sampler count of three does not prepare the two-sampler program.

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
context initialization first, then creates only the requested missing standard
variant through the same cache as drawing. It returns false for unsupported
variants, performs no draws or source texture uploads, and is idempotent.
The context owns programs; generation invalidation removes readiness. A failed
compile/link is not cached, and compile-source shader objects are released after
successful linking or failure.

## Optional observation

`batchShaderObserver` receives the exact mode/count used during rendering and the
CPU duration of newly compiled standard variants. Hooks must not mutate GPU state
or trigger preparation during a callback. They may record bounded descriptions
for later work. Consumers replacing a hook should chain/restore the previous hook
without overriding later callers. GX installs no observer or background policy;
without an observer it does not collect compile durations.

`batchShaderCompilations` counts successful standard variant creations;
`shaderProgramCompilations` counts successful context program creations including
capability probes. Both are cumulative diagnostic counters, not GPU timings,
program memory estimates or a count of currently resident programs.

## Limits

Compile/link is an indivisible driver operation. Linked-cache readiness does not
guarantee all deferred driver work has completed. Declaring requirements before
reveal avoids those exact lazy compile/link calls on first draw; it is not a general
hitch-free-startup guarantee. Undeclared variants retain the normal lazy path.
Native tests cover actual program reuse, pixels, generation invalidation, source
shader cleanup and active-scope rejection. WebGL typechecking is not browser or
cross-device execution certification.
