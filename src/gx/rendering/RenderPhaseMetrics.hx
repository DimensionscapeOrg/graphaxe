package gx.rendering;

/**
 * Fine-grained renderer metrics captured during a frame or offscreen pass.
 */
class RenderPhaseMetrics
{
	/** Time spent submitting batches in microseconds. */
	public var batchSubmitUs:Float = 0.0;
	/** Draw calls that used texture-array batching. */
	public var arrayTextureBatchDrawCalls:Int = 0;
	/** Canonical quad-index batches emitted by the renderer. */
	public var canonicalIndexBatches:Int = 0;
	/** Time spent on draw submission in microseconds. */
	public var drawSubmitUs:Float = 0.0;
	/** Time spent preparing the frame before scene submission in microseconds. */
	public var frameBeginUs:Float = 0.0;
	/** Time spent finalizing the frame after scene submission in microseconds. */
	public var frameEndUs:Float = 0.0;
	/** Direct fast-quad draw calls. */
	public var fastQuadDrawCalls:Int = 0;
	/** Number of framebuffer switches. */
	public var framebufferSwitchCount:Int = 0;
	/** Index-buffer bytes uploaded this frame. */
	public var indexUploadBytes:Float = 0.0;
	/** Time spent uploading indices in microseconds. */
	public var indexUploadUs:Float = 0.0;
	/** Mesh-batch draw calls. */
	public var meshBatchDrawCalls:Int = 0;
	/** Auto-batch splits caused by differing texture multi-batch priorities. */
	public var multiBatchPrioritySplitCount:Int = 0;
	/** Render-target clears performed this frame. */
	public var renderTargetClearCount:Int = 0;
	/** Render-target texture binds performed this frame. */
	public var renderTargetTextureBindCount:Int = 0;
	/** Successfully submitted draw calls replayed from retained-frame capture. */
	public var retainedReplayDrawCalls:Int = 0;
	/** Scene-build time in microseconds. */
	public var sceneBuildUs:Float = 0.0;
	/** Single-texture batch draw calls. */
	public var singleTextureBatchDrawCalls:Int = 0;
	/** Standalone textured-quad draw calls. */
	public var texturedQuadDrawCalls:Int = 0;
	/** Texture bind count across all draw paths. */
	public var textureBindCount:Int = 0;
	/** Time spent binding textures in microseconds. */
	public var textureBindUs:Float = 0.0;
	/** Time spent resolving textures and families in microseconds. */
	public var textureResolveUs:Float = 0.0;
	/** Draw calls attempted through backend paths that are not implemented yet. */
	public var unsupportedDrawCalls:Int = 0;
	/** Batch records attempted through backend paths that are not implemented yet. */
	public var unsupportedDrawBatches:Int = 0;
	/** Multi-sampler batch draw calls. */
	public var multiTextureBatchDrawCalls:Int = 0;
	/** Vertex-buffer bytes uploaded this frame. */
	public var vertexUploadBytes:Float = 0.0;
	/** Time spent uploading vertices in microseconds. */
	public var vertexUploadUs:Float = 0.0;
	#if advanced_stats
	public var advancedBlendPassCount:Int = 0;
	public var advancedBlendBackdropCopyCount:Int = 0;
	public var advancedBlendCompositeUs:Float = 0.0;
	#end

	/** Creates an empty metrics container. */
	public function new() {}

	/**
	 * Copies metrics from another container.
	 *
	 * @param other Source metrics.
	 */
	public function copyFrom(other:RenderPhaseMetrics):Void
	{
		batchSubmitUs = other.batchSubmitUs;
		arrayTextureBatchDrawCalls = other.arrayTextureBatchDrawCalls;
		canonicalIndexBatches = other.canonicalIndexBatches;
		drawSubmitUs = other.drawSubmitUs;
		frameBeginUs = other.frameBeginUs;
		frameEndUs = other.frameEndUs;
		fastQuadDrawCalls = other.fastQuadDrawCalls;
		framebufferSwitchCount = other.framebufferSwitchCount;
		indexUploadBytes = other.indexUploadBytes;
		indexUploadUs = other.indexUploadUs;
		meshBatchDrawCalls = other.meshBatchDrawCalls;
		multiBatchPrioritySplitCount = other.multiBatchPrioritySplitCount;
		renderTargetClearCount = other.renderTargetClearCount;
		renderTargetTextureBindCount = other.renderTargetTextureBindCount;
		retainedReplayDrawCalls = other.retainedReplayDrawCalls;
		sceneBuildUs = other.sceneBuildUs;
		singleTextureBatchDrawCalls = other.singleTextureBatchDrawCalls;
		texturedQuadDrawCalls = other.texturedQuadDrawCalls;
		textureBindCount = other.textureBindCount;
		textureBindUs = other.textureBindUs;
		textureResolveUs = other.textureResolveUs;
		unsupportedDrawCalls = other.unsupportedDrawCalls;
		unsupportedDrawBatches = other.unsupportedDrawBatches;
		multiTextureBatchDrawCalls = other.multiTextureBatchDrawCalls;
		vertexUploadBytes = other.vertexUploadBytes;
		vertexUploadUs = other.vertexUploadUs;
		#if advanced_stats
		advancedBlendPassCount = other.advancedBlendPassCount;
		advancedBlendBackdropCopyCount = other.advancedBlendBackdropCopyCount;
		advancedBlendCompositeUs = other.advancedBlendCompositeUs;
		#end
	}

