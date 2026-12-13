# Display Tree

Graphaxe is a display-list engine first.

That is not just a historical detail. It shapes the whole framework. Display objects are not only
for drawing; they are also how Graphaxe thinks about input, focus, masking, filtering, caching, and
scene ownership.

If you come from Flash, Starling, or OpenFL, the model will feel familiar. If you are coming from a
more ECS-heavy engine, the important thing to know is that Graphaxe expects a lot of scene behavior
to live directly in the object tree.

## The Core Object Model

`gx.display.DisplayObject` is the base class for anything that can appear on stage.

Its job is to own the state that makes an object part of a scene:

- position, scale, rotation, skew, and pivot
- visibility and alpha
- masking and clipping
- filters and blend mode
- hit testing and cursor hints
- links back to `parent`, `root`, `stage`, and `runtime`

That last group matters more than it looks. It means a child object can usually discover the
runtime services it needs once it is mounted, without extra wiring everywhere.

## Containers And Ordering

`DisplayObjectContainer` adds the child list.

That gives you the familiar scene operations:

- `addChild(...)`
- `addChildAt(...)`
- `removeChild(...)`
- `removeChildren(...)`
- `setChildIndex(...)`
- `swapChildren(...)`
- `sortChildren(...)`

The two rules to remember are simple:

- child order is render order
- child order is also hit-test priority

If something draws in front, it is usually also the first thing that gets a chance to handle the
pointer.

`interactiveChildren` is another useful knob. When it is `false`, the container can behave like one
interactive surface even if it has many child objects inside.

Keeping a list in order is cheap. `sortChildren(...)` looks for the children that are out of place and
moves only those, so a world that draws what is nearer over what is farther can sort its objects every
frame. Where nothing moved, it costs one comparison for each child and draws nothing again.

## Only What Is On The Screen Is Drawn

A container's children that are off the screen are left out of the frame, with everything in them, and so
are those outside a clip rectangle they are in. You don't have to hide them or take them off the stage: a
world of thousands of objects costs about what the few hundred in view do, and a long list what its
visible rows do.

Graphaxe knows where an object draws from its own pictures and those in it, which it measures once and
again when one of them changes. It makes no difference to anything but the frame's time: an object that is
left out still gets its events, still runs its tweens, and still has its bounds.

These are always drawn, as where they draw isn't known beforehand:

- an object with a `filter` or `backdropFilter`, and one that is flattened
- a sprite turned in 3D
- particles, tile maps, canvases, videos and render views (a tile map leaves out its own tiles)
- a mesh whose shader moves its vertices, or whose `Material` subclass does
- a container with any of these in it, though what else is in it is still looked at one by one

`RenderStats.drawnObjects` and `RenderStats.skippedObjects` count both kinds each frame, and the
[profiler](../rendering/telemetry-and-profiler.md) shows them.

