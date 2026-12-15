# Fonts And Glyphs

Graphaxe's font layer is doing more than handing a font name to the OS.

It abstracts over:

- embedded fonts
- runtime-loaded font files
- device-font fallbacks
- glyph caching and prewarming

That means the text stack can make more deliberate decisions about shaping, glyph reuse, and first-
use performance.

## Font Resolution

The main entry points are:

- `fromBytes(...)`
- `fromAssetId(...)`
- `fromLimeFont(...)`
- `resolve(source, bold, italic)`

The `source` passed to `resolve(...)` can represent:

- an asset id
- a file path
- a registered font name
- a device-family name
- a generic alias

That gives app code a pleasant interface while still letting Graphaxe resolve the most appropriate
real source underneath.

### Variable font styles

On native FreeType targets, `Font.resolve(source, true)` can select weight 700 from
a variable font's `wght` axis. Italic requests use `ital`, or `slnt` when available.
This also works for explicit font file paths and font assets; no separate static
bold font export or application-side conversion is required.

Graphaxe reloads an independent face for each requested style. Regular and bold
keep separate shaping/glyph-cache keys, and changed outlines never reuse the
default face's baked MSDF atlas. Unsupported axes keep the original face; this
does not synthesize italics for an upright-only font. Native face flags also
identify static bold/italic faces whose family name does not include their style.

This path requires Lime's `Font.setVariation(tag, coordinate)` API and a matching
rebuilt native Lime library. HTML5 continues to use browser font styling.

### Embedding a font, end to end

This is the part that is easy to get wrong, because the id you ask for is not the path you wrote.

Add the folder holding your `.ttf` files to the project:

```haxe
.asset(AssetRule.embed("fonts"))
```

**Ask for the asset path, including the extension.** `Font.resolve(...)` checks
`lime.utils.Assets`, whose id is the runtime path, so the source string is the file as staged,
not the shorter logical name:

```haxe
// resolves: this is lime's asset id
new TextFormat("fonts/Carlito-Regular.ttf", 15, 0xF2E9DC);
```

This is worth calling out because the *generated Graphaxe catalog* lists a second, extension-less
id beside it (`fonts/Carlito-Regular`, kind `font`). That one is for catalog lookups, **not** for
font resolution, and a `TextFormat` given it draws in the fallback face without a word.

What happens when nothing matches depends on what you asked for. A font file (a source ending in `.ttf`,
`.otf`, `.ttc`, `.woff` or `.woff2`) that isn't there makes `resolve(...)` return `null`. A text format that
names it still draws, in the fallback face, and logs `Font source "..." is not available` once. A name goes on
through registered fonts, generic aliases and device families, and ends at the fallback face without a word, so
a misspelled name looks like "my font is being ignored".

To confirm what actually loaded on html5, ask the browser:

```haxe
// in the console
document.fonts.check("15px Carlito");   // true once the embedded face is live
```

Lime injects a `FontFace` per embedded cut, so the faces appear in `document.fonts` by family
name. Note that a bold cut registers as its own family (`"Carlito Bold"`), not as `Carlito` at
weight 700.

Two more practical notes:

- **Do not embed a folder that another rule also copies.** `AssetRule.embed("assets/fonts")`
  alongside `AssetRule.copy("assets")` gives the same files two asset paths, and the build reports
  a path collision. Keep embedded fonts outside any copied tree.
- Each embedded face also gets an **MSDF companion set** generated automatically, which is why a
  build prints a glyph-coverage report per cut. That report lists codepoints the face does not
  contain; it is informational, not an error.

## Through the asset catalog

The path-string route above works, but it asks for a face by spelling a file name and finds out at
render time whether that worked. The build already generated something better: every asset rule
produces typed entries in the project's catalog, and fonts are among them.

```haxe
import gx.runtime.GraphaxeRuntime;
import gx.text.Font;
import myapp.assets.Assets;      // generated -- package set by `assetCatalog`

var assets = GraphaxeRuntime.current.assets;

assets.load(Assets.fonts.carlitoRegular, function(face:Font):Void
{
    Font.registerFont(face);
    // now `face.fontName` -- "Carlito" -- resolves anywhere a format asks
});
```

`Assets.fonts.carlitoRegular` is a `FontRef`, checked at compile time: rename the file and the
build breaks instead of the text quietly changing shape. To bring in everything at once, hand a
bundle to `prepare`:

```haxe
assets.prepare(Bundles.all, function(done, total, ratio) {}, function()
{
    var face = assets.get(Assets.fonts.carlitoRegular);
    Font.registerFont(face);
});
```

**Nothing is in memory until it is asked for.** `assets.get(ref)` returns `null` for a ref that has
not been loaded or prepared -- it is a lookup, not a loader. Reaching for a face during
construction, before any load has run, is the usual way to get a field that renders in something
you did not choose.

## Registration

The font layer also supports:

- `registerFont(...)`
- `enumerateFonts(...)`

This is useful when a project wants to lock down a known font set early and refer to it by family
or asset name throughout the app. `enumerateFonts(false)` lists what is registered and is the
quickest way to tell an embedded face from a device one: if it comes back empty, nothing was
registered and every lookup is falling through to the system.

A font embedded with the project already answers to its family name. `registerFont` is for one you load
yourself, such as from bytes.

## When the font is only *nearly* working

`Font.resolve` returns a `Font` whose `fontType` is `embedded` or `device`. Asked for a family name, it can
answer with a device font that happens to be installed:

```haxe
var face = Font.resolve("Carlito");
trace(face.fontName + " / " + face.fontType);   // want: Carlito / embedded
```

