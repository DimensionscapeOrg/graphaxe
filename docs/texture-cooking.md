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
  preserves the previous backing. Published pixels/blocks use normal TextureData upload/recovery.
- Raw authored mip chains are not silently treated as generated GPU mips. Raw eager loading uses
  level zero; explicit level streaming uses one mip. Compressed eager loading retains its mip chain.
- Raw cooking preserves the current byte-sampling convention. It does not perform an unannounced
  switch to linear-light rendering or preserve more than the runtime's 8-bit channel precision.
- Whole selected mip payloads are still retained in RAM. Native I/O is currently synchronous.
  These APIs do not yet claim bounded total staging, background loading, chunked GPU uploads, sparse
  GPU memory, or an indivisible driver operation's latency bound.

## Verification

`haxe test-tools.hxml` covers bounds, malformed metadata, integer overflow, unsupported features,
metadata-only discovery, selected-level reads, caller-owned row buffers, and native source closure.
`haxe test-runtime.hxml` exercises raw/compressed construction, alpha/mip metadata, capability and
legacy backends, streaming level changes, eviction/reload, cancellation, and failed-load retry.

With `GRAPHAXE_KTX` pointing to a native Khronos executable, the build suite additionally executes
the actual cook, compares every RGBA fixture byte (including transparent RGB), verifies cache reuse
and mip-option invalidation, invokes `ktx validate`, and loads encoder-produced ASTC. Without that
environment variable the external-tool check reports its prerequisite and does not run.

Interoperability was exercised with KTX-Software 4.4.2 on Linux/WSL. The native file source and
ordinary build tests also run on Windows; browser runtime tests exercise the byte-source fallback.
This is not native Windows encoder or compressed GPU-render certification.

## Remaining work

1. The shared source/upload coordinator and optional strip/block upload session described in
   [bounded-RAM texture streaming](texture-streaming-design.md). Schedule reads and uploads under
   aggregate staging limits; reserve GPU memory and publish only after completion; retain a
   reloadable source for context recovery. Do not introduce a competing static loader lifecycle.
2. Compressed-aware GXE admission using existing compatible GX array families. The engine currently
   excludes compressed textures; remove that exclusion only after format/mip/alpha compatibility,
   reservation/accounting, cancellation, and publication are covered. Do not decompress to pack.
3. Measured PNG/cooked/compressed comparisons for representative content: encoded size, CPU time,
   peak staging, upload bandwidth, GPU bytes, and draw calls. No unconditional performance claim.
4. Authored raw GPU mip-chain integration and lossless per-level supercompression through a supported
   codec boundary. Basis and Zstd require explicit dependencies, working-set accounting, and target
   validation; they are not accepted by changing an extension or routing through PNG decode.

The existing mixed-2D shader forecast issue remains separate. Vulkan remains last.
