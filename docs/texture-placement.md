# Borrowed texture placement

What Graphaxe sends by itself when part of a texture changes is in
[Regional Texture Uploads](regional-texture-uploads.md), and who owns the pages of fonts in
[Glyph Pages](glyph-pages.md).

## External GPU sampling bindings

`GPUContext.prepareTextureBinding(source, scratch, allowArrays, allowRegions, repeat)`
is an explicit draw-local contract for custom renderers. The two shader capabilities
default to false. `TextureBinding` describes the current backing, native handle,
array layer (or -1), root-source UV offset/scale, and packed source texel-center
bounds. Reusing `scratch` avoids a per-draw descriptor allocation. Resolve again
before every draw; do not cache its handle across maintenance or context changes.
Original source UV buffers and ownership remain unchanged.

When consuming a region, transform root-source UVs with `offset + uv * scale`,
then clamp to the supplied min/max bounds when `clampRegion` is true. This preserves
original root `CLAMP_TO_EDGE` behavior under linear filtering, without sampling
neighboring packed content. A subtexture's precomputed root UVs remain authoritative;
this API does not apply its region/rotation/trim a second time. Repeating samplers,
invalid/stale placements or unsupported transports use the original texture.

Array sampling additionally requires the optional `ITextureArrayBindingContext`.
GL reuses its existing family cache and immediate upload path; no parallel cache
or packing policy is added. Unsupported contexts keep a 2D source binding. Explicit
whole-array or selected-layer preparations must complete before external binding;
the API does not implicitly finish staged work or expose partially written layers.
Ordinary original/authored uploads remain immediate, not deadline-budgeted.

Source use is reported through the runtime's existing usage observer, but no batch
pressure is invented by preparing a handle. Separate external draws cannot claim
the 2D batcher's capacity savings. Legacy `prepareTexture` remains the original
raw 2D handle API, with no discovery or borrowed-placement substitution.

### Optional indexed GL instancing

`GPUContext.getGLInstancingContext()` returns an optional `IGLInstancingContext` on
GL/WebGL backends. Check `supportsIndexedInstancing()` before using its raw
`setVertexAttributeDivisor` and `drawElementsInstanced` operations. Primitive/index
arguments use GL enums and the offset is in bytes into the bound element buffer.
Programs, buffers, attribute limits and state restoration remain the external
renderer's responsibility. Restore divisors to zero and disable instance-only
attributes before returning to GX. Calls use the existing backend extension
machinery, not a second device/capability cache. This is transport, not grouping,
promotion, memory accounting, or a mandatory non-GL renderer contract.

## Context invalidation signal

`ITextureGenerationContext.getTextureGeneration()` is an optional, allocation-free
low-level signal. GL returns its existing resource generation; the value changes when
`invalidate()` discards handles. It is an opaque token for comparisons within one
context, not an upload counter or a global identity. Reading it does not initialize
the device, scan sources or allocate a memory snapshot. No recovery policy is added
to GX, and unsupported backends retain their existing behavior.

GXE checks this signal at its safe maintenance boundary and drops lost, unpinned
managed placements before submission. Originals remain usable while its existing
builders prepare new generations. Ordinary GX resources, render targets and external
bindings still use their normal backend recovery path.

## Raw memory diagnostics

`ITextureMemoryContext` is an optional backend-neutral inspection contract, currently
implemented by GL. `getTextureMemoryStats()` returns a detached snapshot of requested raw
2D, array and render-target storage, a simultaneous-allocation high-water mark, cumulative
allocation/release bytes and a context generation. It does not initialize or upload resources.
`getTextureDataMemoryBytes(data)` and `getTextureArrayMemoryBytes(family)` query existing
allocations independently: an original 2D copy can coexist with its authored array storage.
Render-target queries include their color/resolve and depth-stencil attachments.

GL records allocation-time sizes rather than subtracting current mutable source metadata.
Mip chains include every actual level; MSAA storage uses the resolved sample count. Explicit
allocation-only preparations count before upload, regional updates do not add storage,
cancellation/releases remove recorded allocations and context invalidation clears both 2D
and array handles. Generation changes preserve lifetime/high-water counters.

This is **not driver VRAM or total engine memory**: allocation padding, asynchronous driver
retention/reallocation peaks, buffers, external/video/3D allocations and CPU pixels are excluded.
Failed target creation before handle publication is not a comprehensive allocation trace.
Plain GX imposes no promotion policy or per-frame resource scan; backends without this optional
contract remain supported. The legacy advanced-stats total uses the same raw bookkeeping.

## Placement contract

