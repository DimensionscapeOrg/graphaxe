# Tests of textures, batching, uploads, tile maps and glyph pages

These tests are there to catch what a rewrite of the packing or the batching breaks. They look at what a user of the
library sees: the same pixels, no two pictures on one place, handles that stay valid, no more draws or bytes than a stated
number, and memory that is given back. Where something lies on a page isn't pinned, with one exception:
`DynamicTextureAtlasTest` has a test that equal squares land in rows, because a minimap was built on that.

How the parts under test work is in [Geometry Uploads](../geometry-uploads.md),
[Regional Texture Uploads](../regional-texture-uploads.md), [Glyph Pages](../glyph-pages.md) and
[Text Updates](../text-updates.md).

## Running them

| What | Command |
| --- | --- |
| All tests | `haxe test.hxml` |
| What needs neither a browser nor a graphics card, in a second | `haxe test-logic.hxml` |
| Only some of the runtime tests | `haxe test-runtime.hxml -D UTEST_PATTERN=TileMap` |
| Faults that are known and not mended yet; it fails while there are any | `haxe test-faults.hxml` |
| With the PC's own OpenGL driver, as a program | `haxelib run lime test tests/native/graphics hl`, or `windows` for C++ |
| The same with Vulkan | `haxelib run lime test tests/native/graphics hl -Dvulkan` |
| Every sample, compiled against this checkout | `node tests/samples.js` |
| Two checkouts compared | `node tests/bench/compare.js <old checkout> <new checkout>` |
| Mutations of a file | `haxelib run hxmutate --mutate src/gx/textures/TextureBook.hx --incremental` |

The browser tests draw with WebGL 2 and with WebGL 1, in software. The window of the native program is hidden. It needs Lime
8.4 with its native library built. With `TESTS=TileMap` in the environment it runs only tests with that in their names, and
with `-Dfaults` those in `tests/faults`. What is known to fail on Vulkan can be listed in `tests/support/VulkanKnown.hx`, which
is empty now: it is run, but only another failure makes the run fail, and one that passes again is named. The screen can't be read back with Vulkan, so
what needs that is left out, `ChangingTreeWebGlTest` among it. Natively the bytes that are sent aren't counted and a lost
graphics card isn't tried.

## How they are made

- `tests/support/GlRig.hx` is a renderer of its own with a hidden screen. `draw` gives back the picture and `last` what it
  took. In a browser `GlMeter` sits between Lime and WebGL and counts what is really sent, whatever the library says itself.
- `tests/support/HandDrawn.hx` works out what a picture should be, blend modes included, without the library.
- `tests/support/PageAudit.hx` checks the pages of a tree: every picture where its texture says it is, its edge around it,
  and nothing on top of anything else.
- `tests/support/Lot.hx` gives numbers by lot that are the same on every run. A failing test names its round.
- `tests/scenes` has six things games draw: ground, a crowd, lights at night, an interface, particles, and a walk
  through a world whose art comes and goes. `TypicalScenesWebGlTest` draws each in every way there is and compares it with the
  same scene without any tree. What each may take at most is written there: bring the numbers down when something gets better.
- `ChangingTreeWebGlTest` changes a tree of display objects by lot for many frames, also in the middle of events, and compares
  it each time with the same tree made anew: how it looks, its bounds and what is under a point. Try a change to the display
  list or the painter on that first. Its walks have colors alone, everything at once, or everything but blends, because a
  frame is only kept whole, and a container only cached, when nothing in it is out of the ordinary.
- When you write such a test, break the library on purpose once and see that it notices.

A new test goes into `tests/cases/textures` or `tests/cases/rendering`, one public class a file, and is picked up by itself.

## Filters on Vulkan

A filter is written once, for OpenGL ES 2. `VulkanFilterFragment` makes a shader for Vulkan of it when a program for Vulkan is
built, as is done for a `ShaderEffect`, and that needs `glslangValidator` or `glslc` on the building PC. The shader has to be a
constant string. The library's own are committed ready-made. After a change of one, make them again, or `VulkanProgramsTest` fails:

    haxe -cp src -cp tests -lib lime -lib emitter -D lime-opengl --run support.VulkanFilterShaders <path of glslangValidator>

## Known faults

A test for a fault that isn't mended goes into `tests/faults`, which only `test-faults.hxml` runs. When it passes, move it
to `tests/cases`. There are none now. One that shows only with Vulkan is run with `-Dvulkan -Dfaults`.

## Mutation testing

[hxmutate](https://lib.haxe.org/p/hxmutate) changes the source a little at a time and runs the tests that reach the change.
A change no test notices is one a mistake could make too. `hxmutate.json` has it set up for the runtime tests, and
`tests/mutation/prepare.js` writes the build it needs before each run.

- For events, geometry, motion, math and utilities, use `--config hxmutate-logic.json`. It runs `test-logic.hxml` on Neko
  and tries several hundred changes a minute.
- One file at a time otherwise: 10 to 20 changes a minute with 4 workers on a busy PC. `--shard 1/12` takes every twelfth.
- `--incremental` keeps the results that still hold. `--only ID` tries one change again.
- Never run it twice at once in one folder, `--list` included: the runs overwrite each other's build and then seem to notice
  nothing.
- `MUTATION_TESTS=TileMap` in the environment builds only tests with that in their names. All of them are run once before
  the first change, which takes minutes on a busy PC.
- Changes of arithmetic are on in `hxmutate.json`. In a file with much of it, such as `DynamicTextureAtlas.hx`, hxmutate can
  take an hour to find those that don't compile: take `ArithmeticOperator` out for such a file.
- `reports/survivors.txt` has what wasn't noticed. Not all of it matters: some changes make no difference anyone could see,
  such as a cache that is filled once more.

`.github/workflows/mutation-tests.yml` does the same for the files a pull request changes, in four parts, when it has the
label `mutation`, or for any file when it is started by hand.

## Comparing two checkouts

`tests/bench/compare.js` builds the scenes of `tests/scenes` once with the source of each checkout and has the two take turns,
frame by frame, so that whatever else the PC does falls on both. It says for each scene, in a `STANDARD` and in an `ADVANCED`
tree: draws, quads, pages, bytes sent, texture held, and the best, middle and worst time of the CPU for a frame, in a browser as
it is and with its CPU slowed 6 times. It also says when the two pictures differ. `--native hl` or `--native windows`
does the same with two programs. HashLink's clock counts whole milliseconds, so there look at the average. Everything is written to `bin/bench/result.json`.
Once both sides are built, a browser takes about a minute and two HashLink programs half of one. `--scenes ground,walk` is quicker.

Counts are exact. Times on a busy PC are not: compare the best and the middle, and run it again before believing 10%.
