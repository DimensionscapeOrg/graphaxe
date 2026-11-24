# Graphaxe Atlas Pages

`atlas-pages` shows what the build can do with a folder of small pictures, and what each way costs.

`art` has two dozen creatures, each a folder of sixteen pictures: four steps of a walk in four directions. As in most
games' art, each picture is mostly empty, steps repeat, and walking right is walking left mirrored. The same folder is in
the project four times ([`Graphaxe.hx`](./Graphaxe.hx)):

| | Rule | What ships |
| --- | --- | --- |
| Loose files | `AssetRule.copy("art", "loose")` | every picture |
| Compacted files | `.compacted()` | pictures cropped, with one of those that are the same or mirror images |
| Pages | `.atlased()` | those, packed on one page |
| A sheet a folder | `.atlased({perFolder: true})` | those, packed on a page for each creature |

The sample draws a crowd of 900 from each, sorted by depth so that neighbours are rarely the same creature. It draws the
sheets a second time packed together in a managed `TextureTree`, as a game would whose creatures come and go.

It measures each way in turn, three times over, then shows whichever you pick. The table gives the files loaded, the time
the first load took and a later one, the draw calls, and the texture memory. Only the first way measured starts from
nothing. To start with another, name it: `index.html?sheets` on the web, or `sheets` after the program's name. The names
are `loose`, `compacted`, `pages`, `sheets` and `tree`.

## Build

```bash
graphaxe build html5
graphaxe build windows
```

## Files

- [`Graphaxe.hx`](./Graphaxe.hx)
  The four asset rules.
- [`src/Crowd.hx`](./src/Crowd.hx)
  The crowd. The code is the same for every way, since a picture's name never changes.
- [`src/Main.hx`](./src/Main.hx)
  Loading, measuring and the table.
- [`tools/MakeArt.hx`](./tools/MakeArt.hx)
  Draws the creatures.
