# Render Textures And GPU Views

Graphaxe has several ways to do offscreen rendering, but the two public building blocks you will
reach for directly are:

- `RenderTexture`
- `GPUView`

Use them when your code should explicitly own the offscreen work instead of relying on Graphaxe's
built-in caching or filter systems.

## RenderTexture

`gx.textures.RenderTexture` is a `Texture` backed by an offscreen `RenderTarget`.

You normally create one through:

```haxe
var target = runtime.createRenderTexture(width, height, true, true, 1.0);
```

Use a render texture when:

- you want to capture display-list output offscreen
- you want to reuse that captured result later in the scene
- one effect or composite should be reused across several draws

## Drawing Into A RenderTexture

`draw(...)` renders a display object into the texture.

That is the direct path when you want to say "render this subtree here, offscreen, right now."

The FX Reactor showcase scene uses render textures as part of its effect stack, then previews one
of the offscreen targets in the scene with:

```haxe
offscreenPreview = new Image(waveRenderTexture);
```

That is a very Graphaxe pattern: render offscreen, then treat the result like any other texture.

## Bundled Offscreen Draws

`drawBundled(...)` groups several offscreen draws into one managed bundle.

Use it when:

- one render texture needs several draw steps in sequence
- you want the runtime to keep that work under one offscreen session

This is cleaner than manually beginning and ending every offscreen phase yourself, and it makes the
intent obvious in code.

## Offscreen Work Is Measured

Graphaxe tracks offscreen work in runtime metrics, including:

- `offscreenPassCount`
- `offscreenDrawCallCount`

That is worth remembering because render textures, filters, flattening, and source caching all show
up in the same general budget conversation.

## GPUView

`gx.display.GPUView` is the display-list bridge for custom GPU drawing.

It renders custom GPU work into an internal render texture and then draws that texture back through
the normal scene.

Use it when:

- the content is easier to express as GPU work than as normal display objects
- you still want it to live in the scene tree
- you want invalidation or continuous redraw behavior on the object itself

The showcase shell and FX demos both use `GPUView` for backdrop-style rendering that still behaves
like ordinary scene content.

## A Real Example

From the showcase shell:

```haxe
backgroundGpu = new GPUView(STAGE_WIDTH, STAGE_HEIGHT, function(context)
{
	var t = shimmerTime;
	var red = Std.int(4 + (Math.sin(t * 0.23) * 0.5 + 0.5) * 10);
	var green = Std.int(12 + (Math.sin(t * 0.41 + 1.1) * 0.5 + 0.5) * 26);
	var blue = Std.int(20 + (Math.sin(t * 0.53 + 0.6) * 0.5 + 0.5) * 30);
	context.clear((red << 16) | (green << 8) | blue, 1.0, true, false);
});
backgroundGpu.continuous = true;
```

That is a great example of using GPUView for something custom without tearing a hole in the normal
display model.

## GPUView Lifecycle

`GPUView` is invalidation-driven.

It will:

- sync when it reaches the stage
- rerender when `invalidate()` is called
- rerender every frame when `continuous` is `true`

That makes it much easier to reason about than a free-floating render callback.

## Offscreen Ownership Matters

This is one of the places where Graphaxe is pleasantly explicit.

`GPUView` owns its internal render texture. When the view is disposed, its backing texture is
disposed too.

`RenderTexture` is different. If your code created it directly, your code owns it directly.

That is the rule to build habits around:

- `GPUView` is a managed offscreen surface
- `RenderTexture` is an explicit offscreen resource

The same mental model also helps with flattening and source caching:

- flattened snapshots are owned by the display object that asked for them
- source-cache textures are owned by the container that enabled source caching

## Backend Support

`GPUView` is backend-dependent.

In the current implementation:

- `supported` is `true` only when the active backend is known and usable
- calling `sync()` on an unsupported backend throws a `StateError`

This is good API behavior. You can feature-gate it honestly instead of pretending every target has
the same capabilities.

## GPUContext

The render callback receives a `GPUContext`, which exposes:

- `backend`
- `runtime`
- `view`
- logical and pixel dimensions
- `clear(...)`
- `requestRedraw()`
- `prepareTexture(texture)` for the original raw 2D handle
- `prepareTextureBinding(texture, scratch, allowArrays, allowRegions, repeat)` for
  explicit current sampling transport, with shader capabilities off by default
- `getGLInstancingContext()` for optional indexed GL/WebGL instancing transport;
  check support and restore all divisors/instance attributes after external draws

That is enough context to render deliberately without reaching into Graphaxe internals.
Bindings are draw-local. Packed regions require the returned UV transform and edge
clamp; array layers require an array shader. See
[external sampling contracts](../../docs/texture-placement.md#external-gpu-sampling-bindings).

## When To Use Which

Use `RenderTexture` when:

- you are capturing display-list content
- you want an explicit reusable offscreen texture

Use `GPUView` when:

- the content starts as custom GPU logic
- you still want it to behave like a display object

## Tips

- Treat offscreen rendering as a visible cost and a powerful tool, not as an invisible trick.
- Use `RenderTexture` when you want explicit ownership of the captured result.
- Use `GPUView` when the thing you are drawing really is a custom GPU surface in scene clothing.
- Dispose custom `RenderTexture` instances deliberately when their owner dies.
- Profile offscreen pass count when render textures and filters start piling up.

For the broader cleanup story around owned resources, read
[Ownership, Disposal, And Cleanup](../runtime/ownership-disposal-and-cleanup.md).
