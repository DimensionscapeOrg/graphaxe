# Font Tools Workspace

This directory is the Graphaxe workspace for external font-processing tools used by the embedded-font pipeline.

The important boundary is:

- Graphaxe owns project config, font asset metadata, build orchestration, and runtime loading.
- External tools do the actual distance-field atlas generation.

We are deliberately not hand-writing our own MSDF generator.

## Current Direction

The first planned toolchain is:

- `msdf-atlas-gen`

The intended workflow mirrors the texture pipeline:

1. `haxelib run graphaxe provision-font-tools`
2. compile-time font processing stages output under `.graphaxe/...`
3. embedded font assets can opt into atlas/MSDF generation
4. runtime text chooses the requested render lane

## MSDF Controls

Embedded-font MSDF generation can be disabled in lean builds with:

- Haxe define: `-D graphaxe_disable_embedded_msdf`
- Environment variable: `GRAPHAXE_DISABLE_EMBEDDED_MSDF=1`

Use the environment variable when driving plain `lime build project.xml ...`, because the static `project.xml` prebuild step does not inherit arbitrary outer Haxe defines automatically.

At runtime, rich text can opt into the baked lane with:

- `RichTextField.embeddedFontRenderMode = EmbeddedFontRenderMode.ATLAS_MSDF`

If the field contains unsupported content for the baked lane, rich text falls back to the normal runtime-alpha renderer for that layout.

Current tool discovery order:

1. `GRAPHAXE_MSDF_ATLAS_GEN`
2. vendored path under `tools/font-tools/msdf-atlas-gen/...`
3. `PATH` lookup will be added when the actual generation pipeline lands

## Current Provisioning

`haxelib run graphaxe provision-font-tools` currently provisions:

- `msdf-atlas-gen`

Provisioning downloads the current host's supported prebuilt release archive, extracts it into the vendored `bin` directory, and writes a small `graphaxe-tool.json` stamp with the installed version and source archive.

Current installed path expected by the future font pipeline:

- `tools/font-tools/msdf-atlas-gen/bin/msdf-atlas-gen(.exe)`

## Design Intent

Embedded-font MSDF should be:

- build-time generated
- optional per build
- optional per font family
- optional at runtime per text format/render mode

That keeps exact rich-text parity available while giving embedded fonts a fast scalable atlas lane when projects want it.
