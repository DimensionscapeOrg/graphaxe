package gx.assets;

/** Optional exclusive-transfer capability. After transfer, readAt/close may run on a native
 * worker instead of the opening thread. No concurrent calls are required or permitted; implementations
 * must not touch thread-affine application state. An ordinary source is never moved implicitly.
 */
interface IWorkerAssetByteSource extends IAssetByteSource {}
