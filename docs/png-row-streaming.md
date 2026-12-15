# Native PNG row streaming

`PngRowDecoder` and `TextureUploadQueue.enqueuePng` decode an owned asset input into ordered RGBA
rows without constructing a complete `BitmapData` or decoded image. `TextureStream.addPath`
can select this path with `TextureStreamOptions.pngRowUploads = true`, in addition to the existing
`chunkedUploads` option. It uses the runtime's queue or an explicit shared `uploadQueue`.

This is **opt-in**, not a change to ordinary image loading or GXE's default asset policy.
Completed stream-owned PNG row uploads are GPU-only and expose a **bounded array-promotion row
recipe**. GXE's existing discovery/admission/preparation path consumes it without a PNG-specific
scheduler. Keeping the loading option opt-in separates this correctness milestone from a default
loading-policy rollout. Native background reads/decoding are separately opt-in through a borrowed
worker executor; the frame comparison below does not justify a universal default-policy change.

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
With the opted-in stream, a miss at header probing or pre-IDAT codec startup uses the normal loader and records
`TextureStreamEntry.fallbackReason`; selected row loads report `loadPath == "png-rows"`.
Unsupported texture options (mips, repeat, forced POT, render targets), non-streaming inputs or
an individually oversized row/decoder requirement also select explicit whole-image compatibility. Such a fallback
**is not bounded decoding**. Temporarily busy decoder memory only waits, never selects a fallback.
Later decode/checksum errors fail the in-flight job, rather than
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
and peak decoder reservations; a PNG ticket reports actual encoded bytes read. Synchronous cancellation frees
decoder input/state immediately. Active worker jobs retain their input/reservation until their
current read finishes; publication is revoked immediately, without waiting for IO. GPU storage is
retired at the existing safe queue boundary.
Completion releases the reservation before callbacks. One complete RGBA row must fit both upload
and staging limits. Read counts never exceed the 8 KiB input window.

`TextureDecoderBudget` is a backend-neutral owned-reservation primitive. The queue exposes its
`decoderBudget`; its optional constructor argument lets explicit queues share that same
allowance (its `limit` supplies `maxDecoderBytes`). Original PNG jobs reserve their exact frozen
working allowance before any codec/provider startup work. Stream-generated reload recipes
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

### Paced initial admission

`enqueuePng` probes **33 bytes** (PNG signature, IHDR, CRC) without allocating decoder rows,
input windows or inflater state. It freezes dimensions/options and the per-decoder allowance,
reserves the eventual GPU bytes, and queues the owned input in the existing upload queue. Waiting
jobs retain one independent source and small metadata objects, not decoded/encoded image copies.
Their number remains limited by `maxEntries`; pending GPU reservations also retain their limit.
The source is already open, unlike a reload recipe waiting for memory. File opening/header probing
are still synchronous and not paced by this decoder-start allowance.

Queue advancement starts at most **one PNG decoder per step** by default. The final constructor
argument, `maxDecoderStartsPerStep`, can select a higher positive count; the existing eight-work-unit
ceiling still applies. `lastDecoderStarts` and `waitingDecoderCount` expose admission progress.
Memory-busy/startup-throttled entries do not consume work units or starve an active decoder; all
inspection remains bounded by `maxEntries`. Existing byte, GPU-memory and safe-render-scope checks
remain intact. A single small staging strip may intentionally submit less than the aggregate
byte limit per step, so tighter memory/staging limits can require more loading boundaries.

The header is revalidated on codec startup. Metered inputs count all successful reads, including
that additional 33-byte probe: completed queue tickets normally report `fileLength + 33`, while
direct decoders still read the image once. Format/ancillary features unsupported before IDAT are
reported asynchronously through the ticket error callback; `TextureStream` can then explicitly
choose whole-image compatibility before any row submission. Corruption is still an error; an
unsupported feature encountered after source preparation does not silently change loading paths.
Cancelling waiting work closes its source immediately, without creating a codec/GPU allocation.

GPU allocation/upload/finalization use the existing queue, never a second scheduler. Publication
is atomic; errors preserve the stream's previous resident texture or placeholder. Eviction and
context-generation loss are recovered by the owning stream reopening the PNG. Direct queue callers
must provide their own `onLost` recovery, just as for direct cooked-source uploads.
Direct `enqueuePng` callers must also supply its optional `reopen` callback to enable row-backed
batching; without one, the GPU-only result cannot be promoted by this source-based path.

Without an executor, decoding and reads remain **synchronous on queue advancement**. Byte-bounded
uploads do not bound decoder time, file latency or driver time. Neither path claims hitch-free loading.

### Native worker execution

`TextureUploadQueue` accepts an optional final `pngExecutor:ITextureWorkExecutor`, followed by
`workerStripBytes` (64 KiB default). One explicitly owned executor can serve several queues and
their immutable reload recipes. `TextureWorkExecutor` is a bounded adapter over Haxe's standard
`sys.thread.FixedThreadPool`, not a new thread-loop implementation or an asset scheduler. Its
default is one worker/eight accepted jobs, including running jobs. Applications may instead adapt
an existing pool through `ITextureWorkExecutor`; GX adds no engine/Crossbyte dependency.

