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
  The renderer's `GLResourceOwner` adapter uses `retire()` to remove it and make
  outstanding aliases inert after the driver deletion succeeds.
- After the namespace is lost, call `abandon()` **before replacement allocations
  are registered**. It deregisters native finalizers, zeros old wrapper IDs and
  releases their internal references. Held aliases cannot address reused names.
- Abandonment is idempotent. A conflicting replacement registration rejects the
  entire operation before mutation; late cleanup must not erase its registry
  entry. It cannot undo deletion requests already queued before ownership began.

Registry results are converted to typed `GLObject` values before identity checks;
on C++, the raw CFFI `cpp.Object` return is not an interchangeable comparison operand.

## Who owns what

- **`GLRenderContext`** passes all seven kinds of GL resource through its `GLResourceOwner`: retained geometry,
  the buffers of standalone meshes, probes, temporary render targets, shaders that failed to compile, and the
  surfaces it composes video on. A mesh keeps the owner it came from, so resetting the context can't delete a
  reused ID through an old handle.
- **`gx.rendering.GLResourceOwner`** is public, for a renderer of your own. In a browser its methods are the
  ordinary GL calls; `dispose`, `abandon` and `buffers` do their work on native targets only. GXE's 3D renderer
  uses it for its programs, buffers and instance data.
- **NanoVG** has raw GL names, not Lime wrappers. Its bridge has an `abandon` that clears the names and then runs
  NanoVG's own destructor without any GL call. Canvas caches belong to one `GLRenderContext`, so losing or
  disposing one window's leaves the others alone.
- **`Video`** closes its Lime session when the context is lost, and keeps the source, position, volume, pan and
  whether it was playing. The next draw opens it again. Textures of the decoder are borrowed, and never adopted
  or deleted.

Borrowed binding snapshots belong to nobody here. Ownership is dealt with where resources are made and deleted,
not on each draw.

## Lifecycle events

The runtime tells owners outside it, with two events that don't bubble:

- `Event.CONTEXT_LOST`: GPU work is suspended, and nothing has been abandoned or made again yet. A listener may
  abandon its own names, but must not call GL or activate a window. A second loss sends nothing more.
- `Event.CONTEXT_INVALIDATING`: before a live context is reset, or the runtime disposed. A listener releases
  what it has in the ordinary way, with the context current. It isn't sent for a loss.

An error a listener throws during a loss is reported as `contextLoss`, and the runtime stays suspended: it does
not go on with handles that may be stale.

A closing window is activated first, then its runtime and device are released, and only then is it taken off the
list of windows, so that owners can delete their resources with their own context current.

## What isn't done yet

Native `GLRenderContext.abandonContext()` returns `false`: a lost native context is not recovered by itself. Browsers
recover. Before it can be turned on for native targets:

1. Lime has to rebuild its context wrappers when a context is restored, and the application has to be built with a
   Lime whose video decoder checks that its own context is current before it unlocks textures.
2. Losing every context of a share group has to be told apart from losing one window's, whose shared resources
   are still alive.

## Tests

`ContextRestoreWebGlTest`, in the browser suite, loses and restores a real WebGL context. The native scenarios need
Windows, C++ and a graphics driver: `native_context_ownership`, `native_renderer_ownership`, `nanovg_ownership`,
`native_video_ownership` and `engine_window_close`. They destroy a context, make a new one, reserve the same
numbers on purpose, and compare the picture drawn before and after. They don't cover a driver reset, or sleep and
wake. See [Graphics Tests](../testing/graphics-tests.md) for how to run them.
