# Text Fields

Graphaxe gives you two main text field types:

- `gx.text.TextField`
- `gx.text.RichTextField`

They share underlying infrastructure, but they are meant for different jobs.

The best way to think about them is simple:

- `TextField` is the fast path for plain text and lightweight input
- `RichTextField` is the feature-rich path for editing, selection, and formatted content

## TextField

`TextField` is the workhorse for labels, counters, HUD readouts, and straightforward text input.

It is a good fit when:

- one format is enough
- the text should stay cheap to draw
- bitmap fonts are part of the plan
- you want standard input without a full rich-text surface

The `samples/minimal` project is a nice example. It uses:

- plain labels
- a status field
- an input field by setting `type = TextFieldType.INPUT`

That is exactly where `TextField` shines.

Useful properties include:

- `text`
- `format`
- `autoSize`
- `autoScale`
- `wordWrap`
- `border`
- `selectable`
- `type`
- `displayAsPassword`
- `maxChars`
- `restrict`

While a field that displays as a password is typed in, a phone's keyboard is told that it is one, and
offers no words for it and learns none.

### Format changes and recomposition

`TextFormat.copyFrom(...)` compares all format fields before applying a change. Assigning an
equivalent format, including through `TextField.format`, does not dispatch `Event.CHANGE` or
recompose the field. `TextFormat.setTo(...)` likewise compares its normalized core values;
actual changes dispatch one notification. It validates those values before modifying the format.
This preserves existing measurement and input behavior while avoiding redundant work when a
control reapplies the same style. If an external resource change requires a forced rebuild,
call `TextField.setRequiresRecomposition()` explicitly rather than reassigning an equal format.

`tests/cases/text/TextRecompositionTest.hx` checks both notifications and real field composition,
including immediate bounds after genuine text, size and color changes.

Group related format edits when they should result in one notification/layout:

```haxe
label.format.update(function(format) {
    format.size = 18;
    format.bold = true;
    format.letterSpacing = 0.5;
    format.color = 0xE0F4FF;
});
```

`beginUpdate()` / `endUpdate()` provide the same behavior for manual, nestable scopes. Only the
outermost end notifies, and restoring every original value produces no notification. Properties
expose pending values immediately, but `TextField` continues composing with the committed style
until the scope ends, even if its text or dimensions change in the meantime. Bounds and input
remain synchronous outside an open format scope. `update(...)` closes its scope if the callback
throws; valid edits are committed, not rolled back. Balance manual scopes, including on errors.
This groups format edits, not unrelated field-property assignments.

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
GX's `Label` preserves this fast path for fully automatic and fully explicit sizing; validation no
longer resets auto-measured dimensions or requests an unconditional rebuild. Partial explicit
sizing retains its existing layout behavior.

### Localized text updates

Static, single-format runtime `TextField` assignments now preserve shaped runs in unchanged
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
suffix now retains its baked quads through pooled scratch storage, instead of querying/emitting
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

### Direct glyph emission

The runtime text renderer writes standard raster and SDF/MSDF glyph quads directly through
`MeshBatch.addTexturedQuad`. It no longer mutates an `Image` helper, calculates its transform or
copies its source vertices for each glyph. A cached material descriptor changes only its texture
and sampling bindings per glyph; template/shader changes refresh its state explicitly.

Texture framing, rotation, logical scaling, colors, opacity, packet boundaries, glyph leases and
prefix geometry reuse are preserved. Custom material copy hooks remain on the `Image` path unless
the material explicitly opts into direct standard-quad writing. The glyph alpha argument now
reaches baked vertices on both paths; previously helper display alpha was omitted during merging.
This does not change field display alpha, which is applied later by rendering.

`TextQuadEmissionTest` compares direct quads with `Image` emission, including atlas/array views,
render-target UVs, trimmed/rotated regions, signed scales, SDF state, custom hooks, opacity, packet
trimming and the vertex limit. `support.TextQuadEmissionBenchmark` compares warmed direct and
compatibility paths with identical material types and geometry, excluding shaping, rasterization
and GPU work. Default GX residency works independently; no GXE policy or shared tree is required.

