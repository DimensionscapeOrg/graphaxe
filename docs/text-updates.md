# Text Updates

How a text field does less work when only part of it changes. What an application needs to know of this is in the
book's [Text Fields](../book/text/text-fields.md#format-changes-and-recomposition); this page is for work on the text
code itself.

## Changes of format

An equal format is no change, and neither notifies nor composes the field again.
`tests/cases/text/TextRecompositionTest.hx` checks both notifications and real field composition,
including immediate bounds after genuine text, size and color changes.

For single-format, static `TextField` labels, a color-only change recolors existing glyph vertices,
images, underlines and the field border without reshaping, remeasuring or rerasterizing. Positions,
UVs, indices, texture leases and measured bounds stay intact. RGB buffer data is still updated
and may require a GPU vertex upload; this is not a zero-upload uniform tint. Font/style/size,
wrapping and alignment changes continue through composition. Editable proxies retain their input
semantics. `RichTextField.setTextFormat` also skips resolved-equivalent range overlays before span
splitting/shaping, and whole-document color-only overlays recolor existing geometry while preserving
the insertion default, selection and shaped runs. Inline images and extension-managed presentation
take the ordinary update path; their artwork must not receive an accidental text tint.

Partial color overlays reuse shaping at actual glyph-cluster boundaries. Once a range has its own
format span, subsequent color changes use retained quad/underline paint ranges without layout or
glyph-cache queries. The first split may rebuild affected lines, and the first paint after localized
geometry reuse refreshes paint metadata. Ranges inside ligatures/combining clusters keep the shaping
path; attachments, password fields and semantic/decorative extensions retain conservative handling.
Split shaped views have independent span paint ownership, so tinting one range cannot tint its sibling.

Border and ordinary glyph-filtering changes update decoration or sampler state without rearranging
glyphs, including bitmap fields. MSDF and HTML5 effective-filtering overrides remain enforced.
Mixed inline attachments and extension decorations redraw conservatively. Equal `TextOptions`
copies and equal resolved rich defaults do not invalidate the field. Rich model observation follows
the field lifetime, including before stage attachment and after removal; disposal detaches it.

The packet-safe `MeshBatch.setVertexColors(color, firstVertex = 0, count = -1)` primitive preserves vertex alpha, packet texture
bindings, bounds and topology while marking changed vertex attributes for rendering.
`TextAppearanceTest` covers multi-texture packets, clear/reuse and separate selection/background
layers; `TextRecompositionTest` also covers nested edits, errors and fields changed during a batch.
GX's `Label` preserves this fast path for fully automatic and fully explicit sizing; validation
neither resets auto-measured dimensions nor requests an unconditional rebuild. Partial explicit
sizing retains its existing layout behavior.

## Localized text updates

Static, single-format runtime `TextField` assignments preserve shaped runs in unchanged
paragraphs. The changed range expands to complete explicit-newline paragraphs before shaping,
so kerning, ligatures, combining marks and direction context are not split at an arbitrary
character. Layout starts at the affected paragraph and can retain unchanged lines. The field's
bounds remain available synchronously. Bitmap fields retain matching arranged quad prefixes/tails:
the normal arranger still decides positions, wrapping, kerning and alignment, then only changed
geometry is emitted. Texture UV/frame/rotation changes invalidate matches. Formatting and explicit
`setRequiresRecomposition()` force fresh geometry; editable-proxy semantics are unchanged.

The runtime renderer retains the glyph-buffer prefix before an unchanged dirty-line boundary,
including underline geometry and live texture handles. It validates layout/line identity,
source versions, line position, viewport, sampling, password mode, material mode and raster/snap
scale before reuse. Invalidated state takes the full path. Removed glyphs release their unused
page leases; retained glyphs keep theirs. Single-line fields allocate no line checkpoints.

`MeshBatch.trimToQuadCount(count)` is the lower-level, packet-safe prefix operation. It requires
canonical quad geometry and preserves retained CPU vertex/index storage and texture bindings;
it can then append new quads. This is CPU composition reuse. OpenGL's generic persistent geometry
streams separately reduce compatible GPU vertex uploads; other backends retain their upload paths. An unchanged layout
suffix retains its baked quads through pooled scratch storage, instead of querying/emitting
every glyph again. It checks source versions, clipping and position/raster compatibility. Vertical
translations are supported; snapped fields require integral device-pixel moves. Horizontal moves,
attachments and non-opted-in materials redraw. Underlines are regenerated independently; texture
handles are tracked per retained quad so discarded text cannot release a surviving glyph's page.
Scratch geometry is cleared after composition and disposed with the renderer. This trades retained
scratch capacity and CPU block copies for less per-glyph work; it is not zero-copy. Neither GXE
residency policy nor a shared sprite texture tree is required.

`TextIncrementalTest` covers packet trimming/reappend, texture-handle release and conservative
renderer invalidation. `support.TextIncrementalOracle` compares real-font incremental updates
with fresh fields in an initialized native application, including wrapping, Unicode, newlines,
multiple changed paragraphs, deterministic edits and auto-size alignment.

## Direct glyph emission

The runtime text renderer writes standard raster and SDF/MSDF glyph quads directly through
`MeshBatch.addTexturedQuad`. It uses no `Image` helper, so it calculates no transform and
copies no source vertices for each glyph. A cached material descriptor changes only its texture
and sampling bindings per glyph; template/shader changes refresh its state explicitly.

Texture framing, rotation, logical scaling, colors, opacity, packet boundaries, glyph leases and
prefix geometry reuse are preserved. Custom material copy hooks remain on the `Image` path unless
the material explicitly opts into direct standard-quad writing. The glyph alpha argument
reaches baked vertices on both paths.
This does not change field display alpha, which is applied later by rendering.

`TextQuadEmissionTest` compares direct quads with `Image` emission, including atlas/array views,
render-target UVs, trimmed/rotated regions, signed scales, SDF state, custom hooks, opacity, packet
trimming and the vertex limit. `support.TextQuadEmissionBenchmark` compares warmed direct and
compatibility paths with identical material types and geometry, excluding shaping, rasterization
and GPU work. Default GX residency works independently; no GXE policy or shared tree is required.

## Placement on the screen

`TextDevicePlacementTest` covers sizes, scales, movement, mirrored and turned text, and that a letter scaled to a size is the
same, pixel for pixel, as one set at that size.
