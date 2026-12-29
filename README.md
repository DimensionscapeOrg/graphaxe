# Graphaxe

Graphaxe is a standalone Haxe framework for rendering, UI, text, windows, and typed assets on top of Lime.

It keeps the fast display-list workflow people expect from a 2D framework, but adds a modern text stack, multiwindow support, a typed asset pipeline, and a Graphaxe-first CLI/build flow.

## Highlights

- Built directly on Lime, not on OpenFL.
- Classic display-list rendering with sprites, images, meshes, filters, animation, and tilemaps.
- Plain text and rich text with selection, input, clipboard, context menus, bitmap fonts, and embedded/MSDF font rendering.
- UI controls, focus management, keyboard navigation, popups, and theming.
- Multiwindow runtime with scale modes, fullscreen modes, drag/drop, and host integration.
- Typed asset generation with `Assets` and `Bundles` classes, plus manifest-backed asset roots for large data sets.
- Loose pictures cropped, kept once and packed on atlas pages by the build, with no change to the code that uses them.
- Optional OpenFL embedding via `gx.compat.openfl.GraphaxeView`.

## Requirements

- Haxe
- Lime `8.4+`
- Emitter `2.0+` (Graphaxe's events and signals are Emitter's)

Graphaxe itself depends only on Lime and Emitter:

```json
{
  "dependencies": {
    "lime": "8.4.0",
    "emitter": "2.0.0"
  }
}
```

Web builds need nothing more. Native ones go through C++, so they also need a C++ compiler (on Windows, Visual Studio
with "Desktop development with C++") and one of these:

- hxcpp `4.3.2`: `haxelib install hxcpp`
- libhxcpp, its continuation, which native builds with the [profiler](./book/rendering/telemetry-and-profiler.md) need:
  `haxelib install libhxcpp`, then `haxelib run libhxcpp setup`

## Editor Setup

The repository includes intentional [Haxe atomic compatibility shadows](./docs/compatibility/atomic-shadow.md).
They preserve GC-owned C++ storage and are covered by native lifetime/concurrency
regressions. Do not remove them as redundant standard-library copies.

If you open the Graphaxe repository itself as your workspace, select the root `build.hxml` in your Haxe editor. It gives the language server a clean library-only build rooted at `src`, which avoids false `Type not found` errors from sample-specific generated HXML files.

If you are working inside a sample app instead, open that sample folder as the workspace root or select its own generated build files.

## Install

Install the haxelib:

```bash
haxelib install graphaxe
```

