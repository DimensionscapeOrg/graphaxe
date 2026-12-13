# Images

`Image` is the everyday textured draw object in Graphaxe.

If you need to put one texture or subtexture on stage, transform it, tint it, animate it, or use it
as part of a larger scene, `Image` is usually the first thing to try.

That sounds simple, but it is worth saying clearly: a lot of Graphaxe scenes go
surprisingly far with just `Sprite`, `Image`, `TextField`, and a few controls.

## Image

`gx.display.Image` is the standard textured quad type.

Use it when:

- one texture region should become one display object
- you want normal display-tree transforms and hit testing
- you do not need cell-based tile indexing

The showcase scenes lean on `Image` heavily. Large backdrops, glows, reaction rings, UI chrome, and
character stand-ins are all built from images because the display-list overhead is small and the
workflow is clear.

## GridMode

`Image` also supports alternate mesh generation through `gridMode`.

The modes are:

- `GridMode.None`
- `GridMode.Scale9(grid)`
- `GridMode.Scale9Tiled(grid, repeatCenterX, repeatCenterY)`
- `GridMode.Tile(tileGrid)`

Use them like this:

- `None` for a normal textured quad
- `Scale9` for stretchable UI chrome, panels, and frames
- `Scale9Tiled` for frames whose edges and centre should repeat instead of stretch
- `Tile` for repeated fills anchored in local image space

`Scale9` is a great fit for UI skins that need to stretch without distorting corners. `Tile` is
useful for patterned fills, strips, and background textures that should repeat instead of stretch.

## When To Use Image

Reach for `Image` when:

- the content is one object in the scene
- transforms happen at the object level
- you care about layout and composition more than tile indexing

Reach for `TileMap` instead when:

- the content is naturally a grid
- you want chunked culling and tile layers
- tile ids and per-cell flags matter more than per-object scene structure

## Tips

- Use atlas regions freely. In application code, a subtexture still behaves like a normal texture.
- Set the pivot once if the image will rotate or scale around a meaningful anchor.
- Prefer `Image` over a more complex display type until you have a concrete reason to switch.
- Use `textureSmoothing` intentionally. Pixel-art content and soft-lit UI art often want different
  defaults.

Related chapters:

- [TileMaps And Tilesets](./tilemaps-and-tilesets.md)
- [Animation, Motion, And Timelines](./animation-motion-and-timelines.md)
