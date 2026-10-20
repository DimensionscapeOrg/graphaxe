package gx.rendering;

/** Raw storage requested by this context, not driver VRAM or total engine memory.
 * Excludes allocator overhead, driver-retained old storage, buffers, external/video/3D
 * resources and CPU pixels. Peaks cover simultaneously tracked allocations only.
 */
class TextureMemoryStats {
	public var texture2DBytes:Float=0;
	public var textureArrayBytes:Float=0;
	public var renderTargetBytes:Float=0;
	public var totalBytes:Float=0;
	public var peakBytes:Float=0;
	public var allocatedBytes:Float=0;
	public var releasedBytes:Float=0;
	/** Changes when the context invalidates its resources; lifetime counters survive. */
	public var generation:Int=0;
	/** Known context-owned CPU row-reload scratch, separate from all GPU totals. Not total heap use. */
	public var stagingCpuBytes:Float=0;
	/** Active staged-array decoder allowances. May also appear in the source owner's shared budget.
	 * Includes native-state estimates, not measured CPU allocations; do not add twice across owners.
	 */
	public var decoderReservedBytes:Float=0;
	public function new() {}
}
