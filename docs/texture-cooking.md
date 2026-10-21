# Cooked texture pipeline

## Implemented boundary

PNG source files remain authored assets with stable generated references. An opt-in
`AssetTextureSpec.cook` produces an additional RGBA8 UNORM KTX2 candidate through Khronos'
maintained `ktx create` tool. `mipmaps` optionally creates indexed resolution levels offline.
Compression remains an independent decision: the existing ASTC/KTX1 and BC7/DDS candidates keep
their priority; cooked RGBA8 precedes the original PNG fallback. No automatic tool installation,
source rewrite, or runtime PNG compression occurs.

Configuration and usage are in the book's [texture pipeline](../book/project/assets-and-typed-accessors.md)
and [streaming](../book/assets/textures-atlases-and-streams.md) chapters.

The implementation follows the [KTX2 specification](https://registry.khronos.org/KTX/specs/2.0/ktxspec.v2.html)
and uses the [official encoder](https://github.khronos.org/KTX-Software/ktxtools/ktx_create.html),
not a private container or homegrown production encoder. The format's Vulkan numeric constants
describe storage; supporting KTX2 does not introduce a Vulkan backend dependency.
Compressed storage follows [ARB texture storage](https://registry.khronos.org/OpenGL/extensions/ARB/ARB_texture_storage.txt)
and the format-specific [BPTC](https://registry.khronos.org/OpenGL/extensions/EXT/EXT_texture_compression_bptc.txt)
and [ASTC](https://registry.khronos.org/webgl/extensions/WEBGL_compressed_texture_astc/) block-update rules.

## Ownership and limits

- `IAssetByteSourceBackend` is optional; `IAssetBackend` is unchanged.
- `AssetManager.openByteSource` owns resolution and hands each caller an independent source.
- Native Lime file sources seek/read into supplied buffers. Non-streaming backends use an explicit
  whole-byte compatibility source (`streaming == false`), without populating the byte cache.
- `Ktx2Reader` borrows the source, validates metadata/ranges, and supports reusable-buffer pixel or
  block-row reads. Default metadata reads are capped at 1 MiB. Offsets/files are limited to the
  signed 2 GiB range in this first source API; high 64-bit offsets are rejected, not truncated.
- Accepted payloads: single-face, non-array 2D RGBA8 UNORM, BC7, and ASTC LDR. Alpha metadata is
  honored. Identity swizzle/top-left orientation are required. Other transforms, supercompression,
  Basis, cubemaps, and arrays are explicit errors, allowing the catalog candidate loader to fall
  back. No format is decoded to RGBA merely to gain batching eligibility.
- `TextureStream.addKtx2Level` reads a requested resolution only. Existing tokens prevent stale
  publication; a delayed source after cancellation is closed before any payload read. Load failure
  preserves the previous backing. Streaming file sources on the GL/runtime strip path publish a
  GPU-only backing; compatibility paths retain the existing whole-payload upload/recovery.
- Raw authored mip chains are not silently treated as generated GPU mips. Raw eager loading uses
  level zero; explicit level streaming uses one mip. Compressed eager loading retains its mip chain.
- Raw cooking preserves the current byte-sampling convention. It does not perform an unannounced
  switch to linear-light rendering or preserve more than the runtime's 8-bit channel precision.
- Pixel/block-row uploads use `ITextureUploadContext` / `ITextureUploadSession` and the explicit shared
  `TextureUploadQueue`. Runtime-owned queues default to one 256 KiB staging buffer, 256 KiB of texel
  uploads per main render, 128 MiB of managed GPU reservations, and 256 entries. Metadata parsing
  has a separate 64 KiB limit. A pixel/block row must fit both staging and upload limits; allocation is a separate
  indivisible step. Pending reservations include the old/new overlap until safe retirement.
- BC7 and ASTC LDR use immutable compressed storage plus aligned subimage uploads on supported
  contexts: OpenGL 4.2/ARB texture storage, GLES 3, or WebGL 2, with the relevant compression
  capability. Whole encoded blocks cover partial edge texels; byte accounting uses block sizes,
  not RGBA estimates. WebGL's additional BC7 level-zero multiple-of-four restriction is honored.
  Capability selection is cached; the owning queue initializes/recovers its context at its safe
  boundary before notifying lost leases. Allocation failure remains an explicit error.
- No full decoded pixels or compressed level bytes are retained on the bounded path. `uploadSpec`
  preserves truthful format/layout metadata on GPU-only `TextureData`; `isCompressed()` remains
  correct without fabricated CPU levels. Completed RGBA8 and compressed streams expose a bounded row reload
  recipe for compatible array preparation; sources without a recipe remain excluded. Cancellation closes input immediately
  and retires GPU storage at the next safe queue boundary. After invalidation the old backing is
  unpublished before the next main draw, and the stream reopens its source. Rebinding invalidates
  retained main-scene commands. Direct offscreen consumers must advance their owner before sampling.
- Unsupported contexts, non-streaming sources, unsupported creation options, and implicit compressed
  mip chains retain whole-payload loading, identified by
  `TextureStreamEntry.loadPath` (`rgba8-strips`, `compressed-blocks`, or `whole-payload`). Explicit queue
  calls reject unsupported sources/formats. Explicit KTX2 levels use a single storage level, not
  regenerated mips. Native I/O is synchronous but each payload read is strip-bounded; there are no
  background workers yet.
  Limits do not include driver-internal allocation/copies, GC heap peaks, source provider buffers,
  or textures outside this shared owner. Metadata/object overhead is distinct from the strip buffer.
  Encoded assets must remain immutable during an open job; replacing a stream registration requires
  cancellation/removal. In-place filesystem edits are not a live asset-reload protocol.

## Verification

`haxe test-tools.hxml` covers bounds, malformed metadata, integer overflow, unsupported features,
metadata-only discovery, selected-level reads, caller-owned row buffers, and native source closure.
`haxe test-runtime.hxml` exercises raw/compressed construction, alpha/mip metadata, capability and
legacy backends, streaming level changes, eviction/reload, cancellation, and failed-load retry.
Queue tests cover shared budgets/reservations, one-row minimums, errors, generation changes and
resource retirement. A virtual 1 MiB RGBA source is read with a 4 KiB strip cap, with no complete
payload buffer in the source or completed texture. This is a transport-bound check, not a process
heap benchmark.

With `GRAPHAXE_KTX` pointing to a native Khronos executable, the build suite additionally executes
the actual cook, compares every RGBA fixture byte (including transparent RGB), verifies cache reuse
and mip-option invalidation, invokes `ktx validate`, and loads encoder-produced ASTC. Without that
environment variable the external-tool check reports its prerequisite and does not run.

Interoperability was exercised with KTX-Software 4.4.2 on Linux/WSL. The native file source and
ordinary build tests also run on Windows; browser runtime tests exercise the byte-source fallback.
This is not native Windows encoder certification.

The `TextureStripUploadGpuOracle` native GL suite is run through the existing compile-flagged
application bridge. It compares actual strip-loaded pixels against an eager reference, verifies
partial-sampling/scope guards, checks the GPU allocation ledger, and exercises native file-backed
streaming, manual and automatic runtime pumping, cancellation, retained-scene invalidation, and
generation-driven reload. Generation invalidation is not certification of physical driver loss.

`TextureBlockUploadGpuOracle` additionally exercises real native BC7 UNORM/sRGB uploads, known-color
mode-six blocks, odd edge dimensions, caller-buffer offsets, partial cancellation, exact compressed
GPU byte accounting, file-backed bounded reads, and generation-driven reload. The current native
run passed 5,447 checks; the existing RGBA oracle passed 547. The supplied encoder-produced ASTC
fixture was explicitly skipped because this GPU does not support ASTC. ASTC parsing, all LDR block
layouts, shared block-row budgets and metadata are covered by ordinary tests, not claimed as ASTC
GPU-render certification. Set `GX_TEST_ASTC_KTX2` for the native oracle on a supporting GPU.

Browser runtime checks additionally initialize actual WebGL 1/2 contexts: WebGL 1 rejects bounded
compressed allocation, while WebGL 2 BC7 uploads match an eager GPU-rendered reference. The browser
suite reports missing contexts/extensions explicitly instead of claiming GPU coverage on them.
The verified browser run exercised BC7 (not ASTC); descriptor/queue tests also run without a GPU.

GXE's compressed admission uses the same optional array-preparation transport with frozen CPU
block payloads, format/mip/alpha compatibility, exact block-byte budgets, cancellation and atomic
publication. Compatible arrays are never decoded to pack. Native BC7 UNORM/sRGB tests cover one,
partial and full authored mip chains; WebGL 2 also exercises staged compressed array uploads.
GPU-only RGBA8 and compressed streams use an independent bounded reload through their original asset
resolver. `ITextureRowSource` / `ITextureRowReader` describe that optional CPU transport; the KTX2
implementation reparses bounded metadata, validates the selected level's layout/alpha, and reads
only the requested pixel/block rows. `TextureStream` supplies the recipe automatically. Direct
`TextureUploadQueue.enqueueKtx2` callers can supply its optional `reopen` callback; without it the
completed texture deliberately stays ineligible. The original ticket revokes the recipe on
cancellation/loss, invalidating placements before safe GPU retirement. Array cancellation closes
its independent reader, including late asynchronous deliveries, without cancelling the original.

The GL adapter shares one lazy 64 KiB reload strip across array jobs. It is separate from the
original upload queue's staging, reported as `TextureMemoryStats.stagingCpuBytes`, and released on
context reset/disposal. A row larger than this cap is not admitted. Metadata is separately bounded
(64 KiB by default for the KTX2 recipe); provider and parser overhead are not a total-heap claim.
There is no decompression, complete payload allocation, GPU readback, or new platform-specific
GPU-copy binding. Reads remain synchronous and bounded, not background IO or a latency guarantee.
Encoded content must remain immutable for the recipe's lifetime; same-layout filesystem edits are
not detected as an asset generation. Original recovery remains with `TextureStream`/its queue.

`ITextureArraySourcePreparationContext.supportsTextureArraySource` is the optional metadata-only
capability for retained or reloadable sources, replacing the earlier compressed-only interface/query.
GX's GL adapter advertises supported RGBA8/BC7/ASTC layouts after ordinary context initialization.
Retained and streamed RGBA8 with identical dimensions/alpha can share an array. Reloadable RGBA8
replicas retain no CPU pixels and use the same shared strip and cooperative deadline as compressed
replicas. Complete borrowed buffers/strips are submitted by view, not copied into a new full image.
Source-backed placements are complete identity-UV replacements: no CPU atlas/tree packing or
regional CPU refresh. Revocation invalidates them immediately; new generations use normal
readmission. GXE checks every member's transport capability before reserving a mixed cohort, not
just its first member. Unknown CPU-only adapters decline GPU-only sources without opening them.

Staged array preparation also accepts an optional absolute `TimeTools.nowSeconds()` deadline.
This is a caller-controlled cooperative yield boundary, not a GX residency policy or an interruptible
IO/driver timeout. GL stops before starting another source/transfer operation; the row plan also
yields after source opening and metadata polling, retaining the reader until resume/cancellation.
One row read and its matching upload stay together. Omit the deadline for explicit byte-only work;
non-finite supplied values are rejected. Custom `ITextureArrayPreparationContext` implementations
need the additional optional argument. GXE supplies its existing whole-pass deadline for paced
array promotion/migration, without increasing CPU/upload/memory budgets, and omits it for immediate
promotion. The native deadline oracle verifies raw/BC7 expired/resumed allocation/upload accounting;
runtime tests cover held-reader cancellation and resume without reopening. GXE's real-asset report
records the focused peak reduction and remaining outliers; this is not a hard frame-time guarantee.

The source-backed WebGL 2 test forces two distinct array layers and verifies exact pixels and zero
standalone replica GPU bytes. Its byte provider is a test fixture, not native file-RAM evidence.
The native GXE oracle uses actual files, GPU-only streams, bounded reloads, cancellation, context
recovery and compaction; see the engine's workload validation review for measured results.

## Remaining work

1. The [opt-in native PNG row path](png-row-streaming.md) now has memory-accounted batching
   reload recipes, paced admission and an optional bounded native worker executor for PNG reads/decode.
   GXE's real-frame comparison shows lower owner work but longer completion under its one-worker
   configuration. Opening/header probes remain synchronous. Broader workload/device/cold-IO
   measurements and default selection remain open; preserve the [bounded-RAM invariants](texture-streaming-design.md).
2. Optional compatible GPU-copy acceleration for reloadable compressed backings, if measurements
   justify it. Bounded source reload is implemented; GPU-copy-only sources without a reload recipe
   remain excluded. Do not fabricate CPU levels, perform full readbacks, or decompress for admission.
3. Extend the single-device PNG/cooked/compressed baseline recorded in GXE's
   `docs/texture-workload-benchmark-2026-10-15.md`: 109 project images, 280 warm-cache
   native trials, encoded size, CPU submission, bounded staging/reads, retained
   payloads, submitted bytes, GPU ledger and draws. Cooked loading reduced CPU work
   here; compressed packaging was not always smaller than PNG. Cross-device results,
   GPU timing/bandwidth, native peak memory and maintenance-overrun attribution
   remain open. No unconditional performance or hitch-free claim.
4. Authored raw GPU mip-chain integration and lossless per-level supercompression through a supported
   codec boundary. Basis and Zstd require explicit dependencies, working-set accounting, and target
   validation; they are not accepted by changing an extension or routing through PNG decode.

The existing mixed-2D shader forecast issue remains separate. Vulkan remains last.
