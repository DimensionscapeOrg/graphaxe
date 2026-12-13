# Rendering

These chapters explain how Graphaxe actually gets work onto the GPU.

You do not need to be a rendering specialist to use the framework well, but it helps a lot to know
which features affect batching, which ones introduce offscreen passes, and which ones are worth
profiling before you reach for them by habit.

## Questions This Section Answers

- what usually breaks a batch
- when to use materials, shader materials, filters, or SDF rendering
- how render textures and `RenderView` fit into the scene
- which counters and capability checks are worth watching

## Suggested Order

- [Batching](./batching.md)
- [Materials, Shaders, And Filters](./materials-shaders-and-filters.md)
- [Render Textures And Render Views](./render-textures-and-render-views.md)
- [Performance And Capabilities](./performance-and-capabilities.md)
- [Telemetry And Profiler](./telemetry-and-profiler.md)

## Read Next

- [Canvas, Meshes, And Caching](../display/canvas-meshes-and-caching.md)
- [Textures, Atlases, Arrays, Books, Trees, And Streams](../assets/textures-atlases-and-streams.md)
