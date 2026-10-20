package gx.textures;

import gx.assets.IAssetByteSource;
import gx.errors.ArgumentError;
import gx.errors.StateError;
import gx.rendering.TextureUploadSpec;
import gx.textures.TextureDecoderBudget.TextureDecoderReservation;
import haxe.io.Bytes;

/** Immutable PNG reload recipe. Uses the original upload owner's decoder allowance, not a new
 * per-array budget. Each open owns one sequential reader; no file opens until memory is reserved.
 */
class PngTextureRowSource implements ITextureRowSource {
	public var spec(get, never):TextureUploadSpec;
	public var valid(get, never):Bool;
	var description:TextureUploadSpec;
	var current:Void->Bool;
	var opener:(IAssetByteSource->Void, Dynamic->Void)->Void;
	var decoderBytes:Int;
	var budget:TextureDecoderBudget;
	var metadataBytes:Int;
	function get_spec():TextureUploadSpec return description;
	function get_valid():Bool return current();
	public function new(spec:TextureUploadSpec, decoderBytes:Int, budget:TextureDecoderBudget,
		opener:(IAssetByteSource->Void, Dynamic->Void)->Void, current:Void->Bool, metadataBytes:Int = 65536) {
		if (spec == null || spec.isCompressed || spec.premultipliedAlpha || budget == null || decoderBytes <= 0
			|| decoderBytes > budget.limit || opener == null || current == null || metadataBytes < 45)
			throw new ArgumentError("Invalid PNG row reload recipe.");
		description = spec; this.decoderBytes = decoderBytes; this.budget = budget;
		this.opener = opener; this.current = current; this.metadataBytes = metadataBytes;
	}
	public function open():ITextureRowReader {
		if (!valid) throw new StateError("PNG row source was revoked.");
		return new PngRowReader(this, decoderBytes, budget, opener, metadataBytes);
	}
}

private class PngRowReader implements ITextureRowReaderMemory {
	public var ready(get, never):Bool;
	public var error(get, never):Dynamic;
	public var decoderReservedBytes(get, never):Int;
	var owner:ITextureRowSource;
	var budget:TextureDecoderBudget;
	var reservation:TextureDecoderReservation;
	var opener:(IAssetByteSource->Void, Dynamic->Void)->Void;
	var input:IAssetByteSource;
	var decoder:PngRowDecoder;
	var decoderBytes:Int;
	var metadataBytes:Int;
	var closed:Bool = false;
	var started:Bool = false;
	var delivered:Bool = false;
	var failure:Dynamic;
	public function new(owner:ITextureRowSource, decoderBytes:Int, budget:TextureDecoderBudget,
		opener:(IAssetByteSource->Void, Dynamic->Void)->Void, metadataBytes:Int) {
		this.owner = owner; this.decoderBytes = decoderBytes; this.budget = budget;
		this.opener = opener; this.metadataBytes = metadataBytes;
	}
	function get_error():Dynamic return failure;
	function get_decoderReservedBytes():Int return reservation != null ? reservation.bytes : 0;
	function get_ready():Bool {
		if (closed || failure != null) return false;
		if (!owner.valid) { reject(new StateError("PNG row source was revoked.")); return false; }
		if (!started) {
			reservation = budget.tryReserve(decoderBytes);
			if (reservation == null) return false; // Ordinary yield, not a failed/retried GPU generation.
			started = true;
			try opener(function(source) {
				if (closed || delivered || failure != null || !owner.valid) { if (source != null) source.close(); return; }
				delivered = true; input = source;
				if (source == null) reject(new StateError("PNG row source returned no input."));
			}, function(error) {
				if (!closed && !delivered) reject(error != null ? error : new StateError("PNG row source open failed."));
			}) catch (error:Dynamic) reject(error);
		}
		if (closed || input == null) return false;
		if (decoder == null) try {
			// The reader already owns the reservation. Do not charge it twice inside the codec.
			var opened = new PngRowDecoder(input, owner.spec.options(), decoderBytes, metadataBytes);
			if (closed || !owner.valid) {
				opened.close();
				if (!closed) reject(new StateError("PNG row source was revoked during preparation."));
				return false;
			}
			decoder = opened;
			var actual = decoder.spec, expected = owner.spec;
			if (actual.width != expected.width || actual.height != expected.height || actual.byteLength != expected.byteLength
				|| decoder.scratchBytes != decoderBytes || actual.premultipliedAlpha != expected.premultipliedAlpha)
				throw new StateError("Reloaded PNG layout differs from the published source.");
		} catch (error:Dynamic) { reject(error); return false; }
		return true;
	}
	public function readRows(row:Int, count:Int, destination:Bytes):Void {
		if (!ready) throw new StateError("PNG row reader is not ready.");
		try decoder.readRows(row, count, destination) catch (error:Dynamic) { reject(error); throw error; }
	}
	function reject(error:Dynamic):Void { failure = error; close(); }
	public function close():Void {
		if (closed) return;
		closed = true;
		if (reservation != null) { reservation.release(); reservation = null; }
		if (decoder != null) { decoder.close(); decoder = null; input = null; }
		if (input != null) { var old = input; input = null; old.close(); }
	}
}
