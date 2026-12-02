# Batching

Batching is the process of turning many compatible draw operations into fewer GPU submissions.

The important phrase there is "compatible draw operations." Graphaxe does not batch objects just
because they happen to be next to each other in the tree. It batches compatible render state.

That is why batching work is usually about textures, materials, filters, and scene structure, not
just object count.

## Regional geometry uploads

`GeometryStream` is a backend-neutral shadow of final baked float data. `update(source, count)`
compares it bit for bit with what the slot last held and tells what differs as up to 16 ranges
(`ranges`, `rangeStart`, `rangeEnd`), so two sprites moving at either end of a batch don't send what
lies between them. Changes with less than 2 KB between them are one range. It does not assume mesh
identity or source revisions. `invalidate()` forces the next active range to upload.
Callers must upload a new storage allocation in full and consume the ranges before the next update.
It handles shrink/regrowth and reordered/replaced sources without stale destinations.

OpenGL uses bounded persistent submission slots for ordinary merged 2D batches, not a text-only
or standalone-only shortcut. Unchanged slots skip uploads; local edits use byte-offset subuploads
directly from native typed-array memory. Fully changed slots orphan their GPU storage before writing,
while partial writes preserve the untouched bytes. Standalone mesh batches use the same primitive.
Transforms, alpha, custom vertex attributes and reordered source objects are already baked into the
compared stream. Texture selectors are compared the same way, in streams of their own. Canonical
indices are shared by every quad and by meshes of many quads; one mesh in another order has the
whole batch upload its indices each frame.

At most 64 shared slots retain shadows, of any size a batch can have, and all together no more than
16 MiB each of CPU shadow and GPU storage. Larger/later submissions keep the original streaming path.
This is bounded transport reuse, not asset residency policy or GXE's adaptive manager. Upload-byte
metrics report actual transfers of vertices and selectors. Vulkan transport is unchanged.

## What Usually Breaks A Batch

Batches commonly split when draw calls differ in:

- texture source strategy
- material or shader program
- how one texture is sampled: smoothed for one thing, and not for the next
- blend mode
- filter or mask usage
- clip state
- render target
- explicit cache or flatten boundaries

Every frame counts which of these it was for each draw, in every build:

```haxe
trace(runtime.getBatchEnds()); // clip_rect 6, blend_mode 2, frame_end 1
```

`BatchEndReason` says what each one means, and what to do about it. The first in the list is the one to look at.