To build for Windows or another native target, install hxcpp as well: see [Requirements](#requirements).

Install the optional global CLI shim:

```bash
haxelib run graphaxe setup
```

After that, you can use either form:

```bash
graphaxe build windows
```

or

```bash
haxelib run graphaxe build windows
```

## Testing

The repository includes a headless test suite based on `utest`, in two halves:

- `haxe test-tools.hxml`: the build tools, on the Haxe interpreter.
- `haxe test-runtime.hxml`: the runtime, compiled to JavaScript and run in headless Chrome or Edge by
  `tests/run-browser.js`. It needs Node 22 or later; set `CHROME_PATH` if the browser is not found.

`haxe test-logic.hxml` runs the part of the runtime tests that needs no browser (events, geometry, motion, math), on
Neko, in a second.

`haxe test.hxml` runs both, stopping after the first half if it fails. The tests need Lime 8.4.0, Emitter 2.0
and `utest`:

```bash
haxelib --always install emitter
haxelib --always install utest
```

GitHub Actions runs these and the profiler tests in [.github/workflows/unit-tests.yml](./.github/workflows/unit-tests.yml) on every push and pull request.
[.github/workflows/clean-install.yml](./.github/workflows/clean-install.yml) installs the haxelib package into an empty
setup, and builds a new project with it for the web and for Windows.

For broader smoke coverage of the docs toolchain and sample builds, run:

```powershell
powershell -ExecutionPolicy Bypass -File .\tools\run-smoke-tests.ps1
```

The smoke workflow lives in [.github/workflows/smoke-tests.yml](./.github/workflows/smoke-tests.yml).

How the tests of textures, batching and drawing work, native runs with a real graphics driver, comparing two checkouts and
mutation testing are described in [docs/testing/graphics-tests.md](./docs/testing/graphics-tests.md).

## Quick Start

The quickest start is the project generator:

```bash
graphaxe create hello-graphaxe
cd hello-graphaxe
graphaxe test html5
```

To set a project up by hand, a minimal Graphaxe project only needs:

```text
Graphaxe.hx
src/Main.hx
```

### `Graphaxe.hx`

Graphaxe looks for a root `Graphaxe.hx` file with `public static final project`.

```haxe
package;

import gx.build.Project;
import gx.build.ProjectSpec;
import gx.utils.ScaleMode;
import gx.utils.StageAlign;

class Graphaxe
{
	public static final project:ProjectSpec = Project
		.named("Main")
		.source("src")
		.identity("graphaxe-sample", "Graphaxe Sample")
		.packageName("com.example.sample")
		.window(function(window)
		{
			window.size(1280, 720);
			window.resizable();
			window.allowHighDPI();
		})
		.graphaxe(function(runtime)
		{
			runtime.size(1280, 720);
			runtime.scaleMode(ScaleMode.SHOW_ALL);
			runtime.stageAlign(StageAlign.TOP_LEFT);
		})
		.done();
}
```

To ship files with the app, create an `assets/` folder and add `.asset(AssetRule.copy("assets"))` (import
`gx.build.ProjectSpec.AssetRule`) before `.done()`. A rule whose folder does not exist fails the build. See
[Assets and Typed Accessors](#assets-and-typed-accessors).

### `src/Main.hx`

The simplest Graphaxe entry class is just a display object. If your main class extends `gx.display.DisplayObject`, Graphaxe will wrap it in its own Lime application automatically.

```haxe
package;

import gx.display.Quad;
import gx.display.Sprite;
import gx.events.Event;
import gx.text.TextField;
import gx.text.TextFormat;
import gx.ui.Button;
import gx.utils.Align;

class Main extends Sprite
{
	public function new()
	{
		super();

		var card = new Quad(320, 180, 0x294C60);
		card.x = 48;
		card.y = 48;
		addChild(card);

		var title = new TextField(280, 36, "Hello Graphaxe", new TextFormat("", 24, 0xF4FBFF, Align.LEFT, Align.CENTER));
		title.x = 72;
		title.y = 72;
		addChild(title);

		var button = new Button("Click Me");
		button.x = 48;
		button.y = 260;
		button.addEventListener(Event.TRIGGERED, function(_)
		{
			title.text = "Clicked";
		});
		addChild(button);
	}
}
```

Build it:

```bash
graphaxe build windows
graphaxe test html5
graphaxe build android -emulator
```

For Android, see [docs/android.md](docs/android.md): the application id a project needs, the emulator, and what is
proven there.

Graphaxe will:

- discover `Graphaxe.hx`
- generate the Lime project `.aedifex/graphaxe/project.xml`
- generate any typed asset sources under `.graphaxe/generated`
- call Lime with the generated project

## Samples

The repo also includes curated sample projects under [samples](./samples/README.md):

- [samples/minimal](./samples/minimal/README.md)
  Cleanest starting point with no external assets.
- [samples/atlas-pages](./samples/atlas-pages/README.md)
  One folder of pictures kept four ways by the build, with the loading time, draw calls and texture memory of each.
- [samples/canvas-fills](./samples/canvas-fills/README.md)
  Canvas gradients and rounded rectangles, to compare how each canvas backend draws them.
- [samples/showcase](./samples/showcase/README.md)
  Flagship feature tour. Its art and audio come with licences of their own, in `licenses/`.

## Book

Long-form guides live under [book](./book/README.md):

- [Getting Started](./book/getting-started/README.md)
- [Project Definition](./book/project/README.md)
- [Runtime](./book/runtime/README.md)
- [Display](./book/display/README.md)
- [Assets](./book/assets/README.md)
- [Text](./book/text/README.md)
- [UI](./book/ui/README.md)
- [Rendering](./book/rendering/README.md)
- [Media](./book/media/README.md)
- [Integrations](./book/integrations/README.md)

## Project Configuration

Graphaxe projects are described with the fluent `gx.build` DSL.

The main public types are:

- [`Project`](./src/gx/build/Project.hx)
- [`ProjectSpec`](./src/gx/build/ProjectSpec.hx)
- [`BuildCondition`](./src/gx/build/BuildCondition.hx)
- [`BuildCommand`](./src/gx/build/BuildCommand.hx)
- [`Define`](./src/gx/build/Define.hx)

The recommended convention is a root `Graphaxe.hx`, but Graphaxe will also accept a single inline entry class exposing:

```haxe
public static final project:ProjectSpec = ...
```

If multiple inline providers are found, the tool will ask you to make the project root explicit with `Graphaxe.hx`.

## CLI

Core commands:

```bash
graphaxe create [--cwd DIR] [--force] NAME
graphaxe init [--cwd DIR] [--force]
graphaxe explain [--cwd DIR] [--target TARGET]
graphaxe export-xml [--cwd DIR] [--output FILE]
graphaxe sync [--cwd DIR]
graphaxe build [--cwd DIR] TARGET [lime args]
graphaxe run [--cwd DIR] TARGET
graphaxe test [--cwd DIR] TARGET [lime args]
graphaxe profile [--cwd DIR] TARGET
graphaxe display [--cwd DIR] TARGET [lime args]
graphaxe clean [--cwd DIR] TARGET
graphaxe update [--cwd DIR] TARGET
graphaxe setup [status|remove|vulkan]
graphaxe provision-texture-tools [--force]
graphaxe provision-font-tools [--force]
graphaxe provision-shader-tools [--force]
graphaxe rebuild tools
graphaxe help
graphaxe --version
```

`graphaxe run` starts what you built last, on `windows` and `html5`. The `provision` commands download the encoders and
compilers that packed textures, MSDF fonts and Vulkan shaders need.

Useful patterns:

```bash
graphaxe create hello-graphaxe
graphaxe explain --target html5
graphaxe sync
graphaxe build windows -debug
graphaxe test html5 -nolaunch
graphaxe build html5 --profiler
graphaxe profile html5
```

`graphaxe sync` is especially useful when you want generated typed assets and processed texture/font companions without doing a full build.

Add `--texture-jobs N`, or set `GRAPHAXE_TEXTURE_JOBS=N`, to encode texture variants in parallel.

Profiler mode needs `haxelib install crossbyte`:

- add `--profiler` (or `-profiler`) to `graphaxe build` or `graphaxe test` to compile with `-D telemetry`. `test` also
  starts the profiler companion and opens its viewer
- add `--profiler-cpu` instead to sample CPU stacks as well. It needs a target built with hxcpp, so html5 is refused, and
  the app runs slower
- use `graphaxe profile TARGET` to start only the companion, for an app you launch yourself
- a project that already defines `telemetry`, in `Graphaxe.hx` or with `-D telemetry`, is treated as profiler-enabled
- the app connects by itself: native targets to `tcp://127.0.0.1:17455`, html5 to `ws://127.0.0.1:17456/profiler`
- the companion records to `bin/telemetry/<target>/trace/live.ndjson`, where `<target>` is `macos` for `mac`

## Assets and Typed Accessors

Graphaxe can generate typed asset accessors instead of forcing you to look everything up by string path.

Example project config:

```haxe
.asset(AssetRule.texture("assets/textures"))
.asset(AssetRule.copy("assets/data"))
.assetCatalog(function(catalog)
{
	catalog.packageName("sample.assets");
	catalog.bundle("startup", ["textures/**", "data/ui/**"]);
})
```

After `graphaxe sync` or any build, Graphaxe generates:

- `sample.assets.Assets`
- `sample.assets.Bundles`
- `sample.assets.AssetCatalogGenerated`

Then you can use them from code:

```haxe
import sample.assets.Assets;
import sample.assets.Bundles;

runtime.assets.prepare(Bundles.startup, null, function()
{
	var texture = runtime.assets.get(Assets.textures.logo);
});
```

Graphaxe generates typed refs for:

- textures, atlases and the sub-textures in them
- sounds
- raw files: text, JSON, XML and bytes
- bitmap fonts
- embedded fonts
- particle effects
- JSON, XML, text and bytes files turned into your own types by a decoder
- manifest-backed asset roots for large copied/embed data trees

For large dynamic corpora, use a manifest-backed root instead of generating one typed entry per
file:

```haxe
.asset(AssetRule.copy("exports/ff7-fields", "ff7-fields").manifest())
```

That still uses the same Graphaxe build/runtime asset system. The difference is that Graphaxe stages
the directory, generates one typed root ref, and writes a compact runtime manifest under that root
instead of compiling tens of thousands of leaf refs into the native catalog.

## Text and UI

Graphaxe ships with two main text fields:

- `gx.text.TextField`
  for plain or single-format text, bitmap fonts, and the lightweight path
- `gx.text.RichTextField`
  for rich text, HTML-style content, selection, input, clipboard, and context menus

UI controls live under `gx.ui` and are built on the same runtime and focus system as the rest of the framework.

Notable areas:

- `gx.ui.Button`
- `gx.ui.List`
- `gx.ui.DropDown`
- `gx.ui.TabBar`
- `gx.ui.Theme`
- `gx.ui.VirtualDPad`, `gx.ui.VirtualButton` and `gx.ui.VirtualStick`: on-screen game controls for phones. Each
  follows the touches that began on it, by id, until they lift, so a D-pad and an attack button work at once; the
  mouse's left button drives them too. They dispatch `Event.CHANGE`; Graphaxe Engine's `InputManager` connects them
  to game actions.

## Windows and Runtime

Most projects can stay at the high level and just return a root display object from their entry class.

If you need more control, Graphaxe also exposes:

- [`gx.runtime.GraphaxeRuntime`](./src/gx/runtime/GraphaxeRuntime.hx)
- [`gx.runtime.Window`](./src/gx/runtime/Window.hx)
- [`gx.GraphaxeConfig`](./src/gx/GraphaxeConfig.hx)

That lower-level API is where you manage:

- custom hosting
- manual render/update ownership
- multiwindow scenarios
- fullscreen and scale mode policy
- direct viewport and input bridging

## OpenFL Embedding

Graphaxe is not built on OpenFL, but it can be embedded inside an existing OpenFL project.

Use:

- [`gx.compat.openfl.GraphaxeView`](./src/gx/compat/openfl/GraphaxeView.hx)

Example:

```haxe
var view = new gx.compat.openfl.GraphaxeView(function()
{
	return new Main();
});

addChild(view);
```

If you are embedding Graphaxe into an existing Lime or OpenFL project manually, add the haxelib as usual:

```xml
<haxelib name="graphaxe" />
```

## Entry Shapes

Graphaxe supports two main application entry shapes:

1. A class extending `gx.display.DisplayObject`
   This is the easiest path for a pure Graphaxe app.

2. A class extending `lime.app.Application`
   Use this when you need direct ownership of the Lime app lifecycle. Leave `.graphaxe(...)` out of the project for this
   shape: with that block, Graphaxe wraps your class, and only a display object can be wrapped.

If Graphaxe creates your app from a display object, it wraps it in an internal `GraphaxeApplication` automatically.

## Generated Output

Graphaxe owns a few generated paths in your project:

- `.aedifex/graphaxe/project.xml`: the Lime project
- `.graphaxe/generated`: generated sources
- `.graphaxe/cache`: encoded textures and fonts, kept between builds
- `graphaxe-build`: textures, fonts, manifests and asset packs as they are staged for a build

These are tool outputs, not hand-edited source files.

## License

Graphaxe is licensed under the Mozilla Public License 2.0. See [LICENSE](./LICENSE). Some parts come from Starling, OpenFL
and others, under licences of their own: see [THIRD-PARTY-NOTICES.md](./THIRD-PARTY-NOTICES.md).
