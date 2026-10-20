package gx.textures;

import gx.errors.ArgumentError;

/** Explicit aggregate CPU decoder allowance, not a scheduler or texture owner. Reservations include
 * codec working buffers/native-state allowances, not process RSS. Share across loads and reloads.
 */
class TextureDecoderBudget {
	public var limit(default, null):Int;
	public var reservedBytes(default, null):Int = 0;
	public var peakReservedBytes(default, null):Int = 0;
	public var availableBytes(get, never):Int;
	function get_availableBytes():Int return limit - reservedBytes;
	public function new(limit:Int = 1048576) {
		if (limit < 0) throw new ArgumentError("Decoder budget must be non-negative.");
		this.limit = limit;
	}
	/** No allocation on a miss. The caller owns the returned reservation until release. */
	public function tryReserve(bytes:Int):TextureDecoderReservation {
		if (bytes < 0) throw new ArgumentError("Decoder reservation must be non-negative.");
		if (bytes > availableBytes) return null;
		var result = new TextureDecoderReservation(this);
		result.resize(bytes); return result;
	}
	@:allow(gx.textures.TextureDecoderReservation)
	function change(previous:Int, next:Int):Bool {
		if (next < 0) throw new ArgumentError("Decoder reservation must be non-negative.");
		if (next > previous && next - previous > availableBytes) return false;
		reservedBytes += next - previous;
		if (reservedBytes > peakReservedBytes) peakReservedBytes = reservedBytes;
		return true;
	}
}

/** Idempotent owned lease. Failed growth leaves its previous reservation unchanged. */
@:allow(gx.textures.TextureDecoderBudget)
class TextureDecoderReservation {
	public var bytes(default, null):Int = 0;
	var owner:TextureDecoderBudget;
	function new(owner:TextureDecoderBudget) this.owner = owner;
	public function resize(bytes:Int):Bool {
		if (owner == null) return false;
		if (!owner.change(this.bytes, bytes)) return false;
		this.bytes = bytes; return true;
	}
	public function release():Void {
		if (owner == null) return;
		owner.change(bytes, 0); owner = null; bytes = 0;
	}
}
