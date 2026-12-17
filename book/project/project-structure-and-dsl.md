# Project Structure And DSL

Graphaxe project configuration is built around two public types:

- `gx.build.Project`
- `gx.build.ProjectSpec`

`Project` is the fluent builder you write by hand. `ProjectSpec` is the resolved data shape the
tooling consumes.

That split is worth knowing because it explains why the DSL feels expressive in app code while the
toolchain still has a clean, stable structure to validate and export.

## Root Convention

The clearest project shape is still a root `Graphaxe.hx` file with:

```haxe
public static final project:ProjectSpec = ...
```

Graphaxe can resolve inline providers too, but the explicit root file is the convention that keeps
projects easy to scan. When a new teammate opens the repo, they should be able to answer "how does
this build?" in one file.

## What The Builder Controls

The fluent `Project` builder covers the parts of a project that change together in day-to-day work:

- app identity and output settings
- window defaults
- Graphaxe runtime defaults
- source roots and libraries
- defines and raw Haxe flags
- asset rules and typed asset catalogs
- native libraries
- build hooks
- target-specific overrides
- raw Lime XML when you really need an escape hatch

The builder methods you will use most often are:

- `main(...)` or `mainClass(...)`
- `identity(...)`
- `window(...)`
- `graphaxe(...)`
- `source(...)`
- `asset(...)`
- `assetCatalog(...)`
- `define(...)`
- `when(...)`
- `done()`

You do not need every method on day one. Most projects start with a dozen lines and grow only when
the build has a real new responsibility.

## App, Window, And Runtime Defaults

The easiest way to stay sane in `Graphaxe.hx` is to separate these three ideas:

- app settings describe the built application
- window settings describe the host shell
- runtime settings describe the Graphaxe stage and renderer

Use app settings for things like:

- main class
- output path
- executable or bundle name
- title
- version
- application id and icons

Use window settings for things like:

- native window width and height
- resizable, fullscreen, borderless
- high-DPI support
- back-buffer antialiasing request
- which ways up a phone or tablet may show the app

Use runtime settings for things like:

- logical stage size
- stage fitting (`scaleMode`, `stageAlign`)
- clear color
- graphics profile policy
- Graphaxe main-loop settings

That distinction is visible in the sample projects. For example, `samples/showcase/Graphaxe.hx`
sets a large native window, requests `GraphicsProfile.STANDARD`, and enables
`FrameMetricsMode.FULL` because the demo is intentionally renderer-heavy.

### Application Id, Icons And Orientation

`packageName(...)` is the application id, such as `com.example.sample`. Android and ios need one, written with dots.

`icon(path)` sets the app's icon. `iconSize(path, size)` gives one size a picture of its own, since a large picture brought
down to 16 or 24 pixels blurs:

```haxe
.icon("art/icon.png")
.iconSize("art/icon-16.png", 16)
```

