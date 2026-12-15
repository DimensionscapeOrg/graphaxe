# Font Tools

Builds make distance fields for embedded fonts with
[msdf-atlas-gen](https://github.com/Chlumsky/msdf-atlas-gen). It is not part of this repository;
`graphaxe provision-font-tools` downloads it to `msdf-atlas-gen/bin/`, and `--force` downloads it again. It is only
released for Windows. On another system, build it yourself and set `GRAPHAXE_MSDF_ATLAS_GEN` to it.

A build looks at `GRAPHAXE_MSDF_ATLAS_GEN` first, then in that folder, then on the `PATH`.

To build without distance fields, define `graphaxe_disable_embedded_msdf`, or set the environment variable
`GRAPHAXE_DISABLE_EMBEDDED_MSDF=1`. The variable also reaches a plain `lime build`, which doesn't pass your defines to the
step that makes the fonts.

A `RichTextField` draws from the distance field with `embeddedFontRenderMode = EmbeddedFontRenderMode.ATLAS_MSDF`. Text
that has something the field can't show is drawn the ordinary way.
