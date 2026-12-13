# TileMaps And Tilesets

`gx.display.TileMap` is Graphaxe's chunked, layered tile renderer.

The important part of the design is that `TileMap` stays renderer-focused. It only consumes a
`Tileset`. That allows tilemaps to benefit from `TextureAtlas`, `TextureTree`, `TextureStream`, and
texture-array workflows without teaching the renderer about every one of those systems directly.

## The Mental Model

Think of the stack like this:

- `Texture` is a concrete draw source
- `TextureAtlas` names regions on one texture page
- `TextureTree` organizes compatible pages for batching
- `TextureStream` controls residency for whole textures
- `Tileset` maps tile ids onto those sources
- `TileMap` renders those tile ids

That layering is one of Graphaxe's best design choices. Tile rendering stays fast, but projects can
still evolve into smarter batching and residency strategies later.

## Why TileMap Exists

Use `TileMap` when:

- the world is naturally a cell grid
- you want several layers in one scene unit
- camera movement should cull work by chunk
- many repeated tiles should render efficiently
- per-cell transforms, tint, alpha, or animation matter

Use ordinary `Image` objects instead when the scene is really a small collection of distinct things,
not a grid.

## Core Types

The main user-facing pieces are:

- `TileMap`
- `TileMapLayer`
- `Tileset`
- `TilesetAnimation`
- `TileFlags`
- `TileMapView`

Most of your day-to-day work happens on `TileMapLayer` and `Tileset`.

## Basic Grid Workflow

The smallest tilemap setup is still very approachable:

```haxe
var terrainTexture = assets.getTexture("terrain.sheet");
var terrain = Tileset.fromTextureGrid(terrainTexture, 16, 16);

var map = new TileMap(16, 16, 32, 32);
addChild(map);

var ground = map.addLayer("ground", terrain);

var grass = terrain.getGridId(0, 0);
var dirt = terrain.getGridId(1, 0);

ground.beginEdit();
ground.fillRect(0, 12, 80, 1, grass);
ground.fillRect(0, 13, 80, 4, dirt);
ground.setTile(6, 11, grass, TileFlags.FLIP_X);
ground.endEdit();
```

That shows the normal authoring loop:

1. build a `Tileset`
2. create the `TileMap`
3. add one or more layers
4. write tile ids into the layers

`beginEdit()` and `endEdit()` are worth using whenever many cells change together. They keep the
dirty-work cost predictable.

## Layers, Camera, And Parallax

Each layer has its own presentation controls, including:

- `offsetX`, `offsetY`
- `parallaxX`, `parallaxY`
- `alpha`
- `tint`
- `visible`
- `shaderMaterial`

That makes one tilemap root enough for background, gameplay, overlay, and decoration layers.

Scroll the map with `scrollX` and `scrollY`; each layer moves by its own parallax.

```haxe
map.scrollX = cameraX;
map.scrollY = cameraY;

var hit = map.pickTileAtGlobal(event.globalX, event.globalY); // layer, tileX, tileY, tileId
```

`pickTileAtGlobal` finds the topmost tile under a point of the stage, or `null`. `globalToTile`,
`localToTile`, `tileToGlobal`, `tileToLocal` and `getTileBounds` convert between places and tiles.

The MegaWorld showcase scene is a strong reference here. It uses one tilemap with cloud, two
backdrop, water, ground, pickup and prop layers, then changes parallax and shader state per layer.

## A Real Example From The Showcase

The world demo builds a `TileMap`, attaches several layers, and then uses a `TextureTree`-backed
tileset for batching-friendly page organization:

```haxe
tileMap = new TileMap(TILE_SIZE, TILE_SIZE, 13, 6);
backdropCloudLayer = tileMap.addLayer("clouds", worldTileset);
backdropFarLayer = tileMap.addLayer("far-back", worldTileset);
backdropMidLayer = tileMap.addLayer("mid-back", worldTileset);
waterLayer = tileMap.addLayer("water", worldTileset);
groundLayer = tileMap.addLayer("ground", worldTileset);
pickupLayer = tileMap.addLayer("pickups", worldTileset);
decoFrontLayer = tileMap.addLayer("props", worldTileset);
```