Things that draw themselves are counted too: `tile_map 25` is a [tile map](../display/tilemaps-and-tilesets.md#render-modes)
that took a draw for each chunk, layer and texture, because it has too many tiles in view to share or was told not to. The
passes of filters and the shapes of masks aren't counted.

Two of them often cost nothing:

- a clip rectangle, or a plain upright `Quad` as a mask, that cuts nothing off. A list that fits its box shares a draw with
  what is round it, and one that has been scrolled doesn't.
- `BlendMode.ADD` in the window itself, when it is cleared to an opaque color. What glows then shares a draw with what
  doesn't. In a render texture, or under a filter or antialiasing that needs one, it is still a draw of its own.

This is why "put everything in one atlas" is not a complete performance strategy. It helps, but it
does not solve every batch split.

## Start With The Cheapest Win

In Graphaxe, the best batching order of operations is usually:

1. keep compatible draws adjacent in the scene when practical
2. share textures through atlases or compatible texture sets. For art from many sources on one screen, that is a
   [managed `TextureTree`](../assets/textures-atlases-and-streams.md#a-crowd-from-many-sources)
3. keep materials and shader state stable
4. only then consider caching or flattening

That last point matters. Caching is useful, but it should not be the first answer to content that
was already close to batch-friendly.

## MeshBatch

`MeshBatch` is the manual geometry merge tool.

Use it when:

- you generate geometry yourself
- many small compatible meshes are mostly static
- you want one reusable merged mesh instead of a swarm of tiny ones

Do not use `MeshBatch` as a substitute for atlas strategy or source caching. It solves a geometry
problem, not a residency or subtree replay problem.

### Direct textured quads

`canAddTexturedQuad(material, blendMode)` checks a standard-format quad append without mutation.
`addTexturedQuad(material, x, y, scaleX, scaleY, color, alpha, blendMode)` writes positions, UVs,
straight RGB/alpha and canonical indices directly into the batch. It needs no temporary `Image`,
matrix or source vertex buffer. Coordinates and signed scales follow an ungridded `Image`, including
trimmed/rotated atlas views and render-target UV orientation. Alpha is clamped like display alpha.

The supplied material must bind a live texture and opt in through `supportsDirectQuadWriting()`.
Base `Material` and exact `SDFMaterial` instances opt in; custom subclasses default to the mesh
path, because bypassing their vertex/index copy hooks may change their meaning. A custom material
may opt in only if standard position/UV/straight-RGBA writing is safe; a non-standard vertex format
is still rejected. Shader/sampler/blend compatibility and the limit of 65,535 vertices remain enforced.
`false` means no state or geometry was changed. Retain the existing `addMeshAt` path for grids,
arbitrary transforms, custom attributes or material copy hooks.

The descriptor and texture are borrowed during append; batch/packet bindings clone material state
as needed and do not transfer texture ownership. Co-resident views remain merged; different texture
payloads retain their packet order. Clear, prefix trim, reappend and mixed mesh/quad appends share
the same reusable buffers. This saves CPU emission work, not GPU draws or backing/upload policy.

### Retaining baked quad ranges

`canAddQuadRange(sourceBatch, firstQuad, count)` validates an append without mutation;
`addQuadRange(sourceBatch, firstQuad, count, dx, dy)` copies existing baked standard quads,
translating positions only and preserving UVs, RGBA and ordered packet bindings. Canonical indices
are rebased to their new destination. Both source and destination enforce normal material/sampler/
blend compatibility and capacity; materials must opt into direct standard writing. Self-copy,
invalid ranges and incompatible batches return `false` before mutation. Source textures remain
borrowed. This is useful for localized text updates and generated UI geometry, not arbitrary mesh
copy hooks or a guarantee that retained CPU vertices remain resident on the GPU.

## Flattening

`flatten()` bakes one display object's current local visual result into a snapshot texture.

Good fits:

- complex decorative clusters
- expensive filtered subtrees
- UI sections that stay visually stable for a while

Less good fits:

- content that already batches cleanly live
- content that changes every frame
- content where the snapshot boundary would just move the work around without saving much

The key question is not "does this have many children?" It is "is replaying this subtree expensive
enough, and stable enough, that a snapshot boundary helps?"

## Source Caching

`cacheMode = CacheMode.SOURCE` is the automatic subtree cache on `DisplayObjectContainer`.

This is a great fit for:

- panels
- decorative HUD groups
- complex container subtrees with occasional updates

Compared with `flatten()`:

- source caching is more convenient
- flattening gives you more explicit control

The FX Reactor showcase scene is a useful reference because it flips between live, cached, and
flattened modes depending on how active the effect stack is.

## Atlas Batching

Atlas batching is still the cleanest strongest path when the art is naturally page-based.

Use an atlas when:

- frames are trimmed
- names matter
- content already wants to live on one packed page

This is still the easiest way to keep lots of UI art or sprite frames drawing through a shared
texture identity.

## Multi-Texture Batching

Multi-texture batching is Graphaxe's general fallback for separate textures.

It is useful when:

- assets stay loose
- you want no extra setup
- you only need moderate batching across a small number of textures

It is flexible, but it is limited by available texture slots. That makes it a good default and a
less perfect long-term answer for very busy scenes.

Each texture in a draw is sampled its own way, so sharp pixel art, smooth art and letters can share one. The same texture
sampled two ways can't: if some of a sheet's pictures are smoothed and some aren't, put them on two sheets. Meshes with a
shader of their own still share a draw only with those sampled the same way.

## Texture Trees

`TextureTree` is the higher-level batching structure for compatible pages and managed entries.

It becomes the right tool when:

- you want one lookup surface over several page domains
- some content is fixed and some is runtime-managed
- you want to tune page size and padding intentionally
- batching strategy needs to stay explicit

The MegaWorld scene is a strong real example:

- fixed world atlas pages are fed through a `TextureTree`
- the tilemap consumes a `Tileset` built from that tree
- managed character pages also live in a tree-backed path

That gives strong batching without making gameplay code think about page management constantly.

## Texture Arrays

Texture arrays are the explicit path for same-sized textures that should batch together without
being repacked into one atlas page.

A draw takes several arrays, as many as it takes textures. A texture array and an ordinary texture can't share a draw: put
what is drawn among the pictures of an array in arrays too, a loose texture in one of its own. Set
`TextureArrayFamily.minimumLayers` for a family that should only be an array once it has that many textures, and share draws
with ordinary ones until then.

An array grows by being made anew, with every texture in it sent again. A family whose members come and go should have its room
from the start: `new TextureArrayFamily(id, capacity)`. A member that comes then sends only itself, and one that goes sends
nothing. The pages of a `TextureTree` on `ADVANCED` [are kept so](../assets/textures-atlases-and-streams.md#small-pages-in-texture-arrays).

Compatible array members keep using their array even when a batch contains only one page. A blend
boundary or a disappearing neighbor must not cause that page to be uploaded again as a standalone
2D texture. Materials without compatible array transport and devices without arrays retain their
normal fallback. This avoids duplicate storage and first-use uploads during animation; it does not
merge different blend modes or change draw order.

Use them when:

- textures stay separate
- they share the same native dimensions
- you want deliberate cross-page batching

This is often a great fit for authored content sets like several same-sized character pages or
several same-sized atlas pages.

## Combining Strategies

The strongest Graphaxe setups often combine strategies instead of choosing exactly one.

A very effective pattern is:

- atlas within each page
- texture-array family across several compatible pages

That gives you:

- atlas naming and trimming inside a page
- stronger cross-page batching across the whole family

Graphaxe supports this directly through things like:

- `TextureAtlas.assignArrayFamily(...)`
- `Tileset.assignArrayFamily(...)`

## Text And Solid UI Fills

A control's box, the picture on it and the words over it are one draw, and so are all of those on a panel, in whatever
order they're in. Clipping splits them when it cuts something off.

That's because all fonts, at all sizes, share the same pages of glyphs, and the first few of those are drawn as ordinary
pictures are. An app with more than four of them, which is a great many sizes or a language of many letters, has its
pages in a texture array instead, and its words no longer share a draw with pictures. A shader of its own splits a draw too,
as MSDF text has. For applications that want glyphs and sprites on the same pages,
`Font.glyphTextureTree` opts raster glyph pages into a managed CPU tree before caching starts;
see [font ownership and setup](../text/fonts-and-glyphs.md).

`TextureTree.retain(id)` returns a placement lease. In-place `updateBitmapData` keeps handles
and UVs stable while replacing a same-sized packed bitmap. Retained entries cannot be evicted,
their pages are skipped by compaction, and destructive clearing/disposal requires releasing
leases first. This is useful for other live bitmap producers as well as fonts.
`updateBitmapDataRegion(id, bitmap, rect)` accepts an integer, entry-local native-pixel dirty
rectangle. Interior changes replace only that region; boundary changes refresh the entry's
extrusion. OpenGL and Vulkan can refresh compatible raw, unmipmapped CPU-backed layers without
rebuilding their array family. Source journals are non-consuming; each GPU consumer keeps its own
revision cursor. A member that is new or replaced is sent whole, by itself; other storage and missing history retain the full
path. Vulkan packs dirty regions into fence-lived staging storage and scopes barriers/copies to
each affected layer, preserving neighboring pixels and bindings. Initial residency still uploads
the complete resource; regional writes reduce update bytes, not draw calls or packing-policy cost.

A small opaque white patch in an existing managed sprite page can supply tinted solid UI fills.
Images and textured geometry then share the sprite page rather than alternating textured and
untextured materials. The tree owns the patch; controls borrow its texture. Preserve geometry,
UV bounds, alpha and layering, and measure the result rather than assuming a win.

## Choosing Between Them

Use an atlas when:

- frames are already packed
- frame sizes vary
- trimming matters

Use multi-texture batching when:

- textures are loose
- you want zero setup

Use texture arrays when:

- textures are loose but same-sized
- you want deliberate cross-set batching

Use `TextureTree` when:

- you want a higher-level batching namespace
- page structure and managed entries both matter

Use flattening or source caching when:

- the subtree itself is expensive enough to justify offscreen reuse

## Tips

- Profile before and after changing batching strategy. Graphaxe gives you the counters; use them.
- Keep materials stable across similar draws if you want batching to survive custom shaders.
- Prefer texture strategy fixes before snapshot-based fixes.
- Treat flattening as a deliberate composition boundary, not as a blanket optimization ritual.