`TexturePlacement` is a GX mechanism, not an automatic packing policy. A complete source
`TextureData` may borrow a pinned page region while its wrappers and cached geometry retain
their original dimensions/UVs. GXE uses this for engine-managed residency; plain GX can use
the mechanism explicitly without adopting GXE.

```haxe
var options = new TextureTreeOptions(256, 256, 1);
options.premultipliedAlpha = source.data.premultipliedAlpha;
var tree = new TextureTree(null, options);
tree.addPixels("source", source.data.width, source.data.height,
    source.data.pixels, source.data.premultipliedAlpha);
var lease = tree.retain("source");
var entry = lease.texture;
var page = lease.entry.page.texture;
var region = new Rectangle(entry.u1 * page.nativeWidth, entry.v1 * page.nativeHeight,
    source.data.width, source.data.height);
var placement = new TexturePlacement(source.data, page, region,
    runtime.painter.invalidateRetainedScene);
source.data.setPlacement(placement);
runtime.painter.invalidateRetainedScene();
```

Publish/retire outside render scopes. Hold the lease until retirement; never dispose the page
while its placement is live. Retire, invalidate the scene, release the lease, then dispose the
tree. Source disposal remains the caller's responsibility. Publishing does not change material
texture identity or assign a source array layer.

Base-material standard/projected meshes, quads and raw SINGLE packets remap source UVs only in
the outgoing batch buffer. Cached geometry is unchanged. Rotated/trimmed source wrappers retain
their original UVs/frames. Repeating sampling, out-of-bounds UVs, custom materials, nonzero
priority bands, instanced particles and authored raw multi-source selectors use the original
source instead. Exact `SDFMaterial` fill, outline and glow modes support mixed-page placement:
their distance thresholds and render scale remain source-owned. Exact shadow materials can also
use mixed-page placement when the context implements optional `ITextureSamplingContext` and
reports support. GX's GL context supports this; other contexts keep the original source or an
identity-UV alias with unchanged logical scale. Repeating samplers retain hardware wrapping.
No packing or promotion scheduling policy is added to the renderer.

For shadow submissions only, the batcher lazily reuses a six-float-per-vertex sampling sidecar
on `BatchTextureInfo`: source-center min UV, max UV, and logical U/V texel scale, all expressed
in the current backing. Both primary and offset samples clamp in the fragment shader to the
original complete source page, not the glyph rectangle. This preserves hardware clamp-to-edge
behavior even with unpadded neighboring regions. Each original page keeps its own dimensions
and logical scale; managed backing scale never changes shadow distance. Ordinary geometry
and retained buffers are unchanged. Non-shadow batches allocate/upload no sampling sidecar.
Custom materials and caller-authored raw multi-source descriptors keep their original contract.

## Stable multi-source packets

`BatchTextureInfo.sourceLocal(originalTextures, sourceSelectors, vertexCount)` is an explicit
retained-packet contract. Selectors identify original textures, not current GPU sampler slots
or array layers. UVs remain relative to each source's root `TextureData`; wrappers must already
have supplied their root UVs. Each triangle must reference one source. Invalid selectors,
incomplete buffers, invalid indices and cross-source triangles are rejected before submission.

```haxe
var bindings = BatchTextureInfo.sourceLocal(sources, sourceIndices, vertexCount);
processor.addRawBatch(vertices, vertexCount, indices, indexCount, blendMode,
    bindings, quadCount, canonicalQuads, context, sampler, material);
```

Exact base/SDF materials pass ordered source runs through the normal SINGLE transport, which
resolves current page/array membership on every submission. Canonical quads retain the implicit
index path; arbitrary triangles compact shared vertices within each consecutive run. Scratch
buffers are reused, but this path adds CPU preflight/compaction work: it is not a measured CPU
speedup. Retained vertices, indices, source selectors and descriptors remain unchanged through
promotion, source refresh, relocation and retirement. The source runs can merge again on the
current backing and can split to fit the backend's current capacity after retirement.

Existing `multiSampler`, `textureArray` and `multiArraySampler` descriptors stay caller-authored.
Backend family/layer IDs cannot be reverse-engineered into stable source ownership. Custom
materials keep those descriptors unchanged; use explicit lifetime/opt-out management for them.
`MeshBatch` already retains source-local mesh packets and needs no descriptor conversion.

Pixel revision/size/alpha changes invalidate the placement. The optional scene callback fires
on GX pixel updates, opt-out/priority changes, array assignment and disposal, so publishers can
prevent stale retained-frame replay while refresh is deferred. Same-sized updates can use
`tree.updatePixels`, then publish a new placement after the update. Raw byte writes without a
GX revision notification are not supported. Direct mutation of texture options/dimensions is
not an observable publisher API; invalidate retained scenes explicitly if doing that.

