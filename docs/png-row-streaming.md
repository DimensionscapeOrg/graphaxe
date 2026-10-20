# Native PNG row streaming

`PngRowDecoder` and `TextureUploadQueue.enqueuePng` decode an owned asset input into ordered RGBA
rows without constructing a complete `BitmapData` or decoded image. `TextureStream.addPath`
can select this path with `TextureStreamOptions.pngRowUploads = true`, in addition to the existing
`chunkedUploads` option. It uses the runtime's queue or an explicit shared `uploadQueue`.

This is **opt-in**, not a change to ordinary image loading or GXE's default asset policy.
Completed stream-owned PNG row uploads are GPU-only and expose a **bounded array-promotion row
recipe**. GXE's existing discovery/admission/preparation path consumes it without a PNG-specific
scheduler. Keeping the loading option opt-in separates this correctness milestone from a default
loading-policy rollout; background decode and real-workload latency/burst validation remain open.

## Codec and format contract

- C++ and Neko use the public [`haxe.zip.Uncompress`](https://api.haxe.org/haxe/zip/Uncompress.html)
  incremental API and its target-provided native zlib. No new codec dependency, private inflater,
  Lime primitive, render-backend decoder or SDL change is introduced.
- Static, non-interlaced **8-bit RGB and RGBA**, all five scanline filters. RGB expands to RGBA
  with opaque alpha. Output is **straight alpha**, matching `BitmapData.getPixels` and the eager
  texture path, regardless of the creation option's premultiplied-alpha default.
- IDAT chunks form one zlib stream. Input buffers can cross chunk boundaries. Consecutive empty
  IDATs are allowed, but framing contributes to the aggregate metadata limit.
- Every consumed chunk CRC is validated, including IHDR and IEND. The inflater validates the
  zlib Adler-32. Truncation, invalid filters, excessive/short decoded output, trailing compressed
  bytes, unknown critical chunks and bytes after IEND fail the load. Final validation happens
  before the final strip can be submitted/published.
- Ancillary data is checksum-checked and skipped, not retained or decompressed. Samples preserve
  the existing raw 8-bit convention; no ICC/gamma/HDR color conversion is promised. A legal
  optional truecolor PLTE is accepted but does not change RGB/RGBA samples.
- Grayscale, palette-indexed images, 1/2/4/16-bit samples, Adam7, `tRNS` and APNG are outside this
  subset. Browsers, Eval, HashLink and other unverified targets report a capability miss. Eager
  image loading remains available. The PNG format reference is the
  [W3C specification](https://www.w3.org/TR/png-3/), not a private variant.

`PngRowUnsupported` distinguishes an initial capability miss from corrupt supported input.
With the opted-in stream, an initial miss uses the normal loader and records
`TextureStreamEntry.fallbackReason`; selected row loads report `loadPath == "png-rows"`.
Unsupported texture options (mips, repeat, forced POT, render targets), non-streaming inputs or
insufficient row/decoder budget also select explicit whole-image compatibility. Such a fallback
**is not bounded decoding**. Later decode/checksum errors fail the in-flight job, rather than
retrying through a permissive decoder. A late unsupported feature likewise fails that job.

## Memory, execution and ownership

`IAssetByteSource` remains the input boundary: the decoder never resolves files itself.
`AssetManager` handles paths/catalogs/providers, and every job owns an independent input.
Source closure is idempotent on completion, cancellation, errors and late delivery.

The live byte-buffer reservation per decoder is:

```text
131072 bytes native inflater allowance
+ 2 * 8192 bytes compressed-input capacity (including final short-window replacement)
+ 2 * width * encodedChannels bytes scanline/history
+ 15 bytes framing/filter/final-output scratch
```

`encodedChannels` is three or four. The reservation is independent of image height and is checked
before allocating row buffers or starting the inflater. It is a conservative allowance for native
zlib plus explicit Haxe byte capacities, **not measured process RSS**, GC/allocation overhead, OS
file buffering or a cross-version certification of zlib's allocator. Tests retain golden full
images for comparison; those buffers are not allocated by the production row decoder.

The queue defaults to **1 MiB aggregate decoder reservations** (`maxDecoderBytes`), separately from
its shared upload buffer, GPU reservations and 64 KiB metadata/framing limit. It reports current
and peak decoder reservations; a PNG ticket reports actual encoded bytes read. Cancellation frees
decoder input/state immediately; GPU storage is retired at the existing safe queue boundary.
Completion releases the reservation before callbacks. One complete RGBA row must fit both upload
and staging limits. Read counts never exceed the 8 KiB input window.

`TextureDecoderBudget` is a backend-neutral owned-reservation primitive. The queue exposes its
`decoderBudget`; an optional last constructor argument lets explicit queues share that same
allowance (its `limit` supplies `maxDecoderBytes`). Original PNG jobs reserve before allocating
codec buffers, then size their reservation after reading IHDR. Stream-generated reload recipes
reuse this **same budget**, not another allowance per texture or array. A direct `PngRowDecoder`
caller may also pass an explicit budget as its last constructor argument.

`PngTextureRowSource.open()` creates a sequential reader, but opens no file until its exact frozen
decoder reservation fits. `ready == false` with no error means waiting for memory or asynchronous
input, not a failed GPU generation. Metadata, layout and CRC validation reuse `PngRowDecoder`;
changed dimensions/encoding, corrupt data or source revocation fail preparation. Each array plan
keeps its reader across byte/deadline yields, closes it after the layer's final acknowledged
upload, and releases it on cancellation or failure. Original storage remains usable throughout.

`ITextureRowReaderMemory` optionally reports active codec reservations, and GL memory inspection
exposes their sum as `TextureMemoryStats.decoderReservedBytes`, **separately** from the shared
64 KiB array upload strip (`stagingCpuBytes`). The same reservation is visible in the source
queue's decoder budget: these are two views of one lease, not additive memory pools. The counters
include conservative native-state allowances, not measured heap allocations. Independent queues
only share a cap when explicitly given the same budget.

Initial queue admission still returns a capability miss if decoder memory is busy, permitting the
stream's documented whole-image fallback. **Reload readers** instead wait without opening files.
Pacing initial decode admission under burst loads is required before changing default PNG policy.

GPU allocation/upload/finalization use the existing queue, never a second scheduler. Publication
is atomic; errors preserve the stream's previous resident texture or placeholder. Eviction and
context-generation loss are recovered by the owning stream reopening the PNG. Direct queue callers
must provide their own `onLost` recovery, just as for direct cooked-source uploads.
Direct `enqueuePng` callers must also supply its optional `reopen` callback to enable row-backed
batching; without one, the GPU-only result cannot be promoted by this source-based path.

Decoding and reads are currently **synchronous on queue advancement**. Byte-bounded uploads do not
bound decoder time, file latency or driver time. This does not claim hitch-free loading; background
work and deadlines for decode operations remain separate work.

## Validation (2026-10-15)

- `haxe test-png-streaming.hxml`: native Neko codec/queue tests, plus all existing cooked queue
  tests. Filters, RGB/RGBA, alpha, 1-byte/17-byte/8-KiB IDAT splits, tiny/wide rows, a 32×8192
  image, exact bytes, invalid ranges, CRC/Adler/truncation/expansion/trailing data, metadata caps,
  unsupported features, shared decoder/upload admission, cancellation, late delivery, atomic
  failure, eviction and context recovery, plus row recipes, shared budgets, metadata reentrancy,
  async late delivery, changed layout and a deadline yield that keeps one reader and row position.
  **251,686 checks** pass on both Neko and C++.
- `haxe test-runtime.hxml`: existing browser regression suite plus explicit PNG capability-miss
  tests; this is **not browser PNG row decoding**.
- Existing native `strip_upload` and `streamed_textures` GPU regression scenarios also pass.
- `PngRowUploadGpuOracle`: called through the compile-flagged instance bridge (`png_rows`) at
  a safe boundary. Generated RGB/RGBA fixtures and a game's own art: 32×32 shield impact,
  256×256 crosshair, 102×102 armor icon and 1024×1024 stars. **2,254,344 checks**, exact rendered
  eager/row pixels before and after GL generation loss, no retained decoded pixels, one-row
  upload budget and clean GL state. Optional `GX_PNG_QA_PATHS` supplies semicolon-separated files.
- The 1024×1024 background reserved **155,663 decoder bytes** plus a **4,096-byte upload row**,
  versus its 4 MiB full decoded RGBA size. This is allocation-contract evidence, not native
  peak-memory instrumentation or a decode-speed benchmark.

Native GPU QA used the existing isolated application and matching private Lime source/NDLL pair
at `4929cc68`, as in the texture workload review. No installed or upstream Lime files were changed.

## Next

Memory-accounted batching reloads are implemented. Next pace initial decoder admission under bursts,
isolate blocking file/decode work where useful and profile real frame boundaries. Broader PNG
coverage requires explicit pixel/integrity tests; do not expand the capability gate merely by
accepting another IHDR value. Vulkan remains last.
