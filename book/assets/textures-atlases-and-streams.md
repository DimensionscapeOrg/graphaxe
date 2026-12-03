# Textures, Atlases, Arrays, Books, Trees, And Streams

Graphaxe has several texture types because it is solving several different problems:

- drawing one image
- naming atlas regions
- batching compatible pages
- streaming residency
- mapping tile ids

The trick is not memorizing every type. The trick is learning which type owns which job so you stop
using the wrong one for the wrong reason.

## Start With The Job, Not The Type

Ask these questions first:

- do I need one image, or many named regions?
- do I care more about batching, or more about residency?
- is this feeding ordinary `Image` objects, or a `TileMap`?
- do the textures naturally stay as whole pages, or should they be packed?

Once you answer those, the right type usually becomes obvious.

## Texture

`Texture` is the normal renderable texture handle used by:

- `Image`
- `Animation`
- `TileMap`
- `TextureAtlas`

It can represent a whole root texture or a lightweight subtexture region. That is why atlas regions
still feel like normal textures in application code.

## TextureAtlas

Use `TextureAtlas` when art is authored or built as named regions on one page.

It gives you:

- region lookup by name
- frame and trim metadata
- subtextures that still behave like normal textures

This is the default choice for sprite sheets, packed UI art, and named prop sets.