`addPixels/updatePixels` require CPU-managed RGBA entries matching the page alpha option.
They preserve bytes without premultiplying/unpremultiplying and extrude padding/corners.
Default legacy bitmap packing remains straight alpha. Pages do not automatically choose a
size, migrate sources, compact live entries, schedule uploads or enforce budgets: that is the
publisher's policy. Existing explicit family/book/tree ownership remains authoritative.

## Producer-owned backing

Existing array membership normally declines placement. Producers can explicitly consent with
`data.allowFamilyPlacement = true`, without surrendering membership, ownership or their update
API. A placement snapshots the original family/layer; external reassignment or consent revocation
immediately invalidates it and invokes the supplied scene callback. `automaticBatching=false`
remains the overall per-payload escape hatch. Independent GX font cache pages and generated theme
pages consent; user-supplied `Font.glyphTextureTree` pages do not.

`TextureReplica(sourceData)` supplies independent sampled backing while borrowing CPU RGBA
bytes read-only. The replica owns only its own texture/GPU storage, never the source. `refresh()`
mirrors source pixel revisions and regional journals outside rendering, without exporting or
copying pixels. Missing source history becomes a full-layer region update, rather than changing
array membership. `pendingBytes` reports the journal region cost, or a full layer if history is
missing. Compatibility changes require retiring/recreating the replica. Do not write
its shared pixel buffer. Publish a full-region `TexturePlacement` after refresh, and retire it
before `replica.dispose()`. GX does not choose cohorts, deadlines or budgets.

## Replacement generations

`TexturePlacement.publishBatch(placements, releasedFamilies)` preflights all source revisions,
metadata, permissions and backing independence before publishing any reference. Pin new backing
and call outside rendering; retire old placements and backing only after publication succeeds.
All placements must refer to distinct sources, and no new backing may itself be a source in the
same transaction (placement chains would permit a partial failure). Ordinary producer-owned
sources retain their families and still require consent.

For a **caller-owned**, not producer/authored, family being replaced, use
`TexturePlacement.afterFamilyRelease(source, backing, region, family)`. It creates an unpublished
placement that becomes valid after the specified family is released. `publishBatch` verifies
that every live family member has a replacement before releasing membership. Stale revisions,
partial replacement or wrong membership fail before any mutation. This does not change
`allowFamilyPlacement`, dispose source textures or impose a compaction policy on GX.

The optional `ITextureBindingObserver` reports borrowed caller-authored raw multi-source binding
descriptors, which GX cannot placement-remap. Publishers can keep observed backing pinned rather
than migrating it underneath an active descriptor. No descriptor scan/allocation is added when
this observer is absent. Discovery, lifetime/grace policy and retained-replay tracking remain
the caller's responsibility. Unobserved/custom/native bindings require explicit opt-out or
caller lifetime management; this hook is not universal resource interception.

## Optional preparation and pressure hooks

`ITextureArrayPreparationContext` is an optional context capability, currently implemented by
the GL context. It does not add scheduling or packing policy to `RenderContext`. Outside a
render scope, `prepareTextureArray(family, maxUploadBytes)` prepares a frozen, same-sized,
unmipmapped CPU RGBA family. Storage is allocated once in full; each call uploads integral
full-width row regions within the supplied byte budget. A budget smaller than one row makes
no progress. Reserve the entire raw allocation before starting, not merely the next chunk.

The backend-neutral `TextureArrayPreparation` planner snapshots membership, metadata and
pixel revisions and advances only after successful uploads. Publish references to the new
family only when the returned step is complete. Submitting a partially prepared family is an
error, not an implicit unlimited upload. Changes invalidate preparation; cancel it with
`cancelTextureArrayPreparation` and retain the original sources. Allocation/upload errors
release the temporary handle. Cancellation never takes ownership of source textures.

This bounds texel payload work, **not** driver allocation time, GPU time or total/peak memory.
It does not perform compaction or migration. Backends
without this optional capability retain their existing upload behavior; no Vulkan change is
required to use the generic planner or placement contracts.

