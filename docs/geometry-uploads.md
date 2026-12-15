# Geometry Uploads

How a batch's vertices are compared with what the graphics card has, so that only what changed is sent. An application
has nothing to set; the book's [Batching](../book/rendering/batching.md) says how to draw less in the first place.

## Regional uploads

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

## Quads written into a MeshBatch

`MeshBatch.addTexturedQuad` writes a quad straight into a batch, and `addQuadRange` copies those that another batch has.
[Text fields](text-updates.md#direct-glyph-emission) use both.

The descriptor and texture are borrowed during append; batch/packet bindings clone material state
as needed and do not transfer texture ownership. Co-resident views remain merged; different texture
payloads retain their packet order. Clear, prefix trim, reappend and mixed mesh/quad appends share
the same reusable buffers. This saves CPU emission work, not GPU draws or backing/upload policy.

`canAddQuadRange(sourceBatch, firstQuad, count)` validates an append without mutation;
`addQuadRange(sourceBatch, firstQuad, count, dx, dy)` copies existing baked standard quads,
translating positions only and preserving UVs, RGBA and ordered packet bindings. Canonical indices
are rebased to their new destination. Both source and destination enforce normal material/sampler/
blend compatibility and capacity; materials must opt into direct standard writing. Self-copy,
invalid ranges and incompatible batches return `false` before mutation. Source textures remain
borrowed. This is useful for localized text updates and generated UI geometry, not arbitrary mesh
copy hooks or a guarantee that retained CPU vertices remain resident on the GPU.
