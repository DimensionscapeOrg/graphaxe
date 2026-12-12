# Canvas, Meshes, And Caching

Once you move past plain images and sprites, the next question is usually: do I need a drawing
surface, custom geometry, or a smarter way to reuse expensive scene content?

This chapter covers those three paths.

## Canvas

`Canvas` is Graphaxe's immediate-style drawing surface.

The important thing is that it still lives in the display tree. A canvas is not a parallel UI
framework or a one-off render callback.

That means canvas content still participates in:

- transforms
- masking and clipping
- filters
- flattening
- source caching

This is one reason Graphaxe themes work well. Theme skins can be generated with normal display-side
tools instead of forcing a separate rendering system.

### Gradient fills

`beginLinearGradientFill` and `beginRadialGradientFill` fill a path with a ramp, and are used exactly
where `beginFill` would be:

```haxe
graphics.beginLinearGradientFill(0, 0, 96, 96, 0xC98A4E, 0x7A4A1E)
    .drawCircle(48, 48, 48)
    .endFill();

// an inner radius of zero starts the ramp at the centre
graphics.beginRadialGradientFill(48, 48, 0, 48, 0xF5C77E, 0x3E301E)
    .drawCircle(48, 48, 48)
    .endFill();
```

Both take an alpha for each end, so a ramp can fade out as well as change colour, and then stops
between the ends:

```haxe
graphics.beginLinearGradientFill(0, 0, 96, 0, 0xF5C77E, 0x3E301E, 1.0, 1.0, [
    {offset: 0.4, color: 0xC98A4E, alpha: 1.0}
]).drawRect(0, 0, 96, 24).endFill();
```

An offset lies between 0 and 1, without either, and each is larger than the one before; anything else
throws. A radial gradient also takes a `Matrix` before its stops, to squash or turn it. Pass `null`
for none.

The coordinates are in the canvas' own space, the same space the drawing commands use. They
describe the ramp, not the shape, so a gradient under `drawRect` and a gradient under `drawCircle`
with the same numbers ramp identically.

### Pictures and holes

`beginBitmapFill(bitmap, transform, alpha, repeat)` fills with a `BitmapData`, once or as a repeating
tile.

`drawContour(coordinates, hole)` adds a closed polygon to the fill, or cuts one out of it:

```haxe
graphics.beginFill(0xC98A4E)
    .drawContour([0, 0, 96, 0, 96, 96, 0, 96])
    .drawContour([32, 32, 64, 32, 64, 64, 32, 64], true)
    .endFill();
```

### Rounded rectangles

There are two, and the difference matters:

- `drawRoundRect(x, y, width, height, ellipseWidth, ellipseHeight)` takes **ellipse diameters**.
  This is the Flash signature, kept because that is what the name has meant for twenty years.
- `drawRoundRectComplex(x, y, width, height, topLeft, topRight, bottomRight, bottomLeft)` takes
  **radii**, one per corner, in CSS order.

If you are working from a design measured in `border-radius`, reach for the second one. Passing a
radius to the first gives corners half as round as intended, and it compiles, so nothing tells you.

```haxe
// a chat bubble, square where it meets its own tail
graphics.beginFill(0x3E301E)
    .drawRoundRectComplex(0, 0, 240, 44, 4, 14, 14, 14)
    .endFill();
```

CSS order (top-left, top-right, bottom-right, bottom-left) because that is the order a design is
written in, and because two of the three backends take it that way natively. Note this differs from
OpenFL's `drawRoundRectComplex`, which reads top-left, top-right, bottom-*left*, bottom-right.

Radii too large for their edge are scaled down together rather than clamped one at a time, the way
CSS resolves the same overlap, so an over-rounded box becomes a stadium instead of folding inside
out.

### Checking two backends agree

A Windows build draws through NanoVG and keeps Cairo as a fallback. Other native targets draw through
Cairo, and HTML5 through the browser's canvas. Build for Windows with `-Dgx_canvas_cairo` to force
Cairo and compare the two.

`samples/canvas-fills` exists for this: it draws the gradients, the per-corner radii, an
over-radiused box, and a row of flat alpha swatches, so the two can be compared pixel for pixel.

### How sharp a canvas is

A canvas is drawn at the scale of the window's contents. Set `resolution` to fix its pixels to a unit,
or `resolutionScale` to multiply them, for a canvas that is zoomed into. It is as large as what is
drawn in it, unless `rasterBounds` gives it a rectangle to keep to.

For a plain circle, ellipse, rounded rectangle or polygon that needs no canvas, there is
`gx.display.Shape`, which draws them as geometry.

## Mesh And MeshBatch

Use `Mesh` when you need explicit geometry.

Use `MeshBatch` when you have a lot of compatible geometry and want to merge it deliberately ahead
of time.

That makes `MeshBatch` the right tool when:

- you generate geometry yourself
- you have many small compatible meshes
- the geometry is mostly static

It is not a replacement for atlases, texture arrays, or caching. It is specifically a geometry
ownership and consolidation tool.

## Source Caching

`DisplayObjectContainer.cacheMode = CacheMode.SOURCE` is the automatic subtree caching path.

This is a very practical feature for real projects because a lot of content is "mostly static" but
not truly frozen:

- panels
- decorated HUD groups
- themed control clusters
- scene assemblies with occasional updates

Source caching is a good first choice when the subtree is expensive enough to matter but still
changes from time to time.

## Flattening Vs Source Caching

These two tools are related, but they fit different mindsets:

- `flatten()` is a manual snapshot
- `cacheMode = SOURCE` is an automatic live cache

Choose `flatten()` when:

- you know exactly when to rebake
- the subtree is basically done
- you want the simplest steady-state render path

Choose source caching when:

- the subtree remains a living component
- you want Graphaxe to rebuild the cache when needed
- convenience matters more than full manual control

## Practical Rule Of Thumb

If the content still feels like a component, try source caching first.

If it feels like a finalized stamp of art or a self-contained decorative effect, flattening is
usually cleaner.

If the real problem is too many tiny pieces of custom geometry, that is when `MeshBatch` should
enter the conversation.

## Tips

- Keep canvas content in the display tree unless you genuinely need lower-level GPU control.
- Use `MeshBatch` for geometry problems, not as a general performance superstition.
- Cache only when the subtree is expensive enough to justify the offscreen work.
- Revisit the [Batching](../rendering/batching.md) chapter before reaching for caching as the first
  answer.
