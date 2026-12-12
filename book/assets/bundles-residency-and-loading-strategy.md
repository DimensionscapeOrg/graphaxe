# Bundles, Residency, And Loading Strategy

This is the chapter that turns Graphaxe assets from "they load somehow" into a predictable part of
your app architecture.

The framework already gives you the right building blocks:

- typed refs
- bundles
- `prepare(...)`
- `pin(...)`
- `release(...)`
- `evict(...)`
- texture residency systems like `TextureStream`

What matters is learning what job each one owns.

## Think In Lifetimes, Not Files

The cleanest Graphaxe asset code usually starts with one simple question:

how long should this content stay meaningfully available?

That leads to much better decisions than thinking asset-by-asset.

Most projects naturally end up with a few lifetime buckets:

- boot or shell assets
- shared long-lived assets
- scene or mode assets
- streamed or demand-driven assets

Those buckets map naturally onto Graphaxe bundles and residency tools.

## `prepare(...)`, `pin(...)`, `release(...)`, And `evict(...)` Do Different Jobs

These four calls are related, but they are not interchangeable.

### `prepare(bundle, ...)`

Use `prepare(...)` to load a bundle's resident assets into cache.

That is the right call when:

- a scene is about to open
- a loading overlay is visible
- you want progress reporting
- you want the next phase warm before activation

Important detail:

- `prepare(...)` loads
- it does not pin
- the first file that fails to load ends the whole call, and `onError` gets the error

That separation is useful. It means you can preload something before deciding whether it should stay
resident for a while.

### `pin(bundle)`

Use `pin(...)` when the bundle should stay resident.

This is the residency commitment call.

It is a good fit for:

- shell art
- currently active scene bundles
- long-lived shared UI or audio packs

Another important detail:

- `pin(...)` does not load

If the bundle has not been prepared or loaded yet, pinning alone is not the whole story.

### `release(bundle)`

Use `release(...)` when that residency guarantee is no longer needed.

This is the normal counterpart to `pin(...)`.

The practical meaning is:

- the bundle is no longer protected by your scene or shell
- assets whose rule is marked `AssetCacheHint.TRANSIENT` are evicted when the last pin goes
- all others stay cached until you call `evict(ref)`

So mark the art of a level or a scene as transient, in `Graphaxe.hx`:

```haxe
private static function transient(rule:AssetRule):AssetRule
{
	rule.cacheHint = AssetCacheHint.TRANSIENT; // import gx.assets.AssetCacheHint
	return rule;
}
```

Then add its rule with `.asset(transient(AssetRule.texture("assets/world")))`.

In Graphaxe, bundle pinning is reference-counted. If something is pinned more than once, it should be
released the same number of times before the count truly reaches zero. Releasing a bundle that was never pinned does
nothing, so its transient assets stay too.

### `evict(ref)`

Use `evict(...)` when you want to remove one resident asset manually and it is not pinned.

This is a lower-level tool than bundle release. Most app flow should be designed around bundle
boundaries first, and only reach for manual eviction when one-off residency control genuinely helps.

It returns `false`, and evicts nothing, when the asset is pinned or a `TextureStream` is using it.

Either way, what is evicted is freed, and loading it again reads its file again. On the web that asks the
browser, which is quick when the server lets it keep a copy. The exception there is an asset packaged with
`AssetRule.embed(...)`: a web build loads those before the app starts and keeps them. Use `copy(...)` for art that
should come and go.

## The Most Useful Mental Model

Think of the calls like this:

- `prepare(...)` gets content ready
- `pin(...)` promises it should stay ready
- `release(...)` withdraws that promise, and frees what is marked transient
- `evict(...)` removes one cached resident explicitly

That framing tends to make scene code much easier to reason about.

## Bundle Boundaries Should Match User-Facing Modes

The best bundles are usually not technical buckets like:

- `textures-a`
- `textures-b`
- `misc`

They are usually user-facing or feature-facing buckets like:

- `shell`
- `world`
- `media`
- `ui`
- `fx`

That is one of the reasons the showcase sample feels clean. Its bundles line up with real app
surfaces, not random file categories.

When bundle names match real app phases, it becomes much easier to answer:

- what should preload here?
- what should stay pinned?
- what should release when this screen closes?

## A Reliable Scene-Loading Pattern

For most apps, a strong default flow looks like this:

1. Begin scene preparation.
2. Call `runtime.assets.prepare(bundle, ...)`.
3. Show progress if the scene is heavy enough to justify it.
4. On success, `pin(bundle)` if the scene should own residency while active.
5. Activate the scene.
6. On scene exit, `release(bundle)` when that residency guarantee should end.

That is simple, and it scales well.

```haxe
function showWorld():Void
{
	runtime.assets.prepare(Bundles.world, onProgress, function()
	{
		runtime.assets.pin(Bundles.world);
		worldScreen.activate();
	}, onError);
}

function hideWorld():Void
{
	worldScreen.deactivate();
	runtime.assets.release(Bundles.world);
}
```

That example is intentionally plain. Plain is good here. Asset flow should be boring and easy to
audit.

## Why An Orchestrator Can Be Worth It

Once a project has several screens, one small orchestration helper often pays off immediately.

The showcase app does exactly this. Its bundle orchestrator:

- ignores invalid bundle refs early
- avoids starting duplicate prepares for the same bundle
- pins successfully prepared bundles once
- treats already pinned bundles as ready immediately

That is a very practical pattern for larger apps because it keeps every screen from reimplementing
the same loading bookkeeping.

