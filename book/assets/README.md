# Assets

Graphaxe's asset system is bigger than "load a file and hand it back."

The framework has a real build-time pipeline, typed asset catalogs, bundle-driven residency, and
texture types that separate batching concerns from residency concerns. That sounds like a lot, but
it becomes very manageable once you know which type owns which job.

## Questions This Section Answers

- Which jobs belong to `AssetManager` at runtime versus the build pipeline?
- How should a project organize typed refs, bundles, and texture roots?
- How should `prepare(...)`, `pin(...)`, `release(...)`, and `evict(...)` fit into app flow?
- Which texture type should you reach for first?
- How do `TextureTree` and `TextureStream` fit into normal app code?

## Chapters

- [Asset Manager](./asset-manager.md)
- [Bundles, Residency, And Loading Strategy](./bundles-residency-and-loading-strategy.md)
- [Textures, Atlases, Arrays, Books, Trees, And Streams](./textures-atlases-and-streams.md)

## Read Next

- [Assets And Typed Accessors](../project/assets-and-typed-accessors.md)
- [Batching](../rendering/batching.md)
