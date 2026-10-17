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
- RGBA8 strip uploads use `ITextureUploadContext` / `ITextureUploadSession` and the explicit shared
  `TextureUploadQueue`. Runtime-owned queues default to one 256 KiB staging buffer, 256 KiB of texel
  uploads per main render, 128 MiB of managed GPU reservations, and 256 entries. Metadata parsing
  has a separate 64 KiB limit. A row must fit both strip and upload limits; allocation is a separate
  indivisible step. Pending reservations include the old/new overlap until safe retirement.
- No full decoded pixels are retained on the strip path. Cancellation closes input immediately
  and retires GPU storage at the next safe queue boundary. After invalidation the old backing is
  unpublished before the next main draw, and the stream reopens its source. Rebinding invalidates
  retained main-scene commands. Direct offscreen consumers must advance their owner before sampling.
- Compressed/native-unsupported/non-streaming sources retain whole-payload loading, identified by
  `TextureStreamEntry.loadPath`. Explicit queue calls reject unsupported sources/formats. Native
  I/O is synchronous but each payload read is strip-bounded; there are no background workers yet.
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
This is not native Windows encoder or compressed GPU-render certification.

The `TextureStripUploadGpuOracle` native GL suite is run through the existing compile-flagged
application bridge. It compares actual strip-loaded pixels against an eager reference, verifies
partial-sampling/scope guards, checks the GPU allocation ledger, and exercises native file-backed
streaming, manual and automatic runtime pumping, cancellation, retained-scene invalidation, and
generation-driven reload. Generation invalidation is not certification of physical driver loss.

## Remaining work

1. Extend the proved RGBA8 strip boundary to compressed blocks where storage can be allocated without
   a full temporary block buffer, and to an incremental PNG decoder once its supported codec contract
   is established. Preserve the [bounded-RAM invariants](texture-streaming-design.md). Separately
   schedule blocking reads/decoding off the render thread when supported.
2. Compressed-aware GXE admission using existing compatible GX array families. The engine currently
   excludes compressed textures; remove that exclusion only after format/mip/alpha compatibility,
   reservation/accounting, cancellation, and publication are covered. Do not decompress to pack.
3. Measured PNG/cooked/compressed comparisons for representative content: encoded size, CPU time,
   peak staging, upload bandwidth, GPU bytes, and draw calls. No unconditional performance claim.
4. Authored raw GPU mip-chain integration and lossless per-level supercompression through a supported
   codec boundary. Basis and Zstd require explicit dependencies, working-set accounting, and target
   validation; they are not accepted by changing an extension or routing through PNG decode.

The existing mixed-2D shader forecast issue remains separate. Vulkan remains last.