If your project has more than a couple of bundle-owning screens, a tiny helper like that is usually
worth writing.

## Bundle Loading Deduplicates Resident Assets

This is an easy detail to miss, and it is one of the reasons bundle loading is more useful than a
loop of one-off load calls.

Under the hood, Graphaxe bundle preparation queues unique resident asset ids, not every entry as if
all entries were independent files.

In practice, that means:

- multiple subtextures from one atlas do not load the atlas repeatedly
- a bundle can describe many typed refs without creating redundant resident loads

That makes bundle loading the right default for whole screens and scenes, not just a convenience
wrapper.

## Use Direct Named Loads Sparingly

Graphaxe absolutely supports direct runtime-driven loading:

- `loadTexture(...)`
- `loadBitmapData(...)`
- `loadTextureAtlas(...)`
- direct `add*` methods

That is great for:

- editors
- modded content
- imported user files
- tools that work outside the generated catalog

It is not usually the best default for the main app flow when the content already belongs in the
typed catalog.

If the asset is stable enough to plan around, it is usually stable enough to put behind a typed ref
and a meaningful bundle.

## Batching And Residency Are Different Problems

This is one of the biggest asset-system ideas in Graphaxe:

- `TextureTree` is mainly about batching and organization
- `TextureStream` is mainly about residency and demand loading

They solve different problems.

If your question is:

- how do these pages batch together?
- how do I keep one namespace over several atlas pages?
- how do I mix fixed and managed runtime-packed content?

you are usually in `TextureTree` territory.

If your question is:

- how do I keep only some levels resident?
- how do I prefetch likely upcoming content?
- how do I enforce a resident memory budget?

you are usually in `TextureStream` territory.

## `TextureTree` Is Great For Stable Scene Domains

Use `TextureTree` when a scene wants one coherent texture namespace with clear page ownership.

Its policy model is especially helpful:

- `FIXED` for compile-time pages
- `MANAGED` for runtime-packed pages
- `HYBRID` when both need to coexist

This makes it a very good fit for:

- world tiles
- character pages
- scene-specific art domains
- batching-focused content groups

If the scene mostly knows what content belongs to it and wants that content to batch well,
`TextureTree` is often the right answer.

## `TextureStream` Is Great For Variable Working Sets

`TextureStream` is the better tool when the content set is bigger than the resident set you want to
keep in memory.

Its most important idea is:

- one stable published `Texture` handle per logical id

Higher-level code can keep using that texture handle while the stream upgrades or evicts resident
levels behind the scenes.

That is extremely useful for:

- character portraits
- large UI art
- world pages that come and go with demand
- progressive detail loading

It also supports:

- `request(...)`
- `prefetch(...)`
- `release(...)`
- `evict(...)`
- automatic entry and byte budgets

That gives you a real residency tool instead of a one-off loading trick.

## A Good Streaming Habit

Use `request(...)` for what is needed now.

Use `prefetch(...)` for what is likely needed soon.

Use `release(...)` when the logical consumer is no longer asking for that entry.

That pattern is much healthier than only ever requesting and hoping the stream figures out your app's
intent by magic.

## Streaming Likes Page-Level Thinking

When streaming interacts with tile or world content, page-level thinking usually works better than
tiny individual resource thinking.

Good pattern:

- stream page textures
- bind those pages into a `Tileset` or related scene structure
- let visibility and demand choose which pages stay resident

Less good pattern:

- treat every tiny tile as if it needs its own residency lifecycle

Graphaxe already gives you tools that work at more useful granularity than that.

A page is the wrong size too, though, if its pictures aren't wanted together. Let what arrives together decide: a region's
tiles, a monster's walk, a set of armour. The build can make each folder of those
[a sheet of its own](../project/assets-and-typed-accessors.md#cropping-and-packing-pictures).

Loading and drawing don't have to use the same pages. A seamless world loads a sheet for each thing as it comes near, and
draws them all from a managed `TextureTree`, which is also where they batch with each other.

## Practical Lifetime Strategy

Here is a strong default strategy for many projects:

- pin shell and always-visible UI bundles after boot
- prepare and pin the active scene bundle while that scene is live
- mark scene art `TRANSIENT`, and release its bundle when leaving the scene unless fast return truly matters
- use `TextureTree` for scene batching domains
- use `TextureStream` only where residency pressure or large working sets actually justify it

That last point matters. Streaming is powerful, but you do not need it everywhere just because it
exists.

## Common Mistakes

- Calling `pin(...)` and assuming that also loaded the bundle.
- Preparing content with no clear release or residency plan.
- Making bundles around random file groupings instead of app phases.
- Using direct named loads for core app content that should really live in the typed catalog.
- Reaching for `TextureStream` when the real problem is batching, not residency.
- Reaching for `TextureTree` when the real problem is memory pressure, not namespace or batching.

## Tips

- Let screen boundaries define when bundles prepare and release.
- Use one small loader or orchestrator helper once several screens share the same asset flow.
- Keep shell bundles pinned if the app shell never really goes away.
- Treat `prepare(...)` and `pin(...)` as intentionally separate steps.
- Use streaming where the working set truly changes over time, not as a default replacement for all
  texture loading.

## The Main Thing To Remember

Graphaxe asset loading becomes much easier once you stop thinking in terms of isolated file loads and
start thinking in terms of ownership and lifetime.

That is the real power of the system: bundles describe app phases, pinning describes residency
intent, and the texture types let batching and residency stay separate instead of forcing one tool to
solve both problems badly.