The build can make the pages from a folder of loose pictures. See
[Cropping And Packing Pictures](../project/assets-and-typed-accessors.md#cropping-and-packing-pictures).

Atlas XML is the Starling format. A `SubTexture` can also have `flipX="true"` or `flipY="true"`, for a frame drawn as the
mirror image of its rectangle: `Texture.flipX` and `flipY` in code. Anything that draws a texture draws it mirrored, and it
batches with the rest of its page.

## Tileset

`Tileset` is the tile-id registry used by `TileMap`.

That sounds humble, but it is a very important seam in the engine. It allows tile code to stay
simple while the texture strategy behind it becomes more sophisticated.

Build a tileset from:

- `fromTextureGrid(...)`
- `fromTextureAtlas(...)`
- `fromTextureTreeEntries(...)`
- `fromTextureTreePageGrid(...)`
- `fromTextureStreamPageGrid(...)`

Use a tileset whenever you are thinking in tile ids, tile animation, or tilemap layers.

## TextureArrayFamily

`TextureArrayFamily` is the explicit opt-in path for same-sized textures that should batch together
through the array route.

It is a strong tool, but it has strict compatibility rules. Use it when:

- textures stay separate on disk
- they share the same native size
- you want stronger batching across those separate pages

This is especially useful for sets like same-sized character pages or atlas pages that all belong
to one rendering family.

Removing a member leaves its layer empty; later additions reuse holes without moving live selectors.
`trimEmptyTail()` explicitly reclaims only trailing empty slots and returns the number removed.
It does not compact interior holes, dispose textures or reset the compatibility contract. Shrinking
can reallocate backend storage, so GX does not perform it automatically on each removal or frame.
Call it at an application-chosen maintenance boundary; full `dispose()` clears family membership.

## TextureBook

`TextureBook` is the lower-level batching container for whole texture pages.

Use it when:

- every page is a whole texture
- you want stable page ids and entry ids
- you want a batching domain without atlas semantics

If you are not sure whether you need `TextureBook` directly, you probably want `TextureTree`
instead. `TextureBook` is the simpler building block; `TextureTree` is the more ergonomic structure.

## DynamicTextureAtlas

`DynamicTextureAtlas` is the runtime packing primitive.

It is useful when pages need to be packed or repacked at runtime. Most projects should not start
with it directly, but it is important because higher-level systems such as theme texture packing and
managed texture trees build on it.

Think of it as infrastructure you benefit from, even if you do not instantiate it every day.

## TextureTree

`TextureTree` is the higher-level batching structure over one or more backing books.

Use it when you want:

- one unified lookup surface
- fixed pages, managed pages, or both
- optional array-family batching across compatible pages
- ids and indices over the same namespace
- change notifications when page layout shifts

The MegaWorld showcase scene is a good real example. It uses `TextureTree` for world tiles,
backdrop pages, and runtime-managed character pages, while the tilemap itself still only sees a
`Tileset`.

That is a textbook Graphaxe workflow.

### A crowd from many sources

A scene may draw a hundred characters in armour from a dozen folders, with monsters, items and effects among them, all
sorted by depth so that neighbours rarely share a texture. A draw call can use only so many textures at once, from 2 to 32
by device, so loose pictures or a page for each source soon mean a draw call for every few characters. No page made
beforehand helps, because nothing knows beforehand who will meet whom.

Pack what is on screen as it arrives instead, in one managed tree:

```haxe
var world = new TextureTree(runtime.assets, new TextureTreeOptions(1024, 1024, 2), runtime);

function picture(id:String, ref:AssetRef<Texture>):Texture
	return world.hasTexture(id) ? world.getTexture(id) : world.addTexture(id, runtime.assets.get(ref));
```

`addTexture(...)` copies a picture's own pixels: a cropped one takes the space it is cropped to, a frame of a sheet takes
its part of the sheet, and a picture with several ids, such as a mirror image, is packed once. Only its part of the page is
sent to the GPU. `evict(...)` gives the space back when the last thing that used it leaves.

Hundreds of characters then draw in a call or two, until something else breaks the batch: a blend mode, a
filter, a mask.

### Keeping the pages few

Pictures are placed fast as they arrive, in rows, and room that is given back is used again. Still, pages end up half empty
once much has come and gone. `tidy()` mends that a little at a time: it empties the emptiest page into the others and drops
it. Call it once a frame, before drawing:

```haxe
world.tidy(); // at most 0.35 ms and 256 KB
```

It returns `false` when there is nothing to gain, and then a call costs nothing until something comes or goes. `occupancy`
says how full the pages are, from 0 to 1.

It waits until nothing has come or gone for a second, and leaves room for half a page, so that it doesn't empty a page which
the next pictures need again. `options.tidyRestSeconds` and `options.tidySpareRoom` say otherwise: both `0` has the fewest
pages at once, for a loading screen.

A picture that is moved keeps its `Texture`, which says where it is from then on, so images, sprites, tile maps, mesh batches,
particles and textures cut from it follow by themselves. Two things don't:

- a mesh of your own that reads `u1`, `v1`, `u2` and `v2` of a texture into its vertices. Read them again when the tree
  dispatches `ENTRY_MOVED`, or when the texture's `placementRevision` is another, or hold the entry with `retain(id)`: what is
  retained never moves, nor does anything else on its page.
- a texture asked of a page's atlas (`tree.getAtlas(pageId).getTexture(name)`). Ask the tree: `tree.getTexture(id)`.

`compact()` closes the gaps on every page at once. That takes long enough to be seen, so it is for a loading screen.

### Small pages in texture arrays

Small pages waste less, but there are more of them, and a draw takes only so many textures: 8 or 16 on most devices. While all
the pages of a scene fit in one draw, leave the tree on `STANDARD`, the default. Arrays don't draw faster: in a browser the same
frame takes about a tenth of a millisecond longer with them.

When a scene needs more pages than a draw takes, use `ADVANCED`. The tree then puts its pages in texture arrays. An array counts
as one texture, and a draw takes several:

```haxe
var options = new TextureTreeOptions(512, 512, 1, 1.0, "world", CPU, ADVANCED);
options.layersPerFamily = 2; // how many pages an array has room for
```

A page that comes or goes sends only itself. When all arrays are full another is made, and `tidy()` gives one up when its
pages fit in the others. The graphics card holds whole arrays, also the layers that have no page yet, so a small
`layersPerFamily` wastes less, and a large one takes fewer of a draw's textures. `0`, the default, makes arrays of 4 MB.

Where the graphics card has no arrays, the pages are ordinary textures again, and some of those devices take only 4 to a draw.
Make the pages larger there: `var side = runtime.supportsTextureArrays() ? 512 : 1024`.

A draw can't use an array and a texture that is in none, so everything that is drawn among the pictures has to be in an array
too, or it ends the batch: ten characters with a name over each take twenty draws, where they took one. Give each thing its
array once, at the start:

```haxe
// Words: in a tree of their own, because glyphs are retained and would keep the world's pages from being tidied
font.glyphTextureTree = new TextureTree(null, new TextureTreeOptions(512, 512, 1, 1.0, "words", CPU, ADVANCED), runtime);
// Plain quads, which are drawn with a white pixel
new TextureArrayFamily("white").addTexture(Texture.sharedWhitePixel());
// A loose picture: a light, a sheet of the interface
new TextureArrayFamily("light").addTexture(light);
```

Pictures that are drawn sharp and pictures that are drawn smooth need trees of their own, as one array is sampled one way in a
draw. `runtime.getBatchEnds()` says `texture_array_family` for each draw that ended because something was in no array.

## TextureTree Policies

The default tree policy makes the ownership model explicit:

- `FIXED`
- `MANAGED`
- `HYBRID`

Use:

- `FIXED` when pages are compile-time assets
- `MANAGED` when runtime packing owns the content
- `HYBRID` when both belong in the same tree

This is one of those settings that is easy to gloss over, but it is worth deciding intentionally
because it affects how page lifetime and invalidation behave.

## TextureStream

`TextureStream` is the residency system.

This is the big distinction to remember:

- `TextureTree` is about batching and organization
- `TextureStream` is about residency, demand loading, upgrades, and eviction

Use `TextureStream` when:

- the working set is larger than the resident set you want in memory
- visible content changes over time
- you want request, prefetch, release, and eviction semantics
- you want stable texture handles even as the resident level changes

This is great for:

- portraits
- large UI art
- biome pages
- big scene textures
- tile pages that should come and go with camera demand

## TextureStream Levels

TextureStream levels work like detail levels:

- level `0` is the highest detail
- larger numbers are coarser

That gives you an elegant coarse-to-fine loading path without rebuilding display objects every time
the resident level improves.

## A Practical Example

```haxe
var stream = new TextureStream(
	assets,
	new TextureStreamOptions(32, 64 * 1024 * 1024, AUTOMATIC, true)
);

stream.addPath("portraits/hero", "assets/ui/hero_portrait_2048.png", 0, 512, 512);
stream.addPath("portraits/hero", "assets/ui/hero_portrait_256.png", 2, 512, 512);

var texture = stream.request("portraits/hero", 0);
var image = new Image(texture);
```

### Indexed cooked textures

For cooked KTX2, register the resolution levels that should be available before requesting:

```haxe
stream.addKtx2Level("ship", "assets/ship.png.ktx2", 0);
stream.addKtx2Level("ship", "assets/ship.png.ktx2", 2);
var shipTexture = stream.request("ship", 2);
```

The wrapper remains stable as levels change. Native Lime file sources read bounded metadata and
only the selected mip payload, rather than retaining the entire encoded file. Legacy/browser
asset backends fall back to whole-file bytes. `AssetManager.openByteSource` exposes this distinction
through `IAssetByteSource.streaming`; custom backends may opt into `IAssetByteSourceBackend` without
changing `IAssetBackend`.

`Ktx2Reader` also supports allocation-free `readRows` into caller-owned buffers (pixel rows for
RGBA8, block rows for BC7/ASTC). It borrows its source; callers must close it on success and failure.
The reader validates bounded metadata and indexed ranges before allocating payloads. This version
accepts non-supercompressed, single-face, non-array 2D RGBA8 UNORM, BC7, and ASTC LDR with top-left
orientation and identity channel swizzle. Sources/offsets must fit the supported signed 2 GiB range.

### Bounded pixel and compressed-block uploads

Supply the owning runtime to enable the native streaming-source/GL strip path:

```haxe
var stream = new TextureStream(runtime.assets, null, runtime);
stream.addKtx2Level("ship", "assets/ship.png.ktx2", 0);
var ship = stream.request("ship");
```

`runtime.textureUploads` is created lazily and advanced before main-stage rendering. All streams
using it share one 256 KiB strip buffer, a 256 KiB texel-upload budget per render, a 128 MiB
managed GPU reservation limit, and a 256-entry bound. Metadata is read under a separate 64 KiB
limit. Allocation takes a separate step; at most eight pending entries advance per render.
These are explicit cooperative byte limits, not hard bounds on driver time, total process RAM,
or all textures in the renderer. The buffer is released when no pending jobs remain.

The old backing/placeholder remains visible until the new texture is complete. The source closes
after the last strip; the completed backing retains no full decoded pixels or compressed level bytes. The stream
retains its path and reopens it after eviction/context invalidation. Main-scene retained rendering
is invalidated when the stream rebinds its texture. As with other streamed resolutions, consumers
should use explicit layout dimensions and the stream's change event for geometry/layout updates.

Set `TextureStreamOptions.chunkedUploads = false` to retain whole-payload loading. Unsupported
backends, non-streaming sources, and unsupported creation options keep that compatibility path;
`TextureStreamEntry.loadPath` reports `rgba8-strips`, `compressed-blocks`, or `whole-payload`.
The bounded path fails explicitly if one row cannot fit or a shared reservation cannot be made;
it never silently exceeds the cap. A failed replacement preserves the previous resident backing.

For custom limits, construct a `TextureUploadQueue` with an owning context provider and safe-boundary
guard and share it through `TextureStreamOptions.uploadQueue`. The caller must advance/dispose
that explicit queue outside rendering (dispose its streams first). The optional
`ITextureUploadContext` / `ITextureUploadSession` transport is backend-neutral; the GL adapter
implements single-level, clamped RGBA8, BC7, and ASTC LDR storage. Compressed allocation requires
immutable texture storage (OpenGL 4.2/ARB, GLES 3, or WebGL 2) plus format support; unsupported
contexts keep the whole-payload loader. WebGL BC7 additionally requires level-zero dimensions
that are multiples of four. The format metadata follows GX's existing compressed-format contract.
`TextureUploadSpec.rowCount` and `rowBytes` describe pixel rows for RGBA8 and complete block rows
for BC7/ASTC. Partial image edges retain whole encoded blocks; budgets never split a block row.
Sessions consume reusable caller-owned row bytes
before returning, reject partial publication, and transfer texture ownership only at `finish()`.

`TextureData.uploadSpec` retains GPU-only format/size metadata, not fake CPU levels. Compressed
source-backed textures report `isCompressed()` correctly. `TextureStream` supplies a bounded row
reload recipe for RGBA8 and compressed streams, allowing explicit staged arrays without retaining
CPU pixels/blocks or adding a GPU-copy
dependency. Direct `TextureUploadQueue.enqueueKtx2` users may supply the optional `reopen` callback;
without a recipe, GPU-only sources remain ineligible. PNG row decoding and bounded batching reloads
are available through the opt-in path below. Optional native PNG worker execution is also available;
KTX2 reads remain synchronous and there is no sparse residency.
Raw offline mips are selected individually; compressed eager loads retain the compressed mip
chain. Indexed levels must preserve their logical aspect ratio (odd dimensions can violate that).
Explicit offscreen consumers must advance their queue before sampling a context-invalidated
GPU-only backing; the runtime's automatic pump belongs to the main-render boundary.

GXE can automatically place compatible retained or bounded-reloadable RGBA8/BC7/ASTC payloads in staged
arrays when actual workload evidence justifies it. Formats, block sizes, alpha and authored mip
layouts must match; budgets use actual pixel/block bytes. GXE never decompresses to pack or sends
compressed or GPU-only sources through the CPU atlas lane. GPU-only streams reopen independent encoded
inputs through their original asset resolver; only complete pixel/block rows are read into a shared
64 KiB renderer strip. Metadata has its own bound. `TextureMemoryStats.stagingCpuBytes` reports
that scratch separately from GPU totals and source/replica payloads. Reads remain synchronous.
Cancellation/loss revokes the producer recipe and closes independent pending readers, including
late asynchronous inputs. Source content must stay immutable for the recipe's lifetime.

GX exposes the format/source capability through `ITextureArraySourcePreparationContext`, extending
the existing row-preparation transport. `TexturePayloadSnapshot` freezes CPU buffer/layout or
reload-recipe identity without copying blocks. `TextureReplica` can borrow that source and `TexturePlacement`
accepts only identical, complete replacements for compressed/GPU-only sources. Retained and
streamed RGBA8 can share a compatible array without inventing CPU pixels. Capability is checked
for every member, including mixed cohorts; a CPU-only adapter cannot accidentally accept a stream
because a retained member appears first. Source-backed changes retire placements instead of
entering the CPU regional-refresh path. These primitives impose no GX residency policy.
Direct users must preserve the source until the preparation completes and publish only afterward;
mutating bytes in place requires a content revision. Partial authored mip chains retain their
declared last level rather than relying on nonexistent smaller mips.

That is a very strong pattern for menus, help screens, or any content where likely demand can be
predicted slightly ahead of time.

## Opt-In PNG Row Decoding

For optional native RGB8/RGBA8 PNG row decoding, set `TextureStreamOptions.pngRowUploads = true`
and use `addPath` with a runtime or shared upload queue. Other PNG features retain whole-image
compatibility with an explicit `fallbackReason`; selected loads report `loadPath == "png-rows"`.
Stream-owned PNG backings expose batching reload recipes sharing the original decoder budget;
reloads wait without file IO when that budget is busy. Original requests perform a 33-byte header
probe, then wait in the existing queue; advancement starts one decoder per step by default
(`TextureUploadQueue.maxDecoderStartsPerStep`). Explicit queues can borrow an `ITextureWorkExecutor`
to move native file reads/PNG decode off the owner thread, using one additional budgeted strip per
active reader. GPU operations/publication stay on the owner. `TextureWorkExecutor` provides a bounded
standard-pool adapter; ordinary custom sources need the exclusive-transfer `IWorkerAssetByteSource`
capability. Opening/header probes are still synchronous. The option remains off by default; lower
owner work can trade against total completion time. Read the
[support and memory contract](../../docs/png-row-streaming.md) before enabling
it. Ordinary eager texture factories and GXE's default PNG policy are unchanged.

## TextureStream And TileMaps

Streaming makes the most sense with tilemaps when you stream whole pages, not tiny individual tile
textures.

The recommended shape is:

- stream page textures
- bind those pages into a `Tileset`
- let tile layers request visible pages automatically when that suits the design

That keeps the renderer hot path simple while letting residency stay smart.

It fits a world in separate areas, each with its own pages. In a seamless world, where any tile may be beside any other, a
page would stay for the sake of the one tile of it in view. There, load tiles in the groups that arrive together and pack
them in a managed `TextureTree`, whose entries come and go one by one.

## BC7 Made At Run Time

The build compresses packed pages to BC7 with Compressonator. Textures an app makes on the player's machine, such
as content cooked from files the player owns, can be compressed there with `gx.textures.Bc7Encoder`, which writes the
same DDS file (DX10 header, `BC7_UNORM`, one level, straight alpha) in plain Haxe:

```haxe
var dds = Bc7Encoder.encodeImage(lime.graphics.Image.fromFile(pngPath)); // all cores; or encodeDds(rgba, w, h)
sys.io.File.saveBytes(ddsPath, dds);
// Later, where the GPU decodes BC7, load the DDS; elsewhere the PNG
assets.loadTexture(key, assets.supportsTextureFamily(PackedTextureVariantFamily.BC7) ? ddsPath : pngPath);
```

BC7 takes a quarter of the memory of RGBA8. `Bc7Quality.BALANCED` (the default) tries modes 6, 1 and 5 per block;
`FAST` only mode 6, at about twice the speed. Colour counts by alpha, as a shader shows it, so soft sprite edges stay
clean. On a 4096x4096 page of game art BALANCED reads 45 dB PSNR as seen (Compressonator: 43) and takes about 0.7 s on
all cores of a desktop processor, 6 s on one.

For less disk, write KTX2 with ZLIB supercompression instead: `Bc7Encoder.encodeImage(image, BALANCED, 0,
Bc7Container.KTX2_ZLIB)`, or `encodeKtx2(rgba, width, height)` (`Ktx2Writer.bc7` for blocks you already have). A
4096x4096 page of game art goes from 16 MB to 4.3 MB; sparser pages shrink further. `loadTexture` reads `.ktx2` as it
reads DDS, including reading it again after a context loss with `releaseCompressedTextureBytes`. The cost is the
inflate: about 45 to 50 ms per 4096 page natively when a level is read whole, as `loadTexture` does, so do that while
loading. `TextureUploadQueue` reads a few rows a step and the reader inflates only as far as they reach, which keeps
each step to a few milliseconds (the first, which reads the compressed level, is the longest). Zstandard and Basis
supercompression are refused.

On native targets, set both `assets.releaseCompressedTextureBytes = true` and
`assets.deferCompressedTextureBytes = true` before loading DDS textures to read only their headers during asset
loading. The mip layout and encoded sizes are available immediately; the GL context reads each texture's blocks
when it uploads it and releases them afterwards. A later upload, including after context loss, reads the file
again, so keep the source available. This option applies to DDS only; it does not defer PNG or KTX2 decoding. Array
preparation that stages every member together can still make all of their blocks resident at once.

## Choosing Between The Texture Types

Use `Texture` when:

- one file is one draw source
- you do not need naming or runtime packing

Use `TextureAtlas` when:

- art is a sprite sheet
- names and trimming matter

Use `Tileset` when:

- the consumer is a tilemap
- tile ids or tile animations matter

Use `TextureArrayFamily` when:

- same-sized loose textures should batch together

Use `TextureBook` when:

- you want a batching container for whole pages

Use `TextureTree` when:

- you want a higher-level batching structure with one namespace
- art from many sources is drawn together

Use `TextureStream` when:

- residency, eviction, and demand loading are the main problem

## Tips

- Start simple. Most projects begin with `Texture`, `TextureAtlas`, and `Tileset`.
- Bring in `TextureTree` when batching domains and page organization truly matter.
- Bring in `TextureStream` when memory pressure or demand loading matters.
- Do not ask one type to solve both batching and residency if Graphaxe already split those jobs for
  you.

If you want the app-architecture side of those choices, read
[Bundles, Residency, And Loading Strategy](./bundles-residency-and-loading-strategy.md).