## How Text Is Drawn

A font's letters are drawn from its outlines, rasterized at the size they come out on the screen. A 16 pixel label in an
interface that's scaled by 1.25, on a monitor with 1.5 pixels to a unit, is made of letters rasterized at 30 pixels. Each
is placed on whole pixels of the screen, so its pixels are the screen's, and it's as sharp there as it would be at any other
size. There's nothing to set, and nothing to prepare at more than one size.

This holds wherever a field is upright, whatever scales it: its own `scaleX`, a parent's, the stage's scale mode, a camera's
zoom. Three kinds of field are sampled smoothly instead, since their letters' pixels can't be the screen's:

- one that's turned or in a 3D projection. Its letters are still rasterized at their size.
- one that's growing or shrinking. It keeps the letters it has until it has been drawn the same size three times running, or
  is twice the size they're for, so an animated scale doesn't rasterize the font again for every frame of it.
- one whose letters come out larger than 256 pixels, and larger than the font size it's set in.

A field that moves isn't drawn again: all its letters move together, a whole pixel of the screen at a time.

### Spacing

Letters are laid out at the font size they're set in, with the fractions of a pixel the font gives them, so a label takes up
the same room at any scale. `gridFitType` says where they go from there:

| | |
| --- | --- |
| `GridFitType.PIXEL` | Each letter starts on the nearest whole pixel. Every `e` in a line looks the same, but the gaps between letters can be a pixel uneven, which shows in small text. The default, as in Flash. |
| `GridFitType.SUBPIXEL` | Each starts on the nearest quarter of a pixel, from a raster of its own for each quarter. The spacing is even. |
| `GridFitType.NONE` | Letters stay exactly where they're laid out, and are sampled smoothly. |

For an interface with text to read, set the default once, before making any:

```haxe
GridFitType.defaultGridFitType = GridFitType.SUBPIXEL;
```

### What it costs

