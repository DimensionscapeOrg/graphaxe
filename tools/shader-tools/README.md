# Shader Tools Workspace

This directory is the Graphaxe workspace for optional GLSL-to-SPIR-V compiler tools used by the Vulkan shader pipeline.

The important boundary is:

- Graphaxe owns shader authoring rules, build orchestration, artifact metadata, and runtime loading.
- External tools do the actual GLSL-to-SPIR-V compilation.

Graphaxe should not require shader compiler tools at runtime. Games should ship with generated or precompiled Vulkan shader artifacts.

## Intended Workflow

The normal developer path should stay single-source:

1. Run `haxelib run graphaxe setup vulkan` once for the checkout.
2. Write a `ShaderEffect` in GLSL.
3. Build for GL, WebGL, or Vulkan from the same source code.
4. Let Graphaxe generate Vulkan SPIR-V artifacts at build time when needed.

Advanced users can bypass the generated path and provide precompiled Vulkan artifacts explicitly through:

- `@:graphaxeVulkanFragment(...)`
- `@:graphaxeVulkanVertex(...)`
- `ShaderEffect.getVulkanShaderArtifact()`
- `VulkanShaderRegistry`

## Discovery Order

The Vulkan shader macro currently searches for compilers in this order:

1. Explicit paths through `GRAPHAXE_SHADER_COMPILER`, `GRAPHAXE_GLSLANG_VALIDATOR`, `GRAPHAXE_GLSLC`, or matching Haxe defines.
2. Vendored/provisioned paths under this workspace.
3. Vulkan SDK tools.
4. System `glslangValidator` or `glslc`.
5. RenderDoc's bundled `glslangValidator` as a local-development fallback.

Expected future provisioned paths:

- `tools/shader-tools/glslang/bin/glslangValidator(.exe)`
- `tools/shader-tools/shaderc/bin/glslc(.exe)`

## Provisioning

The recommended command is:

```text
haxelib run graphaxe setup vulkan
```

There is also a lower-level alias:

```text
haxelib run graphaxe provision-shader-tools
```

The provisioner downloads the current host's supported prebuilt Khronos glslang release archive,
extracts `glslangValidator` into the vendored `bin` directory, and writes a small
`graphaxe-tool.json` stamp.

The current source is Khronos glslang's `main-tot` binary release because tagged Khronos glslang
releases do not currently publish command-line binary assets. Before Graphaxe treats this as a
stable release dependency, we should pin or mirror a known package and include redistributed license
notices deliberately.
