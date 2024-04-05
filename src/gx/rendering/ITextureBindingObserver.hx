package gx.rendering;

/** Optional read-only observation of caller-authored raw multi-source binding descriptors.
 * Such descriptors are not placement-remapped by GX. Borrowed only during the callback;
 * do not retain/mutate, release backing, publish replacements or upload while rendering.
 * No allocation or descriptor scan is added when the observer is absent. Policy is external.
 */
interface ITextureBindingObserver {
	function observeRawTextureBindings(info:BatchTextureInfo):Void;
}
