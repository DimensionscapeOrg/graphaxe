# Graphaxe Samples

This repo ships a small curated sample set instead of a sprawling demo graveyard.

## Included Samples

- [`minimal`](./minimal/README.md)
  Smallest clean starting point. No external assets, just display objects, text, input, and UI.
- [`atlas-pages`](./atlas-pages/README.md)
  A crowd of creatures from one folder of pictures, which the build keeps four ways. It measures loading, draw calls and
  texture memory for each.
- [`showcase`](./showcase/README.md)
  Flagship feature tour with typed assets, tilemaps, animation, rich text, particles, audio, clipboard, and native multiwindow support.

## Build From a Sample Folder

If you installed the global CLI with `haxelib run graphaxe setup`, open the sample folder you want and run:

```bash
cd samples/minimal
graphaxe build html5

cd ../showcase
graphaxe build windows
```

If you want to build directly from the repo root without the global shim:

```bash
haxe -cp src --run gx.tools.Run build --cwd samples/minimal html5
haxe -cp src --run gx.tools.Run build --cwd samples/showcase windows
```

## Notes

- `showcase` includes curated CC0 art and audio from Kenney. The source license texts are kept in that sample folder.
- Sample build output is intentionally ignored; the sample folders are meant to stay source-first.
