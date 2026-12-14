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

Changing only the color of a label recolors its letters without laying it out again. Changing part of a long
static text lays out only the paragraphs that changed. There is nothing to turn on for either;
[Text Updates](../../docs/text-updates.md) says how they work and when a field is laid out in full.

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

### HTML

`htmlText` understands `a`, `b`, `i`/`em`, `u`, `s`/`strike`/`del`, `font`, `p`, `li`, `br`, `img` and
`textformat`. `p`, `li` and `span` also take styles from `styleSheet`.

### Strokes And Strikethrough

A format can carry a stroke round its letters:

```haxe
var format = field.defaultTextFormat;
TextStrokeFormatExtension.setTextStroke(format, 0x112233, 2); // color, thickness; 0 takes it off
field.defaultTextFormat = format;
```

`StrikethroughFormatExtension.setStrikethrough(format, true)` works the same way. Both are in
`gx.text.extensions.builtin`.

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