```haxe
var worker = new TextureWorkExecutor(1, 8); // Create once at a loading/lifecycle boundary.
var uploads = new TextureUploadQueue(
    function() return context, context.isFrameActive, null,
    262144, 262144, 134217728, 256, 65536, 1048576, null, 1, worker, 65536
);
var options = new TextureStreamOptions();
options.pngRowUploads = true;
options.uploadQueue = uploads;
var stream = new TextureStream(runtime.assets, options, runtime);
// Explicit queues must be advanced outside rendering, before sampling their textures.
// At teardown: stream.dispose(); uploads.dispose(); worker.shutdown();
```

This requires the proven C++/Neko codec path **and** an `IWorkerAssetByteSource`. The marker permits
exclusive transfer of `readAt`/`close` to a worker, never concurrent access; ordinary custom providers
are not moved implicitly. The native file source implements it. Resolution, opening and the
33-byte initial header probe still happen on the owner; subsequent codec startup, reads, filters,
inflate and integrity checks run on the worker. This is not asynchronous path resolution or
background KTX2 loading. Eager APIs, browser behavior and default runtime queues are unchanged.

Each background reader owns one reusable RGBA mailbox strip, rounded down to complete rows and
bounded by `workerStripBytes` and the image size. It is **additional to the codec allowance** and
charged to the same aggregate `TextureDecoderBudget` before admission. The owner upload strip is
separate; a one-row upload quota does not require one worker job per row. Small images can fit in
one bounded strip; no full-image-sized allocation is requested for large images. Completed strips
can be consumed partially, and the next strip is prefetched only when the previous one has been
copied out. A busy executor or budget yields, never causes whole-image fallback. There is at most
one in-flight task/strip per reader, not an unbounded decoded-row queue.

The initial worker task validates metadata and begins filling that first strip immediately.
Metadata readiness is visible while it runs, so the owner can overlap GPU allocation with decode
instead of waiting another frame to request pixels. A later first-strip failure retains its
post-metadata stage even if it occurs before the first owner poll; it cannot accidentally select
whole-image compatibility. The existing memory, byte, startup and publication limits are unchanged.

`TextureUploadTicket.backgroundDecode` reports the selected CPU path. A non-transferable source,
unsupported target, or allowance too small for the configured worker strip keeps the existing
synchronous path explicitly visible through this property. A shut-down executor fails admitted
background work instead of silently executing it inline. Reload recipes perform the same source
capability checks and share the original queue's executor/budget; their strip is also capped by
the 64 KiB array-reload staging contract. The caller must keep the borrowed executor accepting
until all dependent queues/recipes are disposed, then shut it down. Shutdown drains accepted jobs
without blocking; it does not implicitly dispose textures/readers.

`IAsyncTextureRowReader.tryReadRows` is the nonblocking transport capability used by array plans:
zero means pending, positive values are complete copied rows, and requested counts may change
between polls. It never retains caller storage. Consumers must not call synchronous `readRows`
to wait for a background strip. GL allocation/upload/finalization, stream publication and all
application callbacks remain on the owner. Worker mailbox locks never cover decoding/reads;
reservations are synchronized so worker cleanup cannot race aggregate admission. Cancellation
and queue disposal never close a source being read or release its allowance prematurely.

The native worker tests cover RGB/RGBA/filter/chunk parity, changing partial requests,
single-strip prefetch, bounded executor admission, concurrent reservations, queued cancellation,
blocked-read cancellation, shutdown, corrupt final data, changed layout, late input, shared-budget
reloads and array yields. Queue tests cover render-thread callbacks/GPU operations, generation
loss during blocked IO, 36-request bursts and visible synchronous selection.

## Tests

- `haxe test-png-streaming.hxml` runs the codec and queue tests on Neko: filters, RGB and RGBA, alpha, split IDAT
  chunks, tiny and wide rows, invalid ranges, checksums, truncated and trailing data, unsupported features, shared
  budgets, cancellation, eviction, context recovery and reloads.
- `haxe test-runtime.hxml` checks that a browser, which can't decode by rows, says so and loads the whole image.
- `PngRowUploadGpuOracle` compares a picture loaded by rows with the same one loaded whole, pixel for pixel, before
  and after the context is lost. It needs a native graphics driver. `GX_PNG_QA_PATHS` names more files to compare,
  separated by semicolons.

A 1024x1024 picture reserves about 152 KiB for decoding and a 4 KiB row for uploading, where the whole decoded image
is 4 MiB.

## Limits

Finding, opening and reading the header of a file happens on the calling thread. A worker lowers the time spent
there, and a load takes longer in total. Compare both on your own content before you change the number of workers or
the size of a strip.
