# Assets And Typed Accessors

Graphaxe's asset story has two layers:

- build-time asset rules in `ProjectSpec.AssetRule`
- runtime loading and residency through `gx.assets.AssetManager`

This chapter is about the build-time side: how files enter the project, how texture processing is
configured, and how typed refs are generated so app code can stop passing strings around.

## Why Typed Accessors Matter

Typed asset accessors are one of the easiest ways to make a Graphaxe codebase feel more solid.

Instead of:

```haxe
runtime.assets.getTexture("ui/button/play")
```

you write:

```haxe
runtime.assets.get(Assets.ui.button.play)
```

That gives you:

- autocomplete
- safer refactors
- fewer path typos
- an obvious place for bundles and decoder rules

On teams, this pays for itself quickly.

## Asset Rules

`AssetRule` is the build-time inclusion rule. The public factories are:

- `AssetRule.embed(...)`
- `AssetRule.copy(...)`
- `AssetRule.external(...)`
- `AssetRule.texture(...)`

Use them like this:

- `embed` when the asset should live inside the built app bundle
- `copy` when the file should ship next to the build output
- `external` when the app expects to find it outside the normal package
- `texture` when the asset should go through Graphaxe's texture pipeline

For most games and apps, `copy(...)` and `texture(...)` are the two workhorses.

## Catalog Modes

Asset rules now have two catalog modes:

- `AssetCatalogMode.TYPED`
- `AssetCatalogMode.MANIFEST`

`TYPED` is the default. It generates the familiar per-file `Assets.*` refs.

`MANIFEST` is for large directory roots where per-file typed code generation would be the wrong
tradeoff. Instead of emitting one typed ref per file, Graphaxe:

- stages the directory like a normal asset root
- generates one typed ref for the root itself
- writes a compact runtime manifest under that root

The easiest way to opt in is:

```haxe
.asset(AssetRule.copy("exports/ff7-fields", "ff7-fields").manifest())
```

Use manifest mode when:

- the tree is tool-generated
- code will discover files dynamically
- the number of files is too large for native typed-catalog codegen to scale comfortably

Do not use it when:

- app code wants direct named refs for the leaf assets
- the tree is small and curated enough that autocomplete is the real win

Right now, manifest-backed roots must point at directories and do not support
`AssetPackaging.EXTERNAL`.

## What `rename`, `namespace`, And `alias` Actually Do

These three fields look similar, but they solve different problems:

- `rename` changes the runtime base path
- `namespace` changes the logical catalog root
- `alias` changes the generated logical leaf name

That matters because physical file layout and generated code do not have to be identical. You can
keep a source folder structure that makes sense for artists or tools while still generating clean
refs for app code.

## Texture Pipeline Settings

`AssetRule.texture(...)` adds an `AssetTextureSpec`, which currently exposes:

- `mode`
- `profile`
- `keepRawFallback`
- `cook` (default `false`)
- `mipmaps` (default `false`, applies to cooked KTX2)

The two texture modes are:

- `PACKED`
- `RAW`

`PACKED` routes eligible source images through the packed texture pipeline. `RAW` keeps the assets
as normal copied files.

GPU texture compression is opt-in through the `texture_compression` define. PNG cooking can be
enabled independently with `.cooked()`.

The profile helpers are:

- `SMART`
- `MOBILE`
- `DESKTOP`
- `MOBILE_AND_DESKTOP`

In practice:

- use `SMART` when you want Graphaxe to choose a sensible output family per target
- use `MOBILE_AND_DESKTOP` when you want one asset root to serve both lanes
- use `RAW` for assets that should never go through compressed variants

The showcase sample is a good real-world example:

```haxe
.asset(AssetRule.texture("shell", AssetTextureMode.PACKED, null, PackedTextureProfile.MOBILE_AND_DESKTOP))
.asset(AssetRule.texture("baseline_raw", AssetTextureMode.RAW))
```

## Shipping asset packs

Assign copied asset rules to a named pack, then enable packing for a desktop build.
Rules with the same pack name and build condition share one archive.

```haxe
.asset(AssetRule.texture("assets/boot").cooked({keepRawFallback: false}).pack("startup"))
.asset(AssetRule.copy("assets/levels").pack("levels"))
```

```sh
graphaxe build windows -Dasset_packs
```

Packed builds use the `packed` subdirectory of the configured output path. For the default
Windows setup that is `bin/packed/windows/bin`. Use the same define for `graphaxe test`,
`run`, and `clean`. Clean the packed output before release if the set of packaged files has
changed since a previous build.

Typed refs, bundles, and Graphaxe asset paths are the same in loose and packed builds. The
shipping index contains numeric keys, offsets, and lengths. The loader opens each archive on
first use and streams individual entry ranges from it. Payloads are stored as produced by the
asset pipeline, including GPU-compressed or raw KTX2 textures. Group assets by when the game
loads or distributes them. The pack's byte layout is deterministic for identical inputs.

Version one supports Windows, macOS, and Linux builds, copied typed asset rules, and packs
smaller than 2 GiB. Keep audio, video, native fonts, and files opened directly by native
libraries in separate loose rules. The pack format adds no encryption or full-archive
compression. Projects targeting the browser can continue to build loose assets.

## Automatic Texture Compression

The texture pipeline generates GPU-compressed variants when the build enables `texture_compression`.

With `texture_compression` enabled, that means:

- ASTC output for the mobile lane
- BC7 output for the desktop lane
- raw images still available as the safety net

That opt-in model keeps ordinary iteration builds lighter, while still letting shipping or profiling
builds choose the best supported runtime variant without forcing you to split asset declarations
into separate per-target trees.

## Staging, Cache, And Tool Discovery

