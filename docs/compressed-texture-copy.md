# Resident compressed texture copies

The native GL adapter can prepare compatible compressed array layers directly from an
already-resident standalone texture. This is a transfer optimization, not an asset manager
or an additional batching policy. GXE's normal admission and preparation path uses it without
changing source ownership, publication, deadlines or byte allowances.

## Enabling

Build with `-D gx_gl_copy_image` and a Lime build providing `GL.supportsCopyImage` and
`GL.copyImageSubData`, including the matching native library. Without the define GX builds
against older Lime versions and retains its bounded upload/reload implementation. The native
binding is required only for this opt-in build; it is not shipped in GX's native library.

At runtime the adapter requires desktop OpenGL 4.3 or `GL_ARB_copy_image`, a resolved native
entry point, and compressed array storage support. Browser, GLES, Vulkan and builds without
native CFFI keep the existing path. They are not made capable by the define.

`GLRenderContext.compressedTextureCopiesEnabled` defaults to true; set it false to compare
with bounded uploads. `supportsCompressedTextureCopy()` reports detected capability, not
the toggle. Query after context initialization. Context recreation resolves capability again.

## Transport and lifetime

- Source and destination have identical compressed format, dimensions and authored mip layout.
  Copies preserve encoded blocks; no conversion, decompression or GPU readback is performed.
- The source must have a completed, current-revision native `TEXTURE_2D` handle in this context.
  Preparation never uploads an absent original just to obtain a copy source. Originals already
  in arrays, pending uploads and stale revisions use the existing transfer path.
- A compressed `TextureReplica` carries a borrowed `TexturePayloadSnapshot`. The adapter validates
  this link before resolving the original handle. Disposing a replica does not dispose its source.
- Retained blocks or a valid bounded reload recipe are still mandatory for admission and recovery.
  Arbitrary unrecoverable GPU textures do not become eligible.
- `TextureArrayPreparation.next` optionally returns metadata-only `gpuCopy` regions. Coordinates
  are in texels; work advances in integral compressed block rows, including final edge blocks and
  small mips. A region advances only after successful submission and acknowledgement.
- Allocation remains a separate preparation step. Every copied byte consumes the existing logical
  transfer quota (`uploadedBytes`); `copiedBytes` is the GPU-copy subset, not an extra allowance.
  Copy calls/bytes have separate GL counters; they do not increment CPU upload-call counters.
- GL allocation checks the cooperative deadline after texture-name creation. If it exhausts the
  deadline, it retains the unpublished name and frozen plan and
  returns `allocationPending=true`, with zero allocated/transfer bytes. Retry the same family;
  error pre-checks, binding/sampler setup, storage allocation and verification remain indivisible.
  Error/binding state is context-global, so yielding within this transaction could repeat a slow
  pre-check indefinitely under concurrent rendering. Cancellation, source changes and context
  loss retire a name-only handle just like a partial generation. No pending handle is sampleable.
- Copy selection opens no input and allocates no reload strip. Missing residency falls back per
  region. A rejected native copy disables the optimization for that context generation and retries
  the same unacknowledged rows from retained blocks or the bounded source recipe. An upload failure
  still retires the partial generation normally. Nothing samples an incomplete array.
- A prepared array with no ready transfer region (sub-row allowance, pending source, or a yielded
  deadline) does not bind its texture, change unpack alignment or drain driver errors. CPU source
  polling and validation can still run; zero transfer bytes are not a claim of zero CPU work.

The driver calls are ordered on the same GL context. No scheduling work, texture ownership or
engine promotion policy is moved into Lime. The binding follows
[ARB_copy_image](https://registry.khronos.org/OpenGL/extensions/ARB/ARB_copy_image.txt): callers must
check context support, completeness, format compatibility and block alignment. Its boolean return
only acknowledges availability/submission; GL errors still determine success.

## Validation

`TextureRowReloadTest` covers metadata-only selection, budget/deadline yields, same-row fallback,
acknowledgement identity, source revocation and authored mip progression. `CompressedTextureCopyGpuOracle`
checks native linear/sRGB five-level BC7 chains, NPOT edge blocks, byte quotas, pixel parity, missing
resident fallback without implicit upload, and controlled GL rejection/retry. GXE's
`StreamedTextureResidencyGpuOracle.runCopies` checks GPU-only source streams through promotion,
recovery, compaction and cancellation. Readbacks belong to these correctness tests, not production.
`TextureArrayDeadlineGpuOracle` also checks that a sub-row allowance leaves GL unpack state unchanged.
It covers name-only resume, cancellation, eager pixel invalidation, independent stale-plan rejection
and context-generation recovery without relying on a driver call being slow enough to cross a deadline.

With `-D telemetry`, existing profiler zones split `texture.array.allocate` into `validate`, `create`,
`precheck`, `setup`, `storage`, `errors`, `verify` and `register` children. These are CPU wall scopes,
not GPU timings; the enclosing scope includes the children. Registration may occur twice in a call
(name ownership, then verified storage accounting). Calls compile out without telemetry. GXE's
`TextureArrayAllocationProfile` repeats raw and compressed allocation over real render frames and
checks zone balance on successful, yielding and throwing paths.

This is not a cross-driver certification or an assertion that driver calls cannot block. Byte quotas
and deadline checks bound submitted work, not the duration of an indivisible GL operation.
