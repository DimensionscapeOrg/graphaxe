# Managed renderer handoff

`RenderView.managedRenderState` opts a cooperating OpenGL/WebGL callback into
tracked state restoration instead of querying the driver for a snapshot before
every callback. It defaults to `false`; replacing the callback resets it.
Other backends retain their existing behavior.

The callback may change programs, vertex/index bindings, texture unit zero,
blending, culling, and depth state. It must:

- Preserve the active framebuffer, viewport, clipping, and stencil scope.
- Use Graphaxe APIs for nested targets and balance those scopes on failure.
- Disable its vertex attributes and reset instance divisors before returning.
- Re-establish its own pipeline after calling nested renderers.

Graphaxe restores its tracked 2D pipeline, not arbitrary raw GL state. Do not
opt an unknown external renderer into this contract. The default queried path
remains available, and its snapshots support nested callbacks.

For integrations outside `RenderView`, `GraphaxeRuntime.getGLManagedDrawContext()`
returns the optional `IGLManagedDrawContext` adapter, or `null` on an unsupported
backend. Call `beginManagedDraw()` only inside an active Graphaxe target scope;
pair it with `endManagedDraw()` even when the callback throws. Scope storage is
reused and released target references are cleared.

GXE's unmodified `Basic3DRenderer` callback opts in automatically. Custom
renderers, subclasses, and replacement callbacks retain queried restoration.
Set `view.managedRenderState = false` to opt a built-in view out.

`ManagedRenderStateSmoke` and `ManagedRenderStateGpuOracle` in GXE test eligibility,
pixel parity with queried rendering, nested 2D/3D targets, inherited clipping,
MSAA, CPU geometry, main-frame direct presentation, and failure recovery.