`device` means no font of your build answers to that name and the system has one that does. It looks right on
that machine and wrong everywhere else, so check `fontType`, not the picture. Asked for a file, it returns
`null` when the file isn't there, so check for that too.

## Prewarming

Glyph prewarming is one of the most practical text features in the framework.

Use:

- `prewarmRequest(...)`
- `prewarmRequestCharacterList(...)`
- `prewarmRequestCharCodes(...)`
- `releasePrewarm(...)`
- `releasePrewarmByPrefix(...)`

when you know a screen is about to need a stable glyph set.

Glyphs are rasterized [at the size they come out on the screen](./text-fields.md#how-text-is-drawn), so prewarm them at that:
`pixelRatio` is how many pixels of the screen there are to one of the font's, which is the scale the text is drawn at times
the window's. With `GridFitType.SUBPIXEL`, pass 4 for `xPhaseBucketCount` too.

Great candidates:

- title screens
- inventory UIs
- help or dialogue systems
- languages with predictable up-front glyph sets

If you have ever watched a UI hitch the first time a certain character appears, this is the tool
that helps.

## Common Character Sets

Graphaxe also exposes useful built-in character groups such as:

- `COMMON_UI_PREWARM_CHARACTERS`
- `COMMON_LATIN_ACCENT_PREWARM_CHARACTERS`

These are a good starting point for UI-heavy apps and Western-language projects.

## Embedded Vs Device Fonts

Graphaxe is honest about the fact that not all font sources behave the same way.

That affects:

- shaping
- rasterization
- compiled metrics
- visual consistency across targets

As a rule of thumb:

- use embedded or runtime-loaded fonts when you want stronger visual control
- lean on device fonts when convenience and platform integration matter more than perfect
  consistency

On native targets, a device font is found by name among the files in the system's font folders.
Graphaxe reads each file's name and style from a few small tables the first time it looks, and
loads a font only when a text asks for it. A loaded font takes its whole file in memory on Windows,
which is a few hundred kilobytes for most and tens of megabytes for some, such as those for Chinese,
Japanese and Korean. `enumerateFonts(true)` loads every one, hundreds of megabytes in all, so keep it
for tools.

## Glyph Pages And Batching

All fonts share one set of pages, 512 pixels a side: every size, weight, outline and subpixel phase is on them, in the
order they were first wanted. A glyph too large for one goes on a larger page. The pages are one array family, whose layers come
from one allocator, so two pages never claim the same layer even before either has been uploaded. A page goes when the last
font with glyphs there is disposed or reset, or when it's the one least recently used and the budget is spent.

Font pages do not need to live in an application's sprite `TextureTree`. Text shares a draw with pictures as it is, since a
draw can have several textures and samples each in its own way: sharp letters and smooth art go together. MSDF text has a
shader of its own, and doesn't. Group non-overlapping compatible labels when possible; do not reorder overlapping
artwork just to reduce the draw count.

### Opt-in shared sprite/glyph pages

Configure a resolved font before its first raster-cache request or prewarm:

```haxe
var uiTree = new TextureTree(null,
    new TextureTreeOptions(1024, 1024, 2, 1.0, null, CPU, ADVANCED));
uiTree.addBitmapData("button", buttonBitmap);

var regular = Font.resolve("fonts/Carlito-Regular.ttf");
regular.glyphTextureTree = uiTree;
// Configure each resolved face you use, including bold/italic, before constructing text.
regular.prewarmCommonUi(16);
```

A font with a tree has pages of its own, 256 pixels a side, which are packed as live bitmap blocks into the tree's default
managed pages.
Glyph textures then share the same `TextureData` and array family as neighboring sprites,
without a separate font GPU upload. Page-local glyph coordinates, shaping and filtering do not change. New glyph revisions replace the existing block in place, preserving
its UVs and neighboring artwork. Internal entries use the reserved `__gx/glyph-page/` prefix;
exclude them from application sprite enumeration.

Requirements: a live managed/hybrid, CPU-backed tree with scale 1 and pages large enough for
each raster font page plus padding. Invalid configuration or oversized pages throw explicitly;
there is no resampling, silent overflow or renderer-wide policy change. The default remains
independent font residency. The policy cannot be changed after raster caching starts; create
and configure a separate font instance when a different destination is needed. MSDF companion
textures remain on their own shader/residency path.

Text that is on the screen keeps its pages in the tree: they can't be evicted, and clearing or disposing the
tree throws. Dispose the text before the tree.

`FontAtlas.maxIdleSharedGlyphBytes` defaults to 8 MiB of source glyph-page bytes across independent
pages and all trees. Accounting uses immutable page sizes, including after source retirement.
This bounds idle cache content, not total CPU-cache/tree-page/GPU allocation; live fields are outside the
idle budget. Set it to zero for immediate release, or call `FontAtlas.clearIdleSharedGlyphTextures()`
to reclaim idle backings while keeping live text intact. Array families can retain empty layer slots
below their high-water mark; the idle budget is not a guarantee of bounded GPU allocation.

This reduces texture bindings and permits sprite/text draws with compatible material, sampler,
blend and clipping state to batch together. It does not change sampler state automatically or
promise a fixed draw count for every scene. Whole raster-page packing can introduce padding and
copies a source block on first residency; prewarm stable UI glyphs and measure startup/update cost.

[Glyph Pages](../../docs/glyph-pages.md) and [Regional Texture Uploads](../../docs/regional-texture-uploads.md) say
who owns a page, how long it lives, and what is sent to the graphics card when a letter is added to it.

## Tips

- Prewarm the glyphs for your first visible UI before the player reaches it.
- Prefer a controlled embedded font set for strongly branded interfaces.
- Use device fonts when the app benefits from platform-native text feel.
- Treat font choice as part of performance work as well as visual design.