Later, it adds tile animations such as water and box coins through the tileset:

```haxe
tileset.addAnimation(TILE_BOX_COIN_A, [TILE_BOX_COIN_A, TILE_BOX_COIN_B], 3.0);
tileset.addAnimation(TILE_WATER_TOP_A, [TILE_WATER_TOP_A, TILE_WATER_TOP_B], 2.6);
```

That is a very "Graphaxe" workflow: tile data stays simple, while the higher-level texture system
does the heavy lifting.

To animate one cell its own way, call `setAnimationOverride(tileX, tileY, animationId, phaseOffset, speedScale)`
on its layer.

## TileMap Views

`createView(...)` creates another display object that renders the same source tile data.

This is useful for:

- split-screen
- minimaps
- layered composites
- reusing the same world data in more than one viewport

The key point is that a view is not a second tilemap copy. It is another way to render the same
map.

## Tileset Is The Bridge

`Tileset` can be built from:

- `fromTextureGrid(...)`
- `fromTextureAtlas(...)`
- `fromTextureTreeEntries(...)`
- `fromTextureTreePageGrid(...)`
- `fromTextureStreamPageGrid(...)`

That is why it is such an important type. It lets your tile code stay stable while your texture
strategy gets smarter.

When a bound `TextureTree` or `TextureStream` changes, the tileset dispatches change events and the
tilemap layers invalidate their chunk data automatically. In most cases, you do not have to hand-
roll that bookkeeping yourself.

## Render Modes

`renderMode` says how a map is drawn. It looks the same either way, and `AUTO`, which every map starts with, suits nearly all:

- `SHARED`: chunks, layers and what stands on them share draws as far as their textures let them.
- `DIRECT`: the map draws itself, with a draw for each chunk in view, layer and texture, and what is before it and after it
  can't share one. `runtime.getBatchEnds()` counts these draws as `tile_map`.
- `AUTO`: `SHARED`, unless the chunks in view hold more than 16,383 tiles, which is what one draw holds. So many take more time
  to copy than the draws do that sharing saves. A view counts the layers that it shows.

Choose one of the others only where you have measured that it does better.

## Performance Guidance

The biggest tilemap wins usually come from a few simple habits:

- stream and batch whole pages, not tiny individual tile textures
- use `beginEdit()` and `endEdit()` around bulk writes
- keep chunk size at the default until profiling gives you a reason to tune it
- use layers for structure instead of spawning a swarm of loose image objects

Chunk sizing is a tradeoff:

- smaller chunks improve culling and localized rebuilds
- larger chunks reduce chunk count and can be better when most of the map stays visible

## Recommended Shapes

These are good default patterns:

- regular tilesheet:
  `Texture` -> `Tileset.fromTextureGrid(...)` -> `TileMap`
- a folder of tile pictures, which the build packs for you:
  `AssetRule.texture("assets/tiles").atlased({trim: false})` -> `TextureAtlas` -> `Tileset.fromTextureAtlas(...)` -> `TileMap`.
  `trim: false` keeps the clear edges of each picture, so it stays a whole cell
- named prop atlas:
  `TextureAtlas` -> `Tileset.fromTextureAtlas(...)` -> `TileMap`
- batching-heavy page set:
  `TextureTree` -> `Tileset.fromTextureTreeEntries(...)` or `fromTextureTreePageGrid(...)` -> `TileMap`
- streamed biome pages:
  `TextureStream` -> `Tileset.fromTextureStreamPageGrid(...)` -> `TileMap`

## Tips

- Keep `Tileset` ownership and `TileMap` rendering concerns separate in your own code too.
- Animate tiles through the tileset when many cells share the same animation pattern.
- Use per-layer parallax before building a second tilemap unless you truly need separate map data.
- Treat `TileMapView` as a rendering tool, not a data fork.
