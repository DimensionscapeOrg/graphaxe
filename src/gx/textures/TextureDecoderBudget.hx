package gx.textures;

import gx.errors.ArgumentError;

/** Explicit aggregate CPU decoder allowance, not a scheduler or texture owner. Reservations include
 * codec working buffers/native-state allowances, not process RSS. Share across loads and reloads.
 */
class TextureDecoderBudget {
	public var limit(default, null):Int;
	public var reservedBytes(get, never):Int;
	public var peakReservedBytes(get, never):Int;
	var reserved:Int = 0;
	var peak:Int = 0;
	#if (target.threaded && !macro)
	var mutex = new sys.thread.Mutex();
	#end
	public var availableBytes(get, never):Int;
	function get_availableBytes():Int return limit - reservedBytes;
	function get_reservedBytes():Int { lock(); var value = reserved; unlock(); return value; }
	function get_peakReservedBytes():Int { lock(); var value = peak; unlock(); return value; }
	inline function lock():Void {
		#if (target.threaded && !macro)
		mutex.acquire();
		#end
	}
	inline function unlock():Void {
		#if (target.threaded && !macro)
		mutex.release();
		#end
	}
	public function new(limit:Int = 1048576) {
		if (limit < 0) throw new ArgumentError("Decoder budget must be non-negative.");
		this.limit = limit;
	}
	/** No allocation on a miss. The caller owns the returned reservation until release. */
	public function tryReserve(bytes:Int):TextureDecoderReservation {
		if (bytes < 0) throw new ArgumentError("Decoder reservation must be non-negative.");
		lock();
		if (bytes > limit - reserved) { unlock(); return null; }
		var result = new TextureDecoderReservation(this);
		result.amount = bytes; reserved += bytes;
		if (reserved > peak) peak = reserved;
		unlock(); return result;
	}
	@:allow(gx.textures.TextureDecoderReservation)
	function change(lease:TextureDecoderReservation, next:Int, release:Bool = false):Bool {
		if (next < 0) throw new ArgumentError("Decoder reservation must be non-negative.");
		lock();
		if (lease.released || (next > lease.amount && next - lease.amount > limit - reserved)) { unlock(); return false; }
		reserved += next - lease.amount; lease.amount = next; lease.released = release;
		if (reserved > peak) peak = reserved;
		unlock();
		return true;
	}
	@:allow(gx.textures.TextureDecoderReservation)
	function leaseBytes(lease:TextureDecoderReservation):Int { lock(); var value = lease.amount; unlock(); return value; }
}

/** Idempotent owned lease. Failed growth leaves its previous reservation unchanged. */
@:allow(gx.textures.TextureDecoderBudget)
class TextureDecoderReservation {
	public var bytes(get, never):Int;
	var amount:Int = 0;
	var released:Bool = false;
	var owner:TextureDecoderBudget;
	function get_bytes():Int return owner.leaseBytes(this);
	function new(owner:TextureDecoderBudget) this.owner = owner;
	public function resize(bytes:Int):Bool {
		return owner.change(this, bytes);
	}
	public function release():Void {
		owner.change(this, 0, true);
	}
}