### Cooked PNG variants

For texture roots where load time matters, cook PNGs to lossless RGBA8 KTX2 as part of the build:

```haxe
.asset(AssetRule.texture("assets/textures").cooked())
```

The same generated asset refs work for eager loads and `TextureStream.addAssetRef`. Supported
file-backed streams with a shared upload queue read and upload strips without decoding PNG at runtime.
When the same typed texture is used by both, they share its backing. Evicting a stream releases
its lease while the asset cache can keep the backing for other consumers.

Install [Khronos KTX-Software](https://github.com/KhronosGroup/KTX-Software/releases) and put
`ktx` on PATH, or set `GRAPHAXE_KTX` to its native executable. A project/framework-local
`tools/texture-tools/ktx-software/bin/ktx` executable is also discovered. No installer is run
implicitly. An explicitly requested cook fails with an actionable error if the tool is missing
or fails. `RAW` roots remain untouched.

The pipeline emits an RGBA8 UNORM KTX2 variant through `ktx create` and ships the original PNG
as a fallback by default. Use `.cooked({keepRawFallback: false})` to ship only cooked PNG payloads if the
app loads those assets through the generated catalog. Code that opens the original PNG path
directly needs the fallback. Cooking applies to typed catalog rules with COPY or EMBED packaging.
The encoder is instructed to assign, not convert, transfer/primaries metadata: the cook preserves
the existing byte-sampling convention, rather than silently introducing linear-light rendering.
This is an 8-bit runtime representation, not a promise to preserve 16-bit source precision.
Other image formats retain their current paths. BC7/ASTC generation remains independent and
supported compressed variants are preferred before cooked RGBA8, then the original PNG.

Source content, executable signature, cook version, and mip-generation setting participate in
the existing build cache. Cooked paths retain the source extension (`ship.png.ktx2`) to avoid
cross-extension collisions. Generated asset references keep their original logical identity.

The cooked file is uncompressed, indexed KTX2. It skips PNG decoding but is usually larger
on disk and still uses RGBA8 GPU storage. Enable offline mips with `.cooked({mipmaps: true})` for
`TextureStream.addKtx2Level`; an ordinary raw KTX2 load materializes level zero only. This does not
yet introduce authored raw mip-chain uploads or automatic quality selection. With an owning runtime,
`TextureStream` can strip-upload raw RGBA8 from streaming sources without retaining the entire
selected mip; see the [streaming chapter](../assets/textures-atlases-and-streams.md).

KTX2 BC7 and ASTC LDR payloads can also be read without decompression to RGBA. KTX2 Basis/Zstd,
arrays, cubemaps, and unsupported transforms are rejected explicitly; the existing BC7/DDS and
ASTC/KTX1 build outputs are unchanged.

### Generated output

The texture pipeline writes staged output under:

- `graphaxe-build/texture-build`

It writes cache manifests under:

- `.graphaxe/cache/textures/<target>/`

Tool discovery currently checks:

1. environment variables such as `GRAPHAXE_ASTCENC`
2. vendored tool paths under `tools/texture-tools/...`
3. the system `PATH`

If the encoder tools are missing, Graphaxe warns and keeps the raw path alive. That is a good
developer experience: your build stays informative instead of collapsing completely.

## Typed Asset Catalogs

Typed asset generation is configured with `assetCatalog(...)`.

The main builder methods are:

- `packageName(...)`
- `bundle(name, include, ?exclude)`
- `decoder(pattern, typeName, methodPath, source)`

The generated output includes:

- `Assets`
- `Bundles`
- `AssetCatalogGenerated`

That means the catalog is not just a tree of asset ids. It is also where you describe preload
groups and higher-level decoded content.

Manifest-backed roots also appear in `Assets`, but as one root handle instead of thousands of leaf
handles.

## Decoders

Decoders are the right tool when a raw JSON, XML, text, or bytes asset should become a typed
runtime object.

The supported raw source kinds are:

- `JSON`
- `TEXT`
- `XML`
- `BYTES`

This is great for app-specific data models. Instead of sprinkling parse logic all over the codebase,
you define the conversion once and let the generated catalog expose the typed result.

## Example

```haxe
.asset(AssetRule.texture("assets/textures"))
.asset(AssetRule.copy("assets/data"))
.assetCatalog(function(catalog)
{
	catalog.packageName("sample.assets");
	catalog.bundle("startup", ["textures/**", "data/ui/**"]);
})
```

After `graphaxe sync` or a normal build, runtime code can use the generated refs:

```haxe
import sample.assets.Assets;
import sample.assets.Bundles;

runtime.assets.prepare(Bundles.startup, null, function()
{
	var texture = runtime.assets.get(Assets.textures.logo);
});
```

And for a manifest-backed root:

```haxe
runtime.assets.load(Assets.ff7Fields, function(manifest)
{
	for (entry in manifest.entriesAt("background-layers", true))
	{
		if (entry.kind != AssetKind.JSON) continue;
		runtime.assets.loadJson(entry.logicalPath, entry.runtimePath, function(data)
		{
			// ...
		});
	}
});
```

That is still one asset system. The runtime is just discovering data through a manifest instead of
through one giant compiled typed tree.

That is the sweet spot Graphaxe is aiming for: you describe the asset layout once, then consume it
through typed refs everywhere else.

## Tips

- Group asset rules by intent: textures together, raw data together, external files together.
- Prefer typed refs for any asset your code touches more than once.
- Prefer manifest roots for bulk data sets that are discovered dynamically at runtime.
- Use bundles to describe real app phases such as `startup`, `world`, or `ui`, not random folders.
- Use `graphaxe sync` after changing catalog rules so generated refs stay current while you work.