`window.orientation(...)` takes `WindowOrientation.AUTO` (the device's own default), `ALL`, `LANDSCAPE` or `PORTRAIT`.
Desktop and browser builds take no notice of it.

## A Real Example

Here is a trimmed version of the showcase project definition:

```haxe
Project
	.named("Main")
	.source("src")
	.identity("graphaxe-showcase", "Graphaxe Showcase")
	.version("2.0.0")
	.window(function(window)
	{
		window.size(1600, 960);
		window.resizable();
		window.allowHighDPI();
		window.background(0x050C16);
	})
	.graphaxe(function(runtime)
	{
		runtime.size(1600, 960);
		runtime.scaleMode(ScaleMode.NO_SCALE);
		runtime.stageAlign(StageAlign.TOP_LEFT);
		runtime.graphicsProfile(GraphicsProfile.STANDARD);
		runtime.mainLoop(function(loop)
		{
			loop.mode(MainLoopMode.PRESENTATION_DRIVEN);
			loop.profile(MainLoopProfile.BALANCED);
			loop.targetFrameRate(60.0);
			loop.vsyncMode(VSyncMode.AUTO);
			loop.frameMetricsMode(FrameMetricsMode.FULL);
		});
	})
	.done();
```

That is a good example of Graphaxe at its best: the project file reads like intent, not like a
pile of low-level export details.

## Conditions And Target Rules

Target-specific overrides use `when(condition, configure)`.

The condition model is `gx.build.BuildCondition`, and the public constructors are intentionally
small:

- `BuildCondition.when(token)`
- `BuildCondition.whenAll(tokens)`
- `BuildCondition.unless(token)`
- `BuildCondition.unlessAny(tokens)`
- `BuildCondition.both(ifTokens, unlessTokens)`

Use target rules when a setting truly belongs to one platform or build flavor. Good examples:

- desktop-only native libraries
- `multiwindow` on native builds but not HTML5
- telemetry or advanced stats on profiling builds

Inside `when(...)` you can add libraries, defines, flags, assets, native libraries, hooks and raw XML. Window and runtime
settings are the same for every target.

Keep the common path outside target rules when possible. You want the default project definition to
read cleanly before anyone has to think about conditionals.

## Build Tokens

The built-in tokens are:

- `windows`, `mac`, `linux`
- `html5`, `web`
- `ios`, `android`
- `hl`, `cpp`, `neko`, `flash`, `air`
- `debug`
- `openfl`
- `multiwindow`
- `advanced_stats`
- `telemetry`
- `texture_compression`

`desktop`, `mobile`, `native`, `release` and `final` are active by themselves where they apply. Name them with
`BuildToken.custom("desktop")`.

`BuildToken.custom(name)` also names your project's own switches.

One practical detail from the resolver: define activation is name-based. That means defines can
carry values for export, but token matching still happens on the define names themselves.

## Defines

Defines are first-class in Graphaxe. Instead of throwing raw strings around, you build a `Define`
value and let the resolver export it.

Useful helpers include:

- `Define.advancedStats()`
- `Define.telemetry()`
- `Define.textureCompression()`
- `Define.multiwindow()`
- `Define.openfl(version)`
- `Define.custom(name, ?value, ?condition)`

`Define.telemetry()` is worth thinking of as a real profiling build flavor. It enables Graphaxe's
telemetry architecture, not just one extra counter. For the runtime/profiler side of that system,
read [Telemetry And Profiler](../rendering/telemetry-and-profiler.md).

This is especially nice in bigger projects because the build intent stays readable:

```haxe
.define(Define.advancedStats())
.define(Define.textureCompression())
.define(Define.multiwindow(BuildCondition.unless(BuildToken.HTML5)))
```

## Libraries

Add a haxelib with `library(...)`:

```haxe
import gx.build.ProjectSpec.LibrarySpec;

.library(LibrarySpec.haxelib("graphaxe-engine"))
```

It also takes a path to use in place of the installed one, a version, and a condition. If your project has a `haxelib.json`,
its dependencies are added as libraries by themselves.

## Haxe Flags, Hooks, And Raw XML

Graphaxe does not try to hide every low-level build escape hatch. It just keeps them out of the
way until you need them.

Use:

- `flag(...)` or `haxeflag(...)` for raw compiler flags
- `hook(...)` for `PREBUILD` or `POSTBUILD` commands
- `rawXml(...)` when you need a Lime XML feature the DSL does not have

A hook is a command, its arguments, and optionally a working directory and a condition:

```haxe
.hook(BuildCommand.prebuild("node", ["tools/levels.js"]))
.hook(BuildCommand.postbuild("node", ["tools/pack.js"], "tools", BuildCondition.when(BuildToken.HTML5)))
```

Hooks run with the environment of the build. Setting a hook's `environment` stops the build with an error.

`rawXml(...)` should stay rare. If you find yourself adding a lot of raw XML, it usually means the
project wants a clearer DSL-level concept.

## Tips

- Keep `Graphaxe.hx` declarative. If you need conditionals, keep them short and obvious.
- Put asset rules close together and keep app/window/runtime settings in separate blocks.
- Use `identity(...)` early. It prevents lots of avoidable output-name churn.
- Use `when(...)` for target differences, not as a general-purpose scripting language.
- Reach for `rawXml(...)` only when the cleaner options are genuinely exhausted.

## Example

```haxe
import gx.build.BuildCondition;
import gx.build.BuildCondition.BuildToken;
import gx.build.Define;
import gx.build.Project;
import gx.build.ProjectSpec;

class Graphaxe
{
	public static final project:ProjectSpec = Project.named("sample.Main")
		.source("src")
		.identity("sample", "Sample App")
		.packageName("com.example.sample")
		.define(Define.multiwindow())
		.when(BuildCondition.when(BuildToken.WINDOWS), function(target)
		{
			target.define(Define.advancedStats());
		})
		.done();
}
```

That is a good "real project" pattern: keep the base path simple, then add small target-specific
adjustments where they belong.
