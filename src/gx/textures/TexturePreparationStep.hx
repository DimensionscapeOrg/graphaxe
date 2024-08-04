package gx.textures;

/** Raw allocated storage and submitted texel bytes for explicit backing preparation.
 * CPU acknowledgement only: not GPU execution time, total memory or a scheduling policy.
 */
class TexturePreparationStep {
	public var complete:Bool;
	public var uploadedBytes:Int;
	public var allocatedBytes:Float;
	public function new(complete:Bool,uploadedBytes:Int=0,allocatedBytes:Float=0) {
		this.complete=complete;this.uploadedBytes=uploadedBytes;this.allocatedBytes=allocatedBytes;
	}
}
