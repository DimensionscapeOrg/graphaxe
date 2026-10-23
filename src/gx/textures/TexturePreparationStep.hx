package gx.textures;

/** Raw allocated storage and submitted texel bytes for explicit backing preparation.
 * CPU acknowledgement only: not GPU execution time, total memory or a scheduling policy.
 */
class TexturePreparationStep {
	public var complete:Bool;
	/** Submitted logical transfer bytes, including copies; the existing scheduling quota applies to both. */
	public var uploadedBytes:Int;
	/** Subset of uploadedBytes submitted as GPU-to-GPU copies, not CPU upload or GPU completion. */
	public var copiedBytes:Int;
	public var allocatedBytes:Float;
	public function new(complete:Bool,uploadedBytes:Int=0,allocatedBytes:Float=0,copiedBytes:Int=0) {
		this.complete=complete;this.uploadedBytes=uploadedBytes;this.allocatedBytes=allocatedBytes;this.copiedBytes=copiedBytes;
	}
}
