# Optimised Release Builds

A native release build can be optimised further by the C++ compiler and linker, through two libhxcpp
defines:

- `HXCPP_OPTIMIZE_LINK` optimises across files when linking: link-time code generation with MSVC
  (`-GL` and `-LTCG`), `-flto` with GCC and Clang. It needs nothing else, only a longer build.
- `HXCPP_PGO` builds the program from a record of what it did: build it instrumented, run it on the
  work it is for, then build it again from the counts those runs left. It turns on
  `HXCPP_OPTIMIZE_LINK` itself. With MSVC, code the training reached is compiled for speed and code
  it never reached for size, so train on everything that matters.

Both are ignored by debug builds. libhxcpp's `docs/ProfileGuidedOptimisation.md` has the details for
each compiler.

## Link-Time Optimisation

Add the define to the release build:

```sh
haxelib run graphaxe build --cwd . windows -DHXCPP_OPTIMIZE_LINK
```

The objects go in a folder of their own (`obj/msvc...-opt-...`), so switching back and forth does
not rebuild everything.

## Profile-Guided Optimisation On Windows

Three steps, with the same project and the same defines each time apart from `HXCPP_PGO`:

```sh
haxelib run graphaxe build --cwd . windows -DHXCPP_PGO=generate
bin/windows/bin/<YourApp>.exe
haxelib run graphaxe build --cwd . windows -DHXCPP_PGO=use
```

1. **Instrumented build.** The program runs slower and needs MSVC's profiling runtime,
   `pgort140.dll`, which the build puts beside it.
2. **Training.** Run the program and use it as players will: every screen, effect and mode that
   should be fast. It writes its counts when it quits normally, by closing its window or calling
   `Sys.exit`, as `ApplicationMain!1.pgc`, `ApplicationMain!2.pgc` and so on beside the program;
   several runs add up. A process that is killed or crashes writes none.
3. **Optimised build.** The build gathers the counts from beside the program into `obj/pgo`, links
   with them, and removes `pgort140.dll`, which the optimised program does not need. MSVC reports how
   much of the program the profile covered, for example
   `79882 of 79909 functions (100.0%) were optimized using profile data`.

After changing the code, build instrumented and train again: the counts belong to the program that
wrote them, and an instrumented build clears the old ones.

This needs a libhxcpp whose build tool has `HXCPP_PGO` (rebuild it with `haxe compile.hxml` in
`tools/hxcpp` of a development checkout) and a Lime whose Windows build handles the counts (Lime
8.4.0, or `lime rebuild tools` in a development checkout). With an older Lime, copy `pgort140.dll`
from `bin/windows/obj` beside the program yourself, and move the `.pgc` files into `bin/windows/obj`
before the optimised build.

## Example: A Game's Distribution Build

Say a game's distribution build is `-Ddist`; the same build, profile-guided:

```sh
haxelib run graphaxe build --cwd . windows -Ddist -DHXCPP_PGO=generate
bin/windows/bin/MyGame.exe
haxelib run graphaxe build --cwd . windows -Ddist -DHXCPP_PGO=use
```

Train with the game's own content cooked, and play through the title, the menus and
every kind of level (including those with shaders and filters, such as rain), the
pause menu and the results screen, then quit from the game. Several shorter runs work as well as one
long one. Leave out development defines such as `-Dagent` and `--profiler-cpu` from all three steps,
as from any build you ship.
