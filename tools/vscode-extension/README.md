# Graphaxe for VS Code

Graphaxe adds a thin, workspace-aware layer on top of the existing Haxe and
Lime tooling in VS Code.

## What it does

- build the current Graphaxe target
- run or debug the current Lime target
- sync generated sources
- explain the resolved project
- export or open generated XML
- ship Haxe snippets for common Graphaxe workflows

## Commands

- `Graphaxe: Resolve Current Lime Target`
- `Graphaxe: Run Current Lime Target`
- `Graphaxe: Debug Current Lime Target`
- `Graphaxe: Build Current Lime Target`
- `Graphaxe: Sync Generated Sources`
- `Graphaxe: Explain Project`
- `Graphaxe: Export Generated XML`
- `Graphaxe: Build Project`
- `Graphaxe: Open Generated XML`

## How it resolves the tool

When `src/gx/tools/Run.hx` exists in the current workspace, the extension
prefers running the workspace checkout directly. That makes it convenient when
you are developing Graphaxe itself.

Otherwise it falls back to the installed CLI:

```bash
haxelib run graphaxe
```

If you want a global `graphaxe` command outside VS Code, run:

```bash
haxelib run graphaxe setup
```

## Requirements

- VS Code 1.85 or newer
- `nadako.vshaxe`
- `openfl.lime-vscode-extension`
- a Graphaxe project containing `Graphaxe.hx` or `project.xml`

The dependency extensions are declared in the manifest, so VS Code will prompt
to install them automatically.

## Workspace defaults

The Graphaxe repo itself also includes `.vscode` defaults so `Ctrl+Shift+B` and
the default launch configurations go through the Graphaxe build flow instead of
calling `lime build project.xml` directly.

## Workspace Contract

Generated Graphaxe workspaces should default to Graphaxe-driven run/debug, not
raw Lime launch.

- `launch.json` should expose Graphaxe-first launch configs such as:
  - `Graphaxe: Test Windows`
  - `Graphaxe: Test HTML5`
- those launch configs should call `graphaxe test ...`, so telemetry-enabled
  projects automatically get profiler startup behavior
- an optional legacy `type: "lime"` config may remain for extension debugging or
  parity checks
- `lime.projectFile` should point at `project.xml`, a placeholder that only tells
  the Lime extension there is a project; the project itself is `Graphaxe.hx`
- the Lime project that Graphaxe makes from it on each build is
  `.aedifex/graphaxe/project.xml`
- Graphaxe-specific tasks remain maintenance helpers like `sync` and
  `export-xml`

This keeps the normal user path on Graphaxe itself, which is where build,
telemetry, and profiler orchestration actually live.

## Support

- Issues: <https://github.com/DimensionscapeOrg/graphaxe/issues>
- Source: <https://github.com/DimensionscapeOrg/graphaxe>