An `ITextureUsageObserver` may additionally implement `ITextureBatchPressureObserver` to
receive complete ordered compatible submission windows from standard/SDF batch paths.
`getTextureEvidenceLimit()` bounds collection. `textureCapacityReached(textures, capacity,
breaks)` delivers a window only when it contains actual slot-capacity breaks; consecutive
identical payload uses may be collapsed. The array is borrowed for the callback: do not retain
or mutate it, pack resources or upload during observation. Material/order barriers
end a window, not opportunities to merge across them. Textures that are sampled in different
ways share draws, so they can be in one window, but such a window is told only to an observer
that can be told how each is sampled (below). A plain color is there as the shared white
pixel, which takes a slot like any picture. Truncated or unsupported windows are
discarded rather than reported as complete evidence. Caller-authored raw multi-source
selector packets remain outside this hook; raw SINGLE and explicit source-local runs use
the ordinary source path. Compatible SDF submissions also report their one-family sampling
capacity when a single-quad fast path would otherwise hide that boundary. Material,
render-scale and priority barriers remain barriers. Legacy shadow-only windows are reported only when
the active context supports source sampling transport; otherwise they are withheld. Identity-only
aliases cannot establish mixed-region benefit on an unsupported backend.
There is no pressure-window collection, allocation or policy scan without this optional
observer. GX supplies observations only; cost estimation and admission remain caller policy.

### Capability-aware pressure

An observer can additionally implement `ITextureBatchCapabilityObserver`. Its
`textureCapacityReachedWithCapabilities` replaces the legacy callback for that observer,
carrying immutable `TextureBatchCapabilities`: 2D texture slots, array-family slots, source-
region eligibility and a context signature. Texture lists are still borrowed; the immutable
capability value may be retained. This reports exact base/SDF transport facts only, not policy,
future GPU time or permission to mutate resources during rendering.

`samplingOf(index)` tells how each texture of the window is sampled, as a number that is the same
for those sampled alike. It matters to whoever packs them: a texture or an array is sampled one
way in a draw, so sharp and smooth pictures moved onto one page end the draw at every change from
one to the other. Pack them apart. The white pixel is `SAMPLED_ANY_WAY` and never placed on a page.

Array slots are zero without renderer array support, one for non-hybrid SDF and the available
sampler count for base multi-array transport. Family membership alone is not proof of array
rendering. Mixed 2D/array paths remain barriers. Region eligibility is false for repeating
sampling, out-of-source UVs and shadows without source-sampling support. `allowsRegion(index)` is
for one texture, so that a background that repeats says nothing about the sprites on it;
`allowsRegions` is for all of them. Windows without it can
still describe legal full-size identity replacements. Legacy observers keep unsupported-shadow
windows withheld, preserving their earlier conservative contract. Profiles are emitted only for
complete pressure windows; no rich metadata allocations or UV scans occur without the rich hook.
GXE interprets these observations and chooses representations separately.

## Staged allocation deadlines

For whole-array staged preparation, `ITextureArrayPreparationContext.prepareTextureArray` can yield
after native name creation but before storage exists. Such a `TexturePreparationStep` has
`allocationPending=true`, zero `allocatedBytes` and zero `uploadedBytes`; it is not complete. Keep the
caller-owned reservation and retry the same frozen family outside rendering. Successful verified
storage is acknowledged once, separately from later row transfers. The GL adapter retains the name,
not a ready-to-sample texture. Cancellation and context/source invalidation dispose it normally.
GL error pre-checks, binding/sampler setup, storage and verification are one transaction; their
context-global state cannot be retained as progress across frames. There is no yield inside it.
Deadlines are cooperative: even texture-name creation can block, and neither this yield nor byte
quotas impose a hard duration on an individual driver operation. No policy or preallocation pool is
added to GX.

## In-place layer refresh

`ITextureArrayRefreshContext` is a separate optional capability implemented by the GL context.
For already-prepared compatible CPU RGBA array storage, call
`refreshTextureArrayLayer(data, maxUploadBytes)` outside rendering. The backend-neutral
`TextureLayerPreparation` snapshots the layer, metadata, pixels and revision and chunks the
dirty journal region into integral rows. Missing history uses the entire layer. It allocates
no new texture storage and returns zero `allocatedBytes`.

The publisher **must keep the affected layer unavailable** until completion, using its source
backing instead. Peers may still draw from the family: ordinary uploads skip explicitly pending
layers rather than finishing their work implicitly. The GPU revision is acknowledged only when
the complete region succeeds. Another pixel revision restarts from the last acknowledged GPU
revision, never treating partially written rows as a complete generation.

On upload failure the pending marker remains; retry or explicitly cancel it. Use
`cancelTextureArrayLayerRefresh` before retiring/discarding a pending layer. Cancellation returns
that layer to ordinary lazy upload behavior; it does not restore its previous GPU pixels.
Context loss/membership changes can discard the handle, so completion must be re-established
in the new context. This capability does not make recreation of a whole lost array budgeted.
There is no scheduling policy, per-frame timer, new shader or mandatory integration in plain GX.
