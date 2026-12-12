# Asset Manager

`gx.assets.AssetManager` is the runtime service that turns build-time asset rules into usable live
objects.

It is one of the most important services on the runtime because it sits in the middle of several
systems at once:

- the generated asset catalog
- the low-level backend
- the active render context
- the audio engine

That is why Graphaxe asset loading feels more structured than "read bytes and hope for the best."

## What It Manages

The manager caches and serves a broad set of asset kinds, including:

- textures
- texture atlases
- tilesets
- bitmap fonts and regular fonts
- text, bytes, JSON, and XML
- manifest-backed asset roots
- sounds
- particle effects
- texture-array families

In real projects, this means `runtime.assets` becomes the normal entry point for almost every
runtime-loaded resource.

## Typed Refs And Catalog Access

The nicest way to use `AssetManager` is with generated refs.

That means code reads like this:

```haxe
runtime.assets.get(Assets.shell.cardGlow);
runtime.assets.prepare(Bundles.world, null, onReady);
```

instead of this:

```haxe
runtime.assets.getTexture("shell/card_glow");
runtime.assets.prepare(runtime.assets.resolveBundle("world"), null, onReady);
```

Both work. The typed path is just safer and easier to maintain.

When you do need catalog-level access, the useful methods are:

- `resolve(path)`
- `resolveBundle(name)`
- `entry(path)`
- `children(path)`
- `entriesAt(path, recursive)`

## The Day-To-Day Loading Surface

The runtime-side methods you will use most are:

- `get(ref)`
- `load(ref, onComplete, ?onError, policy)`
- `prepare(bundle, onProgress, ?onComplete, ?onError, concurrency = 1)`
- `pin(bundle)`
- `release(bundle)`
- `evict(ref)`

`prepare(...)` loads one file at a time unless you pass a `concurrency`. A browser fetches several at once well: the
showcase passes 6 on html5.

That naturally leads to a healthy workflow:

- preload what the next scene truly needs
- pin long-lived bundles
- release bundles when the player leaves that area or mode

This is a lot cleaner than letting every scene invent its own caching rules.

A picture loaded from a PNG or JPEG file beside the app calls its `onComplete` later, never during the call that asks
for it. In a browser the browser decodes it; on native targets Lime reads the file on its file worker and decodes it on
its decode pool, and the picture is handed over on the main thread between frames. A frame that asks for many pictures,
as a seamless world does when its first chunks arrive, isn't held up while they decode. Code that needs a picture
before it goes on waits for its callback, or prepares its bundle first. Compressed textures (DDS, KTX2) and pictures
read from a mounted pack are still read on the calling thread. An asset that is already in the cache calls `onComplete`
at once.

One important subtlety: `prepare(...)` and `pin(...)` are intentionally separate. Preparing gets the
bundle ready; pinning tells Graphaxe the bundle should stay resident. That distinction matters a lot
once your app has real scene flow.

## Direct Named Loading

Graphaxe also supports direct runtime-driven loading for cases where the asset is not already in the
generated catalog.

Useful helpers include:

- `loadBitmapData(...)`
- `loadTexture(...)`
- `loadTextureAtlas(...)`
- `loadManifest(...)`
- `loadText(...)`, `loadBytes(...)`, `loadXml(...)` and `loadJson(...)`
- `loadSound(...)`, and `streamSound(...)` for music
- `addText(...)`
- `addBytes(...)`
- `addXml(...)`
- `addJson(...)`
- `addManifest(...)`
- `addTexture(...)`
- `addTextureAtlas(...)`
- `addSound(...)`

This is especially helpful for editor tooling, modded content, or runtime-import workflows.

## Manifest-Backed Roots

Manifest-backed roots are the bridge between Graphaxe's typed asset world and very large dynamic
data sets.

At build time, a manifest-backed `AssetRule` still stages through Graphaxe normally. At runtime,
`AssetManager` can then load that root as one typed asset and hand you an `AssetManifest`:

```haxe
runtime.assets.load(Assets.ff7Fields, function(manifest)
{
	var field = manifest.entry("background-layers/mds5_5/mds5_5.json");
	if (field != null)
	{
		runtime.assets.loadJson(field.logicalPath, field.runtimePath, function(data)
		{
			// ...
		});
	}
});
```

That manifest gives you:

- `entry(path)`
- `resolve(path)`
- `children(path)`
- `entriesAt(path, recursive)`

So the normal pattern is:

1. load the manifest root once
2. discover the files you need
3. feed each entry's `runtimePath` back into the existing `loadJson`, `loadTexture`, `loadBytes`,
   or `loadText` helpers

This keeps one Graphaxe asset system across targets while avoiding gigantic native generated
catalogs for bulk data roots.

## Packed Texture Variant Selection

This is where the build pipeline and runtime truly meet.

Generated catalog entries can carry packed texture variants. When `AssetManager` loads a texture-
backed entry, it checks the current render context, chooses the best supported family, and falls
back to raw when needed.

That selection path is used for:

- plain textures
- atlas companion textures
- bitmap font companion textures
- particle effect companion textures

This is why attaching the render context matters. The asset manager is not just choosing a file; it
is choosing the best usable file for the active renderer.

## Why `setRenderContext(...)` Matters

Packed texture support is renderer-aware.

If no render context is attached yet, compressed variants are skipped and Graphaxe falls back to
raw assets. That is safe, but it is not what you want forever in a renderer-heavy app.

The runtime handles this for you during normal startup:

```haxe
assets = new AssetManager(assetBackend, audio);
assets.setRenderContext(context);
```

That means most app code can just rely on `runtime.assets` and get the right variant behavior.

## Bundles And Residency

Bundles are where the asset system starts to feel like a real content pipeline instead of a bag of
load calls.

Use bundles to describe meaningful app phases:

- `startup`
- `shell`
- `world`
- `media`
- `ui`

The showcase sample does this in `samples/showcase/Graphaxe.hx`, and it is a good pattern to copy.

## Audio And Decoder Integration

The asset manager is also wired into:

- `AudioEngine`
- generated decoder hooks

That means:

- loaded sounds follow the active audio engine
- raw text, JSON, XML, or bytes assets can become typed decoded values through the catalog

Once you start using typed refs, decoders, and bundles together, the asset layer becomes a very
strong foundation for larger apps.

## Tips

- Prefer `prepare(...)` and bundles over scattered individual loads when a whole screen or scene is
  about to come online.
- Use direct named loading only when the content really is runtime-driven or outside the generated
  catalog.
- Let `runtime.assets` own texture loading so renderer capability checks stay in one place.
- If an asset is important enough to name in code, it is usually important enough to give a typed
  ref.
- Keep display lifetime and asset lifetime separate in your head. Removing an `Image` does not
  evict the texture it came from.

For the practical loading model behind those calls, read
[Bundles, Residency, And Loading Strategy](./bundles-residency-and-loading-strategy.md).

For the cleanup side of that ownership story, read
[Ownership, Disposal, And Cleanup](../runtime/ownership-disposal-and-cleanup.md).
