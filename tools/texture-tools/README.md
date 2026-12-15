# Texture Tools

The encoders that `AssetRule.texture(..., AssetTextureMode.PACKED, ...)` runs are kept here. They are not part of this
repository; `graphaxe provision-texture-tools` downloads the release for your system, and `--force` downloads it again.
`upstream-tools.json` lists where each comes from.

| Tool | Makes | Where it goes |
| --- | --- | --- |
| [astcenc](https://github.com/ARM-software/astc-encoder) | ASTC, for android, ios and html5 | `astcenc/bin/` |
| [Compressonator](https://github.com/GPUOpen-Tools/compressonator) | BC7, for windows, mac and linux | `compressonator/bin/` |
| [KTX-Software](https://github.com/KhronosGroup/KTX-Software) | RGBA8 KTX2, where a rule asks for it | `ktx-software/bin/`, which you fill yourself |

Compressonator has no release for macOS. A tool that is missing gives a warning, and the build ships the raw files.

A build looks for each in this order:

1. the environment variables `GRAPHAXE_ASTCENC`, `GRAPHAXE_COMPRESSONATOR` and `GRAPHAXE_KTX`
2. the folders above
3. the `PATH`

It stages what it made under `graphaxe-build/texture-build`, with a `graphaxe-textures.json` in each root that says which
variants there are, and keeps encoded files in `.graphaxe/cache`. `--texture-jobs N`, or `GRAPHAXE_TEXTURE_JOBS=N`,
encodes that many files at once; the default is 1.

[Assets And Typed Accessors](../../book/project/assets-and-typed-accessors.md) describes the settings. If you ship one of
these tools with something of yours, ship its licence too.
