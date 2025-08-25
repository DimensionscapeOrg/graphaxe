# Graphaxe Showcase

`showcase` is the flagship Graphaxe sample. It is designed to sell the framework in one scene without turning into a giant unstructured lab.

## What It Demonstrates

- typed asset generation with `Assets` and `Bundles`
- atlas-backed tilemaps and animated tiles
- animated display objects and shared frame data
- `RichTextField` selection, copy, context menu, and editable `TextField`
- UI controls such as `Button`, `CheckBox`, `List`, `DropDown`, and `TabBar`
- audio playback and particle bursts
- runtime stats, clipboard access, and native secondary windows
- fullscreen, borderless, and scale mode inspection in a companion window

## Build

From this sample folder:

```bash
graphaxe build html5
graphaxe build windows
```

`graphaxe build` regenerates `graphaxe-build/`, `.graphaxe/cache/`, and `bin/` as needed.

In VS Code, use the `Graphaxe` launch configuration and switch targets from the Lime status bar picker.

Or from the repo root:

```bash
graphaxe build --cwd samples/showcase html5
graphaxe build --cwd samples/showcase windows
```

Without the global CLI:

```bash
haxe -cp ..\\..\\src --run gx.tools.Run build --cwd . html5
haxe -cp ..\\..\\src --run gx.tools.Run build --cwd . windows
```

To refresh the committed Fleet Conduit art from the upstream source packs, run the importer with explicit source paths:

```bash
python tools/import_space_scene_assets.py \
  --extension-root <path-to-space-shooter-extension> \
  --remastered-root <path-to-kenney-space-shooter-remastered> \
  --planets-root <path-to-kenney-planets> \
  --backdrop <path-to-space-backdrop.png>
```

## Sample Layout

- [`Graphaxe.hx`](./Graphaxe.hx)
  Sample project definition, asset rules, and bundle generation.
- [`tools/import_space_scene_assets.py`](./tools/import_space_scene_assets.py)
  Optional helper for reimporting the Fleet Conduit source art from upstream packs.
- [`src/Main.hx`](./src/Main.hx)
  Main showcase scene.
- [`src/showcase/NativeRelayWindowRoot.hx`](./src/showcase/NativeRelayWindowRoot.hx)
  Secondary native window used by the native relay sample.
- [`shell`](./shell), [`swarm`](./swarm), [`world`](./world), [`fx`](./fx), [`ui`](./ui)
  Live source textures that feed the generated showcase bundles.
- [`sound`](./sound), [`media`](./media), [`baseline_raw`](./baseline_raw)
  Direct-copy audio, video, and raw comparison assets used by the demos.

## Asset Credits

This sample uses CC0 assets from Kenney plus a CC0 backdrop from OpenGameArt.

- platformer art: [`ASSET_LICENSE_platformer.txt`](./ASSET_LICENSE_platformer.txt)
- pixel UI: [`ASSET_LICENSE_pixel_ui.txt`](./ASSET_LICENSE_pixel_ui.txt)
- interface sounds: [`ASSET_LICENSE_interface_sounds.txt`](./ASSET_LICENSE_interface_sounds.txt)
- Fleet Conduit space-scene sources: [`licenses/generated_assets_cc0.txt`](./licenses/generated_assets_cc0.txt)
- Kenney Planets: [`licenses/kenney_planets_cc0.txt`](./licenses/kenney_planets_cc0.txt)
- Kenney Space Shooter Remastered: [`licenses/kenney_space_shooter_remastered_cc0.txt`](./licenses/kenney_space_shooter_remastered_cc0.txt)
- Kenney Space Shooter Extension: [`licenses/kenney_space_shooter_extension_cc0.txt`](./licenses/kenney_space_shooter_extension_cc0.txt)
- Space Backdrop: [`licenses/space_backdrop_cc0.txt`](./licenses/space_backdrop_cc0.txt)
- Sintel trailer: [`licenses/sintel_cc_by_3.txt`](./licenses/sintel_cc_by_3.txt)
- audio track: [`licenses/hero_immortal_cc_by_sa_3.txt`](./licenses/hero_immortal_cc_by_sa_3.txt)

## Native Note

The secondary window console only opens on native builds with multiwindow enabled. On HTML5, the runtime pane still demonstrates clipboard and runtime inspection, but the companion window action is disabled.
