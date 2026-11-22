# Graphaxe Minimal

`minimal` is the clean onboarding sample.

It intentionally avoids external assets so you can focus on the framework shape:

- display list setup
- `TextField` labels and editable input
- themed UI buttons and checkboxes
- pointer events
- simple per-frame animation

## Build

From this sample folder:

```bash
graphaxe build html5
graphaxe build windows
graphaxe build android -emulator
```

Without the global CLI:

```bash
haxe -cp ..\\..\\src --run gx.tools.Run build --cwd . html5
haxe -cp ..\\..\\src --run gx.tools.Run build --cwd . windows
```

## Files

- [`Graphaxe.hx`](./Graphaxe.hx)
  Minimal project definition.
- [`src/Main.hx`](./src/Main.hx)
  A single scene showing the basic Graphaxe runtime and UI flow.
