# Texture Tools Workspace

This directory is the Graphaxe workspace for external texture encoders and packers that will sit behind the future packed-texture pipeline.

The important boundary is:

- Graphaxe owns the project config, asset rules, package metadata, build orchestration, and runtime loading.
- External tools do the actual texture encoding work.

We are deliberately not inventing our own GPU compression formats.

## Current Status

This workspace is now the live vendored landing zone for the packed-texture encoder toolchain.

The current build flow:

- `AssetRule.texture(..., AssetTextureMode.PACKED, ...)`
- `haxelib run graphaxe provision-texture-tools`
- staged output under `graphaxe-build/texture-build`
- per-root `graphaxe-textures.json` manifests
- generated XML/build output uses those staged roots
- runtime texture loads prefer supported packed variants from those manifests and fall back to raw automatically

Packed variant encoding can also fan out across several worker threads now:

- add `--texture-jobs N` to `graphaxe sync`, `graphaxe build`, `graphaxe test`, `graphaxe display`, `graphaxe export-xml`, or `graphaxe update`
- or set `GRAPHAXE_TEXTURE_JOBS=N`
- default remains `1` so existing builds stay predictable unless you opt in

The encoder pass is now live too:
- desktop targets request `BC7` payloads
- mobile targets request `ASTC` payloads
- missing tools degrade to warnings while raw staged files remain available

Current tool discovery order:

1. `GRAPHAXE_ASTCENC` / `GRAPHAXE_COMPRESSONATOR`
2. vendored paths under `tools/texture-tools/...`
3. `PATH` lookup

That means the normal project flow can stay local to the repo:

1. run `haxelib run graphaxe provision-texture-tools`
2. build with `haxelib run graphaxe build <target>`

No global encoder install is required.

Current output layout for generated variants:

- `_graphaxe/variants/astc/*.ktx`
- `_graphaxe/variants/bc7/*.dds`

The upstream encoders listed here are currently tracked as vendoring targets with metadata and landing paths. Once the pipeline is proven out, these directories should become git submodules instead of ad hoc checked-in copies.

See:

- [upstream-tools.json](./upstream-tools.json)
- [VENDORING-TODO.md](./VENDORING-TODO.md)

## Planned Tools

- `astcenc`
  ASTC encoding for modern mobile-oriented texture payloads.
- `ktx-software`
  KTX/KTX2 container tooling and related texture packaging utilities.
- `compressonator`
  Desktop-oriented BCn tooling if we decide we need a first-class desktop compressor in the initial wave.

## Current Provisioning

`haxelib run graphaxe provision-texture-tools` currently provisions the tools the live pipeline actually uses:

- `astcenc`
- `compressonator`

Provisioning downloads the current host's supported prebuilt release archives, extracts them into the vendored `bin` directories, and writes a small `graphaxe-tool.json` stamp with the installed version and source archive.

Current installed paths expected by the texture pipeline:

- `tools/texture-tools/astcenc/bin/astcenc(.exe)`
- `tools/texture-tools/compressonator/bin/CompressonatorCLI(.exe)`

The command is safe to rerun and supports `--force` to refresh the vendored copies.

## Planned Repo Shape

- `tools/texture-tools/astcenc`
- `tools/texture-tools/ktx-software`
- `tools/texture-tools/compressonator`

These directories are intentionally reserved now so the eventual pipeline can target stable paths.

## Design Intent

The user-facing API should stay simple:

```haxe
assets([
	AssetRule.texture("Assets/textures")
])
```

After opt-in, `graphaxe build <target>` should handle the heavy lifting automatically:

- encode source textures
- build Graphaxe-owned texture packages
- include only the needed payload families for the build profile
- keep the runtime API unchanged

Users should not need to learn the underlying encoder tools to benefit from the pipeline.