When the stage is drawn smaller than the screen or antialiased, `nativeResolution` keeps a layer such as a HUD
[at the screen's own size](../rendering/performance-and-capabilities.md#slow-graphics-cards-and-smooth-edges).

## Stage, Root, And Runtime

`GraphaxeRuntime` creates the `Stage`, builds your root, and adds that root to the stage.

In normal app code:

- your root is usually a `Sprite`
- child objects discover `stage` and `runtime` after they are on stage
- input, focus, and rendering all flow through the same tree

This is why `ADDED_TO_STAGE` is still such a useful event in Graphaxe. It is the moment a display
object stops being "just data in memory" and starts being part of a live runtime.

## Coordinate Spaces

Graphaxe keeps coordinate helpers on `DisplayObject`, which is exactly where you want them in day-
to-day work.

The most useful ones are:

- `localToGlobal(...)`
- `globalToLocal(...)`
- `getBounds(...)`
- `getLocalBounds(...)`
- `getTransformationMatrix(...)`
- `alignPivot(...)`

`x` and `y` are where an object's pivot is in its parent, or its own origin while it has no pivot, however it is
scaled, turned or skewed. `width` and `height` are the size of the box round it there, its own scale counted,
whether it has a parent yet or not. Setting one changes the scale.

`alignPivot(...)` is especially handy for centering art, rotating around a chosen edge, or turning a
plain `Image` into something that behaves like a card, dial, or floating badge.

## Lifecycle And Events

Display objects participate directly in the normal scene lifecycle.

The events you will care about most are:

- `ADDED`
- `ADDED_TO_STAGE`
- `REMOVED`
- `REMOVED_FROM_STAGE`
- `ENTER_FRAME`
- `RENDER`
- `FOCUS_IN`
- `FOCUS_OUT`

This is one of the places Graphaxe feels very cohesive. UI controls, text inputs, images, tilemaps,
and custom scene objects all live in the same event world.

## Removal Is Structural, Disposal Is Ownership

This distinction becomes more important as soon as your app has real scene flow.

Graphaxe gives you both:

- structural tree changes like `removeChild(...)`
- ownership-ending cleanup like `dispose()`

That is why methods such as `removeFromParent(true)` and `removeChildren(..., true)` are so useful.

Use plain removal when:

- the object may come back
- a pool still owns it
- the screen is only being rearranged

Use disposal when:

- the object's lifetime is actually over
- it owns child content that should also die
- it holds offscreen resources, listeners, or internal helpers you no longer want alive

One especially useful Graphaxe detail: `DisplayObjectContainer.dispose()` disposes its children, so
containers can be very clean ownership boundaries when you design them that way.

## Focus, Hit Testing, Masks, And Clips

Graphaxe does not treat interaction as a separate widget layer. The display tree is the interaction
tree.

Hit testing respects:

- visibility
- transforms
- clip rectangles
- masks
- child ordering
- focusable targets

That makes composition much easier. If you clip or mask a subtree visually, interaction follows the
same rules instead of needing extra special-case code.

`showsPoint(stageX, stageY)` tells whether an object could be seen at a point: that it and all it is in are
visible, and the point is inside every clip and mask of theirs. A list can ask it whether the pointer is over the
part that shows. Whether the object itself reaches there is for `hitTest(...)`.

## Sprite And Local 3D State

`Sprite` is the default everyday container, but it also exposes optional 3D transform state such as:

- `z`
- `rotationX`
- `rotationY`
- `rotationZ`
- `scaleZ`
- `focalLength`

You can stay entirely 2D most of the time and only touch those when you need a lightweight
projected 3D effect. That is a nice middle ground for HUD cards, rotating panels, media cubes, and
showcase-style scene dressing.

## Flattening

`flatten()` captures the object's current local visual result into a `RenderTexture`.

This is a great tool, but it is easy to misuse if you think of it as a magic optimization button.

What it captures:

- the object's local rendered content
- its local mask
- its local filter result
- its local `clipRect`

What it does not freeze:

- parent transforms
- parent alpha
- future changes to the object's live content

Use flattening when the subtree has become visually stable and replaying it every frame would be
wasteful.

The FX Reactor showcase scene is a good real example. It switches between live rendering, source
caching, and flattening depending on how much motion is active in the effect stack.

## Source Caching

`cacheMode = CacheMode.SOURCE` is the automatic subtree caching path on containers.

This is different from flattening:

- flattening is a manual snapshot
- source caching is a live cache Graphaxe rebuilds when the subtree changes

Source caching is often the better first choice for UI panels, decorated containers, or any subtree
that changes occasionally but not every frame.

For a cached container much larger than the screen, such as a long list, set `cacheClipsToTarget = true`:
only the part in view is kept.

## Practical Guidance

Use plain live display objects when:

- the subtree changes often
- interactivity matters everywhere inside it
- the render cost is already modest

Use `flatten()` when:

- the subtree is visually finished for a while
- the cost of replaying it is clearly higher than the cost of baking it once
- you are comfortable rebaking after meaningful edits

Use `CacheMode.SOURCE` when:

- the subtree is still a living component
- it changes sometimes, not constantly
- you want Graphaxe to own cache invalidation

## Tips

- Prefer `ADDED_TO_STAGE` for logic that needs `runtime`, `stage`, or final bounds.
- Use `alignPivot(...)` more often than manual pivot math.
- Keep child order intentional. It affects both rendering and hit testing.
- Reach for `removeFromParent(true)` when an object is truly finished, not just temporarily hidden.
- Do not flatten something just because it has many children. Flatten when the subtree is expensive
  and stable enough to justify the snapshot boundary.

For the practical cleanup side of tree ownership, read
[Ownership, Disposal, And Cleanup](../runtime/ownership-disposal-and-cleanup.md).
