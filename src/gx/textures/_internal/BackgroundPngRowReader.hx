package gx.textures._internal;

import gx.assets.IAssetByteSource;
import gx.errors.ArgumentError;
import gx.errors.StateError;
import gx.rendering.TextureUploadSpec;
import gx.textures.TextureDecoderBudget.TextureDecoderReservation;
import gx.textures.IAsyncTextureRowReader;
import gx.textures.ITextureRowReaderMemory;
import gx.textures.ITextureWorkExecutor;
import gx.textures.TextureWorkExecutor;
import gx.textures.PngRowDecoder;
import haxe.io.Bytes;

/** One exclusive decoder and one bounded mailbox strip. Workers never access the caller's strip,
 * GPU state or callbacks. The mutex protects state/strip handoff, never worker reads or decoding.
 */
class BackgroundPngRowReader implements IAsyncTextureRowReader implements ITextureRowReaderMemory {
	public var ready(get, never):Bool;
	/** Frozen metadata/layout validation succeeded, even if prefetched pixels subsequently fail. */
	public var prepared(get, never):Bool;
	public var error(get, never):Dynamic;
	public var decoderReservedBytes(get, never):Int;
	var executor:ITextureWorkExecutor;
	var reservation:TextureDecoderReservation;
	var input:IAssetByteSource;
	var decoder:PngRowDecoder;
	var spec:TextureUploadSpec;
	var decoderBytes:Int;
	var metadataBytes:Int;
	var capacity:Int;
	var strip:Bytes;
	var initialized:Bool = false;
	var running:Bool = false;
	var closed:Bool = false;
	var failure:Dynamic;
	var available:Int = 0;
	var consumed:Int = 0;
	var nextRow:Int = 0;
	#if ((cpp || neko) && !macro)
	var mutex = new sys.thread.Mutex();
	#end
	inline function lock():Void {
		#if ((cpp || neko) && !macro)
		mutex.acquire();
		#end
	}
	inline function unlock():Void {
		#if ((cpp || neko) && !macro)
		mutex.release();
		#end
	}
	/** Takes input and reservation on all paths. Caller has reserved core + stripBytes already. */
	public function new(input:IAssetByteSource, spec:TextureUploadSpec, decoderBytes:Int, metadataBytes:Int,
		reservation:TextureDecoderReservation, executor:ITextureWorkExecutor, stripBytes:Int) {
		this.input = input; this.spec = spec; this.decoderBytes = decoderBytes; this.metadataBytes = metadataBytes;
		this.reservation = reservation; this.executor = executor; capacity = stripBytes;
		if (!TextureWorkExecutor.supported || input == null || executor == null || reservation == null
			|| spec == null || stripBytes < spec.rowBytes || reservation.bytes < decoderBytes + stripBytes) {
			cleanup(); throw new ArgumentError("Invalid background PNG reservation or transport.");
		}
	}
	function get_decoderReservedBytes():Int return reservation != null ? reservation.bytes : 0;
	function get_error():Dynamic { lock(); var value = failure; unlock(); return value; }
	function get_prepared():Bool { lock(); var value = initialized; unlock(); return value; }
	function get_ready():Bool {
		lock();
		if (closed || failure != null) { unlock(); return false; }
		if (!initialized && !running) schedule(-1, 0);
		var value = initialized && !closed && failure == null;
		unlock(); return value;
	}
	public function readRows(row:Int, count:Int, destination:Bytes):Void {
		throw new StateError("Background PNG rows require nonblocking tryReadRows.");
	}
	public function tryReadRows(row:Int, count:Int, destination:Bytes):Int {
		if (destination == null || count <= 0 || row < 0 || count > spec.rowCount - row
			|| count * 1.0 * spec.rowBytes > destination.length) throw new ArgumentError("Invalid background PNG row request.");
		if (!ready) { var problem = error; if (problem != null) throw problem; return 0; }
		lock();
		if (row != nextRow) { unlock(); throw new ArgumentError("Background PNG rows must be sequential."); }
		if (available > 0) {
			var rows = Std.int(Math.min(count, available));
			destination.blit(0, strip, consumed * spec.rowBytes, rows * spec.rowBytes);
			consumed += rows; available -= rows; nextRow += rows;
			// Caller owns its copy now: refill the one mailbox while that copy is uploaded/drawn.
			if (available == 0 && nextRow < spec.rowCount) scheduleRows();
			unlock(); return rows;
		}
		if (!running) scheduleRows();
		var problem = failure;
		unlock();
		if (problem != null) throw problem;
		return 0;
	}
	function scheduleRows():Void schedule(nextRow, Std.int(Math.min(spec.rowCount - nextRow, Math.floor(capacity / spec.rowBytes))));
	/** Called with the mailbox locked. Executors must not execute inline or call back here. */
	function schedule(row:Int, count:Int):Void {
		try {
			if (!executor.accepting) throw new StateError("Texture worker has shut down.");
			running = true;
			if (!executor.submit(function() work(row, count))) running = false;
		} catch (error:Dynamic) {
			running = false; failure = error; closed = true; cleanup();
		}
	}
	function work(row:Int, count:Int):Void {
		lock(); var cancelled = closed; unlock();
		var problem:Dynamic = null;
		if (!cancelled) try {
			if (row < 0) {
				decoder = new PngRowDecoder(input, spec.options(), decoderBytes, metadataBytes);
				var actual = decoder.spec;
				if (actual.width != spec.width || actual.height != spec.height || actual.byteLength != spec.byteLength
					|| actual.premultipliedAlpha != spec.premultipliedAlpha || decoder.scratchBytes != decoderBytes)
					throw new StateError("PNG layout changed before background preparation.");
				strip = Bytes.alloc(capacity);
				// Make metadata readiness visible while the same task fills the first bounded strip.
				// The owner can allocate GPU storage without another frame/job round trip to start IO.
				lock(); initialized = true; cancelled = closed; unlock();
				row = 0; count = Std.int(Math.min(spec.rowCount, Math.floor(capacity / spec.rowBytes)));
			}
			if (!cancelled) decoder.readRows(row, count, strip);
		} catch (error:Dynamic) problem = error;
		lock();
		if (problem != null) { failure = problem; closed = true; }
		if (closed) {
			// Keep running true until cleanup finishes, but do not make owner polling wait for IO.
			unlock(); var closeError = cleanup(); lock();
			if (failure == null) failure = closeError;
		}
		else { available = count; consumed = 0; }
		running = false;
		unlock();
	}
	/** Only the idle owner or the active worker may clean up, never both concurrently. */
	function cleanup():Dynamic {
		var oldDecoder = decoder, oldInput = input; decoder = null; input = null;
		var problem:Dynamic = null;
		try {
			if (oldDecoder != null) oldDecoder.close();
		} catch (error:Dynamic) problem = error;
		// Idempotent source close also runs if native codec teardown unexpectedly throws.
		try { if (oldInput != null) oldInput.close(); } catch (error:Dynamic) { if (problem == null) problem = error; }
		strip = null;
		if (reservation != null) reservation.release();
		return problem;
	}
	public function close():Void {
		lock(); closed = true;
		if (!running) {
			running = true; unlock(); var closeError = cleanup(); lock(); running = false;
			if (failure == null) failure = closeError;
		} // Running jobs retain their allowance until their final read/close.
		unlock();
	}
}
