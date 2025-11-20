# msdf-atlas-gen

Vendored landing zone for the external `msdf-atlas-gen` executable used by Graphaxe's future embedded-font MSDF pipeline.

Provision with:

```bash
haxelib run graphaxe provision-font-tools
```

Expected installed executable:

- `tools/font-tools/msdf-atlas-gen/bin/msdf-atlas-gen(.exe)`

Current upstream:

- <https://github.com/Chlumsky/msdf-atlas-gen>

Notes:

- Graphaxe does not own the generator algorithm here.
- This workspace exists so the build can stay repo-local and reproducible.
- Upstream currently publishes Windows release zips; other hosts may need an environment override until broader prebuilt coverage exists.
