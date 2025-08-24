package gx.runtime;

/** Optional CPU-work samples. No frame pacing or asset policy is imposed by GX.
 * Callback gaps and offscreen renders are not samples. Render work excludes painter/runtime-AA
 * context.endFrame (which can submit/present/wait); stalls elsewhere are counted conservatively.
 */
interface IRuntimeWorkObserver {
	/** targetFrameRate is zero for inherited/uncapped pacing; no observed callback-rate estimate. */
	function renderStarting(updateMilliseconds:Float, targetFrameRate:Float):Void;
	function renderCompleted(cpuMilliseconds:Float, successful:Bool):Void;
}
