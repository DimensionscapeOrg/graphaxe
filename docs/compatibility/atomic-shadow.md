# Haxe atomic compatibility shadows

Keep `src/haxe/atomic/AtomicInt.hx` and `AtomicBool.hx` on Graphaxe's normal
library classpath. These are intentional standard-library shadows, not unused
copies. Consumers keep using `haxe.atomic.*`; no application adapter or separate
atomic API is necessary. The machine-wide Haxe installation is not modified.

## Reason

The Haxe 4.3.7 C++ implementation creates `cpp.Pointer.ofArray([value])` and
retains a raw pointer rather than an owning managed reference. Our native
regression holds atomic values in heap-owned objects, creates allocation
pressure, then performs major collection and compaction. Against the installed
standard library, an integer changed from its expected value without any write:
`GC integer 7/0: expected 305397767, got 807431777`.

Graphaxe's shadow restores the managed `Data` backing from the preserved
`graphaxe rc2` tree. The owning object is traced and visited by hxcpp; operations
address its integer field at each call. Atomic operations still use hxcpp's
native atomic primitives, not ordinary unsynchronized reads or writes.

The same ownership approach exists in upstream Haxe's
[development C++ implementation](https://github.com/HaxeFoundation/haxe/blob/development/std/cpp/_std/haxe/atomic/AtomicInt.hx),
unlike the
[4.3.7 implementation](https://github.com/HaxeFoundation/haxe/blob/4.3.7/std/cpp/_std/haxe/atomic/AtomicInt.hx).
The exact backing lifetime matters; availability of the type alone does not
demonstrate safe lifetime behavior.

## Compatibility boundaries

- Public operation signatures and return semantics remain unchanged: arithmetic,
  bitwise operations, exchange, and compare-exchange return the original value;
  `store` returns the new value.
- `AtomicBool` wraps `AtomicInt`; copies share storage, independently constructed
  values do not. It does not impose Haxe's standard `@:coreApi` backing constraint.
- JavaScript continues using `Atomics` and `SharedArrayBuffer`, with their existing
  host availability requirements. There is no non-atomic browser fallback.
- HashLink retains its native atomic array implementation and HL 1.13 minimum.
- Java/JVM and C# retain their standard target-specific operation implementations.
  Unlike the old RC2 copy, they do not fall through to declaration-only methods.
- Scriptable C++ exposes non-inlined methods; CPPIA preserves the extern contract.
  Rebuild scriptable hosts and their consumers together when adopting the shadow;
  a host built with pointer-backed standard atomics is not an interchangeable host.
- Unsupported targets still reject atomic use. This does not add atomics to Eval,
  Neko, or other unsupported Haxe 4.3.7 targets.

Do not remove these files merely because a newer standard library supplies the
same names. First run the lifetime and concurrency regression against that
specific compiler/runtime combination, including scriptable builds where used.

## Regression

From the Graphaxe repository root:

```powershell
haxe tests/native/atomics/build.hxml
Push-Location .tmp/atomic-shadow
haxelib run hxcpp Build.xml -DHXCPP_M64 -Drelease
.\Main.exe
Pop-Location
```

`AtomicResolution.check()` verifies that both types resolve to Graphaxe's source,
not the installed standard library. Native checks include operation return values,
aliasing and independent instances, signed bounds/wraparound, 2,048 heap-owned
integer/boolean pairs across four collection/compaction cycles, 200,000 concurrent
increments, and a single-winner boolean compare-exchange.

Consumer builds can add the regression's macro classpath and pass the absolute
Graphaxe source directory to `AtomicResolution.check(sourceRoot)`. Its default
`src` remains appropriate when running the regression from this library's root.

To reproduce the installed-standard-library baseline, omit `-cp src` and the
resolution macro and use a separate generated output directory:

```powershell
haxe -cp tests/native/atomics -main Main -cpp .tmp/atomic-stdlib -D HXCPP_M64 -D no-compilation
```

Compile and run that output with hxcpp as above. Never share generated object
directories between standard, shadow, and scriptable builds.

Other checks, also from the repository root:

```powershell
haxe -cp src -cp tests/native/atomics -main Main --macro AtomicResolution.check() -js .tmp/atomic-shadow.js
node .tmp/atomic-shadow.js
haxe -cp src -cp tests/native/atomics -main Main --macro AtomicResolution.check() --jvm .tmp/atomic-shadow-jvm.jar
java -jar .tmp/atomic-shadow-jvm.jar
haxe -cp src -cp tests/native/atomics -main Main --macro AtomicResolution.check() -hl .tmp/atomic-shadow.hl -D hl-ver=1.13.0
haxe -cp src -cp tests/native/atomics -main Main --macro AtomicResolution.check() --cppia .tmp/atomic-shadow.cppia
```

For scriptable C++, repeat the native generation in a separate output directory
with `-D scriptable`, then link and run it. Generating CPPIA alone does not prove
execution in a compatible host.

## What was checked

- The native garbage collection test fails with Haxe 4.3.7's own classes and passes with these, in plain and in
  scriptable C++.
- Node and the JVM pass the tests of the operations and of two references to one value. They don't test several
  threads there.
- HashLink bytecode and CPPIA are generated, but were not run.
