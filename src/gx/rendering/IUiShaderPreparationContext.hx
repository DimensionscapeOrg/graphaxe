package gx.rendering;

/** Optional SDF/filter program preparation; no scheduling policy in GX.
 * Queries inspect metadata only, without initializing the backend or native calls.
 * Preparation requires the owning context current, outside rendering/capture.
 * It creates programs, not textures, glyphs, geometry, targets or filter output.
 * Linked readiness is not a guarantee that deferred driver work has finished.
 */
interface IUiShaderPreparationContext extends ITextureGenerationContext
{
	function isUiShaderPreparationAvailable():Bool;
	function supportsUiShader(variant:UiShaderVariant):Bool;
	function isUiShaderReady(variant:UiShaderVariant):Bool;
	/** Initializes the backend if necessary, then prepares one supported program.
	 * Unsupported variants return false. Compile/link failures throw and are not cached.
	 */
	function prepareUiShader(variant:UiShaderVariant):Bool;
}
