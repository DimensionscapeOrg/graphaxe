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

## Integration still required

The primitive is deliberately not yet used to enable native
`GLRenderContext.abandonContext()`. Its restore-time fallback is unchanged.

1. Route GX allocation/retirement sites through an owner for each generation,
   including standalone mesh handles, retained geometry, probes and failure paths.
2. Give external renderers a loss-time notification, then wire GXE shader and
   geometry ownership into it before new allocations can register their names.
3. Implement NanoVG's CPU-only destruction separately: its raw native names do not
   participate in Lime's wrapper registry. Preserve other live window owners.
4. Validate producer-owned native video resources without adopting borrowed frame
   textures. Current Lime has context-aware decoder texture cleanup; that is not
   a substitute for a recreated-context GX video test.
5. Extend the physical recreation fixture to full texture/cache/glyph/3D pixel
   parity and external producers. Only then enable the native loss-time path and
   coordinate a real sleep/wake run.

Ownership bookkeeping belongs on allocation and retirement paths, not per draw.
This mechanism supplies GX's lower-level ownership contract; it imposes no GXE
asset-residency or automatic-batching policy on GX users.
