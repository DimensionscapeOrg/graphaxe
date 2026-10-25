package gx.rendering;

/** Optional backend-neutral standard-batch and fast-quad preparation. No automatic policy in GX.
 * Readiness/support queries inspect metadata only. Preparation requires the owning
 * initialized context current, outside all rendering scopes. A compile/link is
 * indivisible; readiness does not guarantee driver work is finished or hitch freedom.
 * Readiness may share a compatible built-in program across sampler counts; the
 * request's transport and capability limits are still enforced independently.
 */
interface IBatchShaderPreparationContext extends ITextureGenerationContext {
	var batchShaderObserver:IBatchShaderObserver;
	/** False until normal backend initialization has established capabilities. */
	function isBatchShaderPreparationAvailable():Bool;
	function supportsBatchShader(variant:BatchShaderVariant):Bool;
	function isBatchShaderReady(variant:BatchShaderVariant):Bool;
	/** Prepares one requested variant; false means unsupported. Normal context
	 * initialization, if needed, precedes variant creation. No texture uploads/draws.
	 */
	function prepareBatchShader(variant:BatchShaderVariant):Bool;
}
