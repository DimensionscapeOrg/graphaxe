package gx.rendering;

/** Optional query-free handoff for cooperating OpenGL/WebGL renderers.
 *
 * Call inside an active Graphaxe target scope, and pair begin/end even on failure.
 * The callback may change programs, geometry bindings, texture unit zero, blend,
 * culling and depth state. It must retain the target, viewport, clipping and stencil
 * scope, use Graphaxe APIs for nested targets, and retire its attribute/divisor state.
 * End restores Graphaxe's tracked 2D pipeline, not an arbitrary caller's raw GL state.
 * A renderer must re-establish its own pipeline after any nested rendering.
 */
interface IGLManagedDrawContext {
	function beginManagedDraw():Void;
	function endManagedDraw():Void;
}
