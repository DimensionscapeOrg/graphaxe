# Runtime

The runtime chapters explain what actually exists once a Graphaxe app is alive.

This is where the framework stops being a project definition and becomes a running stage, a window,
an asset manager, an audio engine, a juggler, and a renderer that all know about each other.

## Questions This Section Answers

- Which object owns the stage and the main services?
- When should code talk to `runtime` versus `runtime.window`?
- How does Graphaxe fit the logical stage into the host view?
- Which main-loop settings are worth touching early?
- How should a real app structure its root, screens, and activation flow?
- What should be removed, deactivated, released, or fully disposed?
- How should we debug a slow scene, a dead input path, or a capability mismatch?

## Chapters

- [Runtime, Window, And Main Loop](./runtime-window-and-loop.md)
- [Roots, Screens, And Scene Lifecycles](./roots-screens-and-scene-lifecycles.md)
- [Ownership, Disposal, And Cleanup](./ownership-disposal-and-cleanup.md)
- [Troubleshooting And Diagnostics](./troubleshooting-and-diagnostics.md)

## Read Next

- [Display Tree](../display/display-tree.md)
- [Performance And Capabilities](../rendering/performance-and-capabilities.md)
