# Shader Tools

A Vulkan build compiles the GLSL of your shader effects and filters to SPIR-V with
[glslang](https://github.com/KhronosGroup/glslang). It is not part of this repository; `graphaxe setup vulkan` (or
`graphaxe provision-shader-tools`) downloads it to `glslang/bin/`. Apps don't need it to run: they ship the compiled
shaders.

A build looks for a compiler in this order:

1. `GRAPHAXE_SHADER_COMPILER`, `GRAPHAXE_GLSLANG_VALIDATOR` or `GRAPHAXE_GLSLC`, as environment variables or defines
2. `glslang/bin/glslangValidator` and `shaderc/bin/glslc` in this folder
3. the Vulkan SDK
4. `glslangValidator` or `glslc` on the `PATH`
5. the copy that comes with RenderDoc

The download is glslang's `main-tot` release, its newest build, so two downloads can differ. Use the variables above to
build with a version of your choice.

You can also give compiled shaders yourself, with `@:graphaxeVulkanFragment(...)` and `@:graphaxeVulkanVertex(...)`,
`ShaderEffect.getVulkanShaderArtifact()` or `VulkanShaderRegistry`.
