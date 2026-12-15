# Glyph Pages

Who owns the pages that letters are rasterized onto, and how long they live. The book's
[Fonts And Glyphs](../book/text/fonts-and-glyphs.md#glyph-pages-and-batching) says what an application can set; this page
is for work on the code itself. How changed pixels of a page reach the graphics card is in
[Regional Texture Uploads](regional-texture-uploads.md), and how a text field keeps the letters it has in
[Text Updates](text-updates.md).

## One payload for every field

Graphaxe text renderers share one GPU texture payload per `TextTileset`, rather than uploading
the same font page once per field. Glyph handles borrow that payload. Each renderer holds a
lease while its active images or mesh packets use the page; changing text releases unused leases,
and disposing the final user releases the GPU payload. The lease pins the CPU atlas page so
budget eviction cannot reuse an array layer while live text still draws from it.

`tests/cases/text/SharedGlyphTextureTest.hx` covers shared payloads, revisions, lease release,
eviction, disposal, non-font tilesets, cross-subpixel layer allocation and regional updates for
independent 2D/array pages, including transparent pixels and full-refresh cases. The focused
runner is `TextResidencyTestMain`.

## Page storage and backing lifetime

Runtime glyphs remain packed into page-local atlases, not one array layer per glyph. Compatible
pages share a `TextureArrayFamily`, which is drawn as an array from its fifth page on; before that, and on renderers
without array support, the same pages go through ordinary texture/multi-texture paths. Array support changes binding/batching, not glyph coordinates,
shaping or the amount of occupied page storage. Glyphs are never moved from one page to another.

The font cache owns generated page `BitmapData`. Renderer cache entries own independent page
payloads and borrow glyph handles; co-packed entries borrow the tree's backing via its leases.
Live entries pin CPU pages against budget eviction. Font reset/retirement prevents new glyph
lookups and disposes its owned CPU bitmaps, but existing text keeps its payload and array membership
until its final renderer releases them. Layer reservations are not recycled while that backing
is live. Prewarm pins are not backing leases. Manually constructed `AtlasObject` bitmaps are borrowed
unless ownership is explicitly transferred; generic `TextTileset` bitmap ownership is unchanged.

Both independent and co-packed pages use the bounded idle cache of `FontAtlas.maxIdleSharedGlyphBytes`. Independent
pages keep their payload/handles for reuse, without keeping the CPU eviction pin. Reopening them
refreshes tracked pixel changes once for all users. Retiring a CPU page also retires its idle backing.
This avoids repeated full-page pixel extraction/upload setup on stable menu reopening without GXE
or a shared sprite tree. It does not remove the initial bitmap-to-payload copy or promise zero GPU
uploads: a page that is new to an array and unavailable revision history still send whole pages.

`GlyphBackingLifetimeTest` covers retirement with live users, owned versus borrowed CPU sources,
unique layer reuse, direct eviction guards, bounded independent reuse and tree lease preservation.
`support.GlyphStorageOracle` measures synthetic 12/24/40-pixel square-glyph packing and 200 reopen
cycles with/without idle reuse. These are storage/copy probes, not representative font coverage,
real GPU-memory measurements or whole-frame performance benchmarks. `GlyphBackingReview` supplies
a native GPU regression specimen that retires two pages while keeping their existing text mesh.

## Pages in a sprite tree

With `Font.glyphTextureTree`, a font's pages are packed as live bitmap blocks into the pages of a `TextureTree`.

Live text retains a `TextureTreeLease` for each packed glyph block. A retained entry cannot be
evicted; compaction skips its entire page (including compaction requested by another eviction).
Clearing/disposal throws before mutation while relevant leases exist. Dispose text consumers
before the tree. The final glyph user releases the lease and CPU-cache pin. Its packed block
can remain in a bounded idle LRU cache, allowing another section to reuse it without repacking.
Idle blocks are unretained: explicit eviction, compaction, tree clearing/disposal and CPU font
retirement remain possible. Handles rebase after compaction; removed entries drop their caches.
The tree alone owns the backing payload. Glyph CPU-cache pins still protect live font pages.

`GlyphTextureTreeTest` verifies co-residency, UV offsets, compatible batching, revision updates,
transparent replacement, independent co-resident leases and destructive-operation guards.
