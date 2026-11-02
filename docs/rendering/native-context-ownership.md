# Native GL resource ownership

## Loss-time contract

Lime registers native GL wrappers by resource type and numeric name. Dropping a
wrapper can queue that name for deletion by a later GL call. A replacement context
can reuse the number before that queue drains. Ordinary cache invalidation is not
a safe substitute for loss-time ownership cleanup.

`gx._internal.lime.rendering.NativeGLResources` provides the native-only ownership
primitive. It does not select a renderer, allocate storage or issue GL commands.

- Add each resource allocated by the owner, with its `GLObjectType`. Borrowed
  binding snapshots, Lime video frames and other owners' resources do not belong
  in the set. Duplicate additions are idempotent.
- Keep the set alive for that generation. Its references prevent early GC from
  queuing deletions while the resource still belongs to the owner.
- After normal explicit deletion, remove the wrapper from the set.
  The renderer's `GLResources` adapter uses `retire()` to remove it and make
  outstanding aliases inert after the driver deletion succeeds.
- After the namespace is lost, call `abandon()` **before replacement allocations
  are registered**. It deregisters native finalizers, zeros old wrapper IDs and
  releases their internal references. Held aliases cannot address reused names.
- Abandonment is idempotent. A conflicting replacement registration rejects the
  entire operation before mutation; late cleanup must not erase its registry
  entry. It cannot undo deletion requests already queued before ownership began.

Registry results are converted to typed `GLObject` values before identity checks;
on C++, the raw CFFI `cpp.Object` return is not an interchangeable comparison operand.

## Verified foundation, not full renderer recovery

The opt-in C++ Windows `native_context_ownership` scenario creates unshared WGL
contexts on the existing window DC. It destroys the original test context,
abandons its ownership set while **no context is current**, then creates a new
test context and deliberately allocates the same numbers. The application's
original context remains alive and is restored afterward. No SDL or Lime source,
driver settings or desktop configuration is changed.

Verified on 2026-11-06 with Haxe 4.3.7, the Lime 8.4.0 source checkout at
`efcde1f6823bcb0af081bd915728d654e4008ed0` and its current Windows64 `lime.ndll`,
the isolated libhxcpp 6.0.0 QA runtime and Windows x64 / NVIDIA RTX 5070:

- With abandonment omitted: **42 failed checks**, three actual namespace
  replacements, 21 deliberately reused names. Old aliases and registrations
  remain. This intentionally broken baseline exits with failure.
- With abandonment enabled: **204 checks pass** across buffers, textures,
  framebuffers, renderbuffers, programs, shaders and VAOs. Coverage includes
  duplicate addition, rejection of borrowed handles, atomic rejection of late
  abandonment, explicit retirement, old-alias invalidation, registry identity
  after GC and survival of the application's foreign texture.
- Existing native binding ownership: **174 checks pass**. Live-context host
  lifecycle: **31 checks pass**, still explicitly `physicalContextLoss:false`.
- Browser runtime: **308,251 successes**, zero errors/failures, one ignored test.

The test's `physicalContextLoss:true` certifies destruction of its isolated native
contexts, **not** a GPU reset, sleep/wake recovery or full GX/GXE scene recovery.
Application-owned capture confirms the host still renders after the probes.

## GX renderer integration

All seven allocation/deletion types in `GLRenderContext` now pass through its
`GLResources` owner, including retained geometry, standalone mesh buffers, probes,
temporary render targets, shader failure cleanup and GX-owned video composition
surfaces. Borrowed binding snapshots and Lime decoder textures are not adopted.
The browser adapter inlines the existing GL calls without a native ownership map.

Normal invalidation/disposal deletes remaining owned native storage, including
base buffers/programs previously only dropped from caches, and makes external
aliases inert. A mesh retains its originating owner for explicit disposal;
resetting a generation cannot delete a newly reused ID through its old handles.
Native default-VAO retirement includes all owned buffers. Resource owners and
individual meshes still need their ordinary explicit disposal; ownership is not
a replacement for that lifecycle.

The private native abandonment path clears registered GX names and CPU caches
without GL calls. **Production native `abandonContext()` still returns false**:
the test enables that private path only in an opt-in subclass without external
renderers. NanoVG invalidation is deliberately skipped during abandonment, not
mistaken for loss-safe destruction. Its ownership still has to be implemented.

`native_renderer_ownership` adds **5,865 passing checks**, three actual WGL context
replacements and **63 reused GX resource IDs**. It checks exact texture/source-cache/
glyph/standalone-mesh pixels, one generation increment, registry and GPU-storage
survival after GC, immediate mesh-buffer retirement, normal context disposal and
failed texture-upload cleanup/retry. It reserves separate raw names around the
surviving host's registry entries; it does not reset that host or the GPU driver.
Its JSON labels the scope as GX-owned resources, excluding NanoVG, GXE and native
video producers. The original 204-check ownership test also still passes.

The final C++ native matrix passes binding ownership 174, lifecycle 31, retirement
115, renderer chain 2,094, geometry layout 559, vertex attributes 2,220, submission
364, target failures 68, target lifetime 109, copy lifetime 56, capability probing
976 and video composition 640 checks. All eight native video profiles pass 1,037
checks including the host's capture pixels. HL compilation succeeds; no new HL
physical-context-recreation run is claimed. Browser runtime still passes 308,251
successes with zero errors/failures and one ignored test.
GXE's real WebGL recovery extension still passes 140 checks. Its Neko recovery,
renderer lifecycle, batch-warmup and publication smoke tests pass 140/11/38/144
checks respectively; these compatibility runs do not certify native 3D recovery.

## Integration still required

The primitive is deliberately not yet used to enable native
`GLRenderContext.abandonContext()`. Its restore-time fallback is unchanged.

1. Give external renderers a loss-time notification, then wire GXE shader and
   geometry ownership into it before new allocations can register their names.
2. Implement NanoVG's CPU-only destruction separately: its raw native names do not
   participate in Lime's wrapper registry. Preserve other live window owners.
3. Validate producer-owned native video resources without adopting borrowed frame
   textures. Current Lime has context-aware decoder texture cleanup; that is not
   a substitute for a recreated-context GX video test.
4. Extend the physical recreation fixture to include 3D pixel
   parity and external producers. Only then enable the native loss-time path and
   coordinate a real sleep/wake run.

Ownership bookkeeping belongs on allocation and retirement paths, not per draw.
This mechanism supplies GX's lower-level ownership contract; it imposes no GXE
asset-residency or automatic-batching policy on GX users.