	/**
	 * Adds metric values from another container.
	 *
	 * @param other Source metrics to accumulate.
	 */
	public function addFrom(other:RenderPhaseMetrics):Void
	{
		batchSubmitUs += other.batchSubmitUs;
		arrayTextureBatchDrawCalls += other.arrayTextureBatchDrawCalls;
		canonicalIndexBatches += other.canonicalIndexBatches;
		drawSubmitUs += other.drawSubmitUs;
		frameBeginUs += other.frameBeginUs;
		frameEndUs += other.frameEndUs;
		fastQuadDrawCalls += other.fastQuadDrawCalls;
		framebufferSwitchCount += other.framebufferSwitchCount;
		indexUploadBytes += other.indexUploadBytes;
		indexUploadUs += other.indexUploadUs;
		meshBatchDrawCalls += other.meshBatchDrawCalls;
		multiBatchPrioritySplitCount += other.multiBatchPrioritySplitCount;
		renderTargetClearCount += other.renderTargetClearCount;
		renderTargetTextureBindCount += other.renderTargetTextureBindCount;
		retainedReplayDrawCalls += other.retainedReplayDrawCalls;
		sceneBuildUs += other.sceneBuildUs;
		singleTextureBatchDrawCalls += other.singleTextureBatchDrawCalls;
		texturedQuadDrawCalls += other.texturedQuadDrawCalls;
		textureBindCount += other.textureBindCount;
		textureBindUs += other.textureBindUs;
		textureResolveUs += other.textureResolveUs;
		unsupportedDrawCalls += other.unsupportedDrawCalls;
		unsupportedDrawBatches += other.unsupportedDrawBatches;
		multiTextureBatchDrawCalls += other.multiTextureBatchDrawCalls;
		vertexUploadBytes += other.vertexUploadBytes;
		vertexUploadUs += other.vertexUploadUs;
		#if advanced_stats
		advancedBlendPassCount += other.advancedBlendPassCount;
		advancedBlendBackdropCopyCount += other.advancedBlendBackdropCopyCount;
		advancedBlendCompositeUs += other.advancedBlendCompositeUs;
		#end
	}

	/** Scales all numeric metrics by the given factor. */
	public function scaleBy(factor:Float):Void
	{
		batchSubmitUs *= factor;
		arrayTextureBatchDrawCalls = Std.int(arrayTextureBatchDrawCalls * factor + 0.5);
		canonicalIndexBatches = Std.int(canonicalIndexBatches * factor + 0.5);
		drawSubmitUs *= factor;
		frameBeginUs *= factor;
		frameEndUs *= factor;
		fastQuadDrawCalls = Std.int(fastQuadDrawCalls * factor + 0.5);
		framebufferSwitchCount = Std.int(framebufferSwitchCount * factor + 0.5);
		indexUploadBytes *= factor;
		indexUploadUs *= factor;
		meshBatchDrawCalls = Std.int(meshBatchDrawCalls * factor + 0.5);
		multiBatchPrioritySplitCount = Std.int(multiBatchPrioritySplitCount * factor + 0.5);
		renderTargetClearCount = Std.int(renderTargetClearCount * factor + 0.5);
		renderTargetTextureBindCount = Std.int(renderTargetTextureBindCount * factor + 0.5);
		retainedReplayDrawCalls = Std.int(retainedReplayDrawCalls * factor + 0.5);
		sceneBuildUs *= factor;
		singleTextureBatchDrawCalls = Std.int(singleTextureBatchDrawCalls * factor + 0.5);
		texturedQuadDrawCalls = Std.int(texturedQuadDrawCalls * factor + 0.5);
		textureBindCount = Std.int(textureBindCount * factor + 0.5);
		textureBindUs *= factor;
		textureResolveUs *= factor;
		unsupportedDrawCalls = Std.int(unsupportedDrawCalls * factor + 0.5);
		unsupportedDrawBatches = Std.int(unsupportedDrawBatches * factor + 0.5);
		multiTextureBatchDrawCalls = Std.int(multiTextureBatchDrawCalls * factor + 0.5);
		vertexUploadBytes *= factor;
		vertexUploadUs *= factor;
		#if advanced_stats
		advancedBlendPassCount = Std.int(advancedBlendPassCount * factor + 0.5);
		advancedBlendBackdropCopyCount = Std.int(advancedBlendBackdropCopyCount * factor + 0.5);
		advancedBlendCompositeUs *= factor;
		#end
	}

	/** Resets all metrics back to zero. */
	public function reset():Void
	{
		batchSubmitUs = 0.0;
		arrayTextureBatchDrawCalls = 0;
		canonicalIndexBatches = 0;
		drawSubmitUs = 0.0;
		frameBeginUs = 0.0;
		frameEndUs = 0.0;
		fastQuadDrawCalls = 0;
		framebufferSwitchCount = 0;
		indexUploadBytes = 0.0;
		indexUploadUs = 0.0;
		meshBatchDrawCalls = 0;
		multiBatchPrioritySplitCount = 0;
		renderTargetClearCount = 0;
		renderTargetTextureBindCount = 0;
		retainedReplayDrawCalls = 0;
		sceneBuildUs = 0.0;
		singleTextureBatchDrawCalls = 0;
		texturedQuadDrawCalls = 0;
		textureBindCount = 0;
		textureBindUs = 0.0;
		textureResolveUs = 0.0;
		unsupportedDrawCalls = 0;
		unsupportedDrawBatches = 0;
		multiTextureBatchDrawCalls = 0;
		vertexUploadBytes = 0.0;
		vertexUploadUs = 0.0;
		#if advanced_stats
		advancedBlendPassCount = 0;
		advancedBlendBackdropCopyCount = 0;
		advancedBlendCompositeUs = 0.0;
		#end
	}
}
