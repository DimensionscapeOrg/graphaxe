# Install And First Project

Graphaxe is a Haxe framework that builds on Lime. That matters because the setup is pleasantly
small: you are not adopting a giant custom toolchain just to get a window on screen.

The first thing to understand is that a Graphaxe project has two roots:

- `Graphaxe.hx` describes the project, the window, runtime defaults, and the asset pipeline.
- `src/Main.hx` is your actual app root.

Once that clicks, the rest of the build flow is straightforward.

## Install

Install the library:

```bash
haxelib install graphaxe
```

Web builds need nothing more. For Windows and other native targets, also install a C++ compiler and hxcpp
(`haxelib install hxcpp`).

If you want the convenience CLI, install the optional shim:

```bash
haxelib run graphaxe setup
```

After that, both command styles work:

```bash
graphaxe build windows
```

or:

```bash
haxelib run graphaxe build windows
```

To scaffold a new project:

```bash
graphaxe create hello-graphaxe
cd hello-graphaxe
graphaxe test html5
```

If you are working inside this repo, `samples/minimal` is also a great starting reference because
it uses the same project shape the book recommends.

## Smallest Useful Project

The default root layout is:

```text
Graphaxe.hx
src/Main.hx
```

`Graphaxe.hx` exports a `public static final project:ProjectSpec`. That one value is what the CLI
resolves, validates, and turns into the generated Lime project.

The sample below is close to both the scaffolded layout and the repo's own sample projects:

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

What that file is doing:

- `.named("Main")` tells Graphaxe which class becomes the app root.
- `.source("src")` adds your source folder.
- `.identity(...)` controls the output filename and app title.
- `.packageName(...)` is the application id that android and ios need.
- `.window(...)` configures the host window.
- `.graphaxe(...)` configures the logical stage and runtime defaults.

To ship files with the app, create an `assets/` folder and add `.asset(AssetRule.copy("assets"))` before `.done()`
(import `gx.build.ProjectSpec.AssetRule`). A rule whose folder does not exist fails the build, so add it when the folder
is there.

## First Display Object

Your `Main` class is usually a `DisplayObject`, most often a `Sprite`.

The runtime creates the stage, builds your root, and adds it to the display tree for you. In other
words, you usually do not bootstrap a `Stage` manually in app code.

Here is a simple but real first scene:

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

That already shows the core Graphaxe shape:

- scene content lives in the display tree
- text and UI controls use the same tree
- interaction comes through the same event model

If you want a slightly richer starter, open `samples/minimal/src/Main.hx` in the repo. It
demonstrates text input, buttons, a checkbox, `ENTER_FRAME`, and live scene updates without adding
any asset complexity.

## Typical CLI Flow

These are the day-one commands that matter most:

```bash
graphaxe create hello-graphaxe
cd hello-graphaxe
graphaxe explain --target html5
graphaxe sync
graphaxe build windows
graphaxe test html5 -nolaunch
```

What Graphaxe does during that flow:

- discovers `Graphaxe.hx`
- generates the Lime project `.aedifex/graphaxe/project.xml`
- emits generated code under `.graphaxe/generated`
- forwards the final result to Lime

`graphaxe sync` is especially useful while you are iterating on assets or generated catalogs. It
updates generated files without forcing a full build.

## Tips

- Keep `Graphaxe.hx` boring. Treat it as project configuration, not a place for app logic.
- Put app behavior in `src/Main.hx` or other runtime classes. That keeps the build pipeline easy to
  reason about.
- Start with `ScaleMode.NO_SCALE` or `ScaleMode.SHOW_ALL` unless you already know you want a
  different stage-fitting policy. `ScaleMode.EXPAND` scales like `SHOW_ALL` but grows the stage to fill the window
  instead of leaving bars.
- Use `graphaxe explain --target ...` when a build does something surprising. It is the fastest way
  to see how the project resolved.

## Where To Go Next

After the app boots, the next useful chapters are:

- [Project Structure And DSL](../project/project-structure-and-dsl.md)
- [Runtime, Window, And Main Loop](../runtime/runtime-window-and-loop.md)
- [Display Tree](../display/display-tree.md)
