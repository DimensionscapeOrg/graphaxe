# SDF and filter shader preparation

GX remains lazy by default. The optional `IUiShaderPreparationContext` capability
lets callers declare a known upcoming SDF/MSDF program or fragment-filter pass.
It does not change the mandatory `RenderContext` contract or add engine policy.
The GL implementation supports native GL and WebGL; there is no Vulkan adapter.

## Descriptions

`UiShaderVariant.distanceField(mode, samplers, effect, multiChannel, sourceSampling)`
describes an exact built-in SDF contract:

- Transports are `SINGLE` (one sampler), `MULTI_SAMPLER` (at least two), and
  `TEXTURE_ARRAY` (one array). Multi-array SDF is not implemented.
- Effects are `basic`, `outline`, `glow`, and `shadow`. SDF and MSDF remain distinct.
- Shadow automatically enables source-relative sampling. For another effect that
  needs source-relative bounds, pass `sourceSampling=true` explicitly.
- GL shares compatible multi-sampler capacities, but checks each request against
  the current profile before reporting support/readiness.

For filters, call `filter.getShaderVariants()`. It returns immutable CPU snapshots
of the actual passes for the current configuration, not just the compound wrapper.
Blur, glow, drop shadow, SMAA and chains enumerate their internal passes. Drop
shadow describes its transient second composite input without creating a dummy
texture or changing layer ownership. Uniform-only settings do not create variants.

The snapshots hold keys and source strings, not filter instances, input textures,
uniform values, native handles or scratch targets. Request again after changing
shader-affecting settings, layer configuration or `FilterSettings.useMultiPass`.
An empty chain includes its possible direct base pass; zero-strength multi-pass
blur requires no shader. A chain can return duplicate descriptions; callers may
deduplicate by `key`, and GXE tickets do this automatically.

Custom compound filters should override `getShaderVariants()` to report the
actual passes they draw. `UiShaderVariant.filterPass(pass)` snapshots a single
pass; `filterProgram(...)` supports explicit snapshots of that same contract.
Filter keys must identify identical sources and vertex contracts, as on the
ordinary draw path. Source changes require a new key. Support queries validate
known capabilities, not GLSL correctness; compile failures are reported by prepare.

## Query and prepare

```haxe
if (Std.isOfType(context, gx.rendering.IUiShaderPreparationContext)) {
    var preparation:gx.rendering.IUiShaderPreparationContext = cast context;
    var variant = gx.rendering.UiShaderVariant.distanceField(
        gx.rendering.TextureBatchMode.MULTI_SAMPLER, 3, "outline", true);
    // At a loading boundary with the owning window/context current:
    if (preparation.prepareUiShader(variant)) {
        var ready = preparation.isUiShaderReady(variant);
    }
}
```

`isUiShaderPreparationAvailable`, `supportsUiShader` and `isUiShaderReady` inspect
metadata only: no initialization, native queries, compilation, uploads or draws.
Before normal backend initialization, availability/support/readiness are false;
that is not evidence of unsupported hardware. A cached wider program cannot
override a reduced active sampler limit.
Filter input support uses the cached native fragment-texture limit, independently
of a narrower batch width, because filter passes bind their inputs directly.

Preparation runs outside rendering/capture scopes with the owning context current.
GX rejects preparation during its active frame, including already-ready requests;
cross-runtime orchestration is the caller's responsibility. Normal initialization
may precede preparation. Preparation then uses the same program cache and creation
path as drawing. A repeated ready request is idempotent. Unsupported requests
return false; compile/link failures throw and are not cached. Linked programs
release their compile-source shader objects. Context invalidation removes readiness.

This prepares programs only. It creates no glyphs, source textures, geometry,
framebuffers or filter output. First draw can still allocate/upload these resources.
Compile/link is indivisible; cache readiness does not certify deferred driver work
or guarantee a hitch-free reveal. There is no eager all-variant warmup.

## Validation

`UiShaderVariantTest` covers validation, contract separation and compound snapshots.
`UiShaderPreparationOracle` compares prepared and lazy pixels, checks zero new
programs on prepared first draws, compatible widths, capability limits, invalidation,
render-scope rejection, failed compilation/retry and unit/custom vertex paths.
It runs on native GL and real WebGL 1/2 through `UiShaderReuseWebGlTest`.

GXE's `UiShaderWarmupGpuOracle` additionally exercises full compound processing in
both filter modes and the engine's shared maintenance queue. These checks are
CPU/program-cache and pixel validation, not GPU-time or cross-device certification.

On 2026-11-03 the browser suite passed with 308,105 successes, one ignored test,
zero errors/failures, and no WebGL 1/2 preparation skips. The native release run
passed 222 GX preparation checks and 206 GXE checks across 18 full filter cases.
Prepared first draws created zero additional programs and matched their lazy
controls. Existing UI reuse, standard batch preparation, sampler capacity,
first-use 3D, shader publication, managed-state and model-publication native
regressions also passed in the same process with coordinator identity intact.
