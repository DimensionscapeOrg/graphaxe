# ktx-software

Optional project/framework-local discovery location for Khronos KTX-Software binaries.

Upstream:

- https://github.com/KhronosGroup/KTX-Software

Current role:

- `ktx create` cooks opt-in PNG asset roots to indexed RGBA8 KTX2.
- Place a native `ktx` executable under `bin/`, put it on PATH, or set `GRAPHAXE_KTX`.
- Cooking uses the existing content/tool/settings cache and retains PNG fallback assets.
- Binaries are not installed or vendored implicitly. Keep upstream licenses with any redistributed tools.

See `book/project/assets-and-typed-accessors.md` for settings and supported payloads.