Every font shares the same pages of letters, at every size and style, so the words on a screen are in one texture or two, and
[are drawn along with the pictures around them](../rendering/batching.md#text-and-solid-ui-fills). A letter is rasterized once
for each size it's seen at (and each quarter of a pixel, with `SUBPIXEL`). New text is rasterized at the size that text was
last drawn at, before it has been put anywhere.

`TextDevicePlacementTest` covers sizes, scales, movement, mirrored and turned text, and that a letter scaled to a size is the
same, pixel for pixel, as one set at that size.

## Bitmap Fonts

`TextField` also exposes the static bitmap-font registration helpers:

- `getBitmapFont(...)`
- `registerBitmapFont(...)`
- `unregisterBitmapFont(...)`

Bitmap fonts are still a very good fit for:

- stylized UI
- pixel-art HUDs
- known fixed glyph sets

If the project has a clear visual identity and the text content is controlled, bitmap fonts can be
an excellent choice.

They're pictures of letters, so they look their best at the size they were made, or a whole number of times it. For text to
read at several sizes, use a font's outlines: they're sharp at all of them, and share a draw with an interface's pictures just
as well, so baking a font into the interface's own sheet saves nothing.

A field draws a bitmap font as `BitmapFont.smoothing` says, unless the field's own `textureSmoothing` is set. To draw one
smaller than it was made, give its texture mipmaps (`TextureOptions`), and `TextureSmoothing.BILINEAR`: it samples the mipmap
nearest the size, where `TRILINEAR` mixes two and comes out softer and dimmer. `NONE` picks the nearest pixel, which is
right for pixel art at whole multiples of its size, and leaves thin strokes out of anything smaller.

## RichTextField

`RichTextField` is the heavier, more capable text surface.

Use it when you need:

- `htmlText`
- scrolling
- selection
- richer editing behavior
- style sheets
- extension and decoration support

The native relay showcase demo uses `RichTextField` for a live status panel because that screen
wants selectable multi-line formatted content, not just a label.

## Important RichTextField Features

The current public surface includes:

- `htmlText`
- `styleSheet`
- `defaultTextFormat`
- `extensions`
- `multiline`
- `scrollH`, `scrollV`
- `numLines`
- `textWidth`, `textHeight`
- `background`, `backgroundColor`
- `border`, `borderColor`
- `embedFonts`
- `useCompiledFontMetrics`

That is much closer to a real editor surface than a simple label object.

## Measuring Text

Both field types answer the same measurement questions, and they answer them the way Flash and AIR
do:

- `textWidth`, `textHeight` describe the laid-out text, not the field it sits in
- `numLines` counts the laid-out lines
- `getLineMetrics(index)` describes one line. Its `x` is where the line box starts inside the field,
  so it carries the padding and the alignment; the rest describe the line itself. Out of range
  throws `RangeError`, as Flash does.
- `getTextBounds()` gives the content box

A `TextField` that is selectable, input, password, length-capped or restricted does not lay out
through the shared path at all; it lays out through a `RichTextField` proxy. Every measurement
follows the text to wherever it actually is, so these stay true on a field that is a label today
and an input tomorrow.

### Ink box and content box are different questions

Where the glyphs are and how much room the text occupies are not the same rectangle, and they are
measured separately for that reason. Answering one with the other is a quiet mistake: the vertical
offset gets counted twice and the gutter gets added at both ends, so a box that looks plausible is
wrong by a predictable amount. If you are positioning glyphs, you want the ink. If you are sizing
something around the text, you want the content box.

### The numbers

Field metrics are a contract, not an impression, so they are worth stating. A field has a two pixel
gutter on each side, which is where the leading `2` in a glyph's box comes from and why a line at
the left edge starts at `x = 2` rather than `0`.

For Carlito at 15 points, `"S"` centred in a 40x40 field:

| what | value |
| --- | --- |
| `textWidth` | 6.85 |
| `textHeight` | 15 |
| `ascent` | 11.25 |
| `descent` | 3.75 |
| `leading` | 0 |
| line `x` | 16.55 |
| glyph box `y` | 2 |

Ascent and descent are 0.75 and 0.25 of the point size for this face, and `textHeight` is the point
size exactly. Those ratios belong to the face, not to Graphaxe, so read them from the face you are
actually using rather than carrying these numbers to another one.

The figures above were taken from `openfl.text.TextField` running under AIR against the same font
and the same matrix of sizes, alignments and box shapes. Graphaxe's native text agrees with them to
within 0.06px. If you change anything in this area, measure against an oracle rather than against
the picture: text that is wrong by a point size still looks like text.

## Choosing Between Them

Use `TextField` when:

- the text is plain
- one format is enough
- you want the cheapest path
- the field is mostly a label or simple input

Use `RichTextField` when:

- users need to select or edit richer content
- `htmlText` matters
- scrollable text blocks matter
- you want formatting extensions or a text-heavy panel

When in doubt, start with `TextField`. Move to `RichTextField` because of a real requirement, not
just because it sounds more powerful.

## Focus And Input

Both field types live inside the same Graphaxe display and focus system as everything else.

That is a big practical advantage:

- text fields participate in normal stage focus
- they use the same transforms and bounds as other display objects
- they can be masked, filtered, and composed like the rest of the scene

Text is not a sidecar technology in Graphaxe. It is part of the scene.

## Real Editor Surfaces Deserve Real Cleanup

This matters most once a project has logs, consoles, inspectors, chat surfaces, or editable forms.

`TextField` and `RichTextField` do not just paint glyphs. They may own internal renderers, focus
behavior, selection helpers, caret state, and stage or window interaction hooks.

That is good design because it keeps text behavior inside the text component.

It also means you should be honest about lifetime:

- if a text panel is only hidden, deactivate or hide it
- if the panel is permanently gone, dispose the field or the container that truly owns it

That lets the component tear down the internal machinery it created for editing and selection.

## Tips

- Use `TextField` for most labels, HUD counters, and short-form input.
- Use `RichTextField` for inspectors, logs, consoles, and formatted panels.
- Pick fonts and spacing intentionally. Pixel-art HUD text and long-form reading text want different
  [defaults](#spacing).
- Keep text in the display tree instead of creating host-specific overlays unless you have a very
  specific platform reason.
- Dispose long-lived editor surfaces deliberately when the screen that owns them really ends.
