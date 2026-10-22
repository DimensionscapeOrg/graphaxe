package gx.textures;

import gx.assets.IAssetByteSource;
import gx.assets.PackedTextureVariantFamily;
import gx.errors.ArgumentError;
import gx.errors.StateError;
import gx.rendering.ITextureUploadContext;
import gx.rendering.ITextureUploadSession;
import gx.rendering.TextureUploadSpec;
import haxe.io.Bytes;
import gx.textures._internal.PngHeader;
import gx.textures._internal.BackgroundPngRowReader;

/**
 * Explicit shared source/upload owner. One reusable strip buffer, aggregate byte limits and
 * bounded per-step work. GraphaxeRuntime advances its lazily created instance before rendering.
 * Does not choose detail levels, batch assets, spawn workers, or promise driver latency bounds.
 */
class TextureUploadQueue
{
	public var stagingBytes(default, null):Int;
	public var uploadBytesPerStep(default, null):Int;
	public var maxResidentBytes(default, null):Int;
	public var maxEntries(default, null):Int;
	public var metadataBytes(default, null):Int;
	/** Aggregate PNG decoder reservations, separate from the shared upload buffer. */
	public var maxDecoderBytes(default, null):Int;
	/** Shared with reload recipes. Can also be supplied to multiple explicit queues. */
	public var decoderBudget(default, null):TextureDecoderBudget;
	public var peakDecoderBytes(get, never):Int;
	private function get_peakDecoderBytes():Int return decoderBudget.peakReservedBytes;
	public var decoderAllocatedBytes(get, never):Int;
	private function get_decoderAllocatedBytes():Int {
		return decoderBudget.reservedBytes;
	}
	/** Reserved by pending jobs, including storage not allocated yet. */
	public var pendingBytes(default, null):Int = 0;
	/** Completed GPU allocations still owned by tickets, including pending retirement. */
	public var residentBytes(default, null):Int = 0;
	public var lastUploadedBytes(default, null):Int = 0;
	public var uploadedBytes(default, null):Float = 0;
	/** Startup work is bounded separately from uploaded bytes; a busy decoder budget only yields. */
	public var maxDecoderStartsPerStep(default, null):Int;
	public var lastDecoderStarts(default, null):Int = 0;
	public var waitingDecoderCount(get, never):Int;
	private function get_waitingDecoderCount():Int {
		var count = 0;
		for (ticket in entries) if (ticket.pngInfo != null && ticket.png == null && ticket.backgroundPng == null && !ticket.ready && !ticket.cancelled) count++;
		return count;
	}
	public var peakStagingBytes(default, null):Int = 0;
	public var stagingAllocatedBytes(get, never):Int;
	private function get_stagingAllocatedBytes():Int return buffer != null ? buffer.length : 0;
	private var contextProvider:Void->ITextureUploadContext;
	private var renderActive:Void->Bool;
	private var activate:Void->Void;
	private var entries:Array<TextureUploadTicket> = [];
	private var buffer:Bytes;
	private var cursor:Int = 0;
	private var disposed:Bool = false;
	private var stepping:Bool = false;
	private var pngExecutor:ITextureWorkExecutor;
	private var workerStripBytes:Int;

	public function new(contextProvider:Void->ITextureUploadContext, ?renderActive:Void->Bool, ?activate:Void->Void,
			stagingBytes:Int = 262144, uploadBytesPerStep:Int = 262144, maxResidentBytes:Int = 134217728,
			maxEntries:Int = 256, metadataBytes:Int = 65536, maxDecoderBytes:Int = 1048576, ?decoderBudget:TextureDecoderBudget,
			maxDecoderStartsPerStep:Int = 1, ?pngExecutor:ITextureWorkExecutor, workerStripBytes:Int = 65536)
	{
		if (contextProvider == null || stagingBytes < 4 || uploadBytesPerStep < 4 || maxResidentBytes < 4
			|| maxEntries <= 0 || metadataBytes < 104 || maxDecoderBytes < 0 || maxDecoderStartsPerStep < 1 || workerStripBytes < 4)
			throw new ArgumentError("Invalid texture upload queue limits.");
		this.contextProvider = contextProvider; this.renderActive = renderActive; this.activate = activate;
		this.stagingBytes = stagingBytes; this.uploadBytesPerStep = uploadBytesPerStep;
		this.maxResidentBytes = maxResidentBytes; this.maxEntries = maxEntries; this.metadataBytes = metadataBytes;
		this.decoderBudget = decoderBudget != null ? decoderBudget : new TextureDecoderBudget(maxDecoderBytes);
		this.maxDecoderBytes = this.decoderBudget.limit;
		this.maxDecoderStartsPerStep = maxDecoderStartsPerStep;
		this.pngExecutor = pngExecutor; this.workerStripBytes = workerStripBytes;
	}

	/**
	 * Takes ownership of input on every path. Native RGB8/RGBA8 PNG rows, with chunk CRC/zlib
	 * validation before publication. Capability misses throw PngRowUnsupported; corruption fails
	 * the job, never silently retries a permissive decoder. Does not change eager Texture APIs.
	 * Optional reopen enables bounded array reloads using this queue's shared decoder allowance.
	 * Registration probes only IHDR; startup is deferred/paced and waits on temporarily busy memory.
	 * Unsupported pre-IDAT features reach onError asynchronously before GPU upload.
	 */
	public function enqueuePng(source:IAssetByteSource, options:TextureOptions,
			onComplete:TextureUploadTicket->Void, onError:Dynamic->Void, ?onLost:Void->Void,
			?reopen:(IAssetByteSource->Void, Dynamic->Void)->Void):TextureUploadTicket {
		var input:PngUploadInput = null;
		try {
			if (disposed || entries.length >= maxEntries) throw new StateError("Texture upload queue is closed or full.");
			if (source == null) throw new ArgumentError("PNG uploads require an input.");
			input = new PngUploadInput(source);
			var description = PngHeader.read(input, options, maxDecoderBytes);
			if (disposed || entries.length >= maxEntries) throw new StateError("Texture upload queue was closed or filled during PNG preparation.");
			var spec = description.spec;
			if (spec.rowBytes > Math.min(stagingBytes, uploadBytesPerStep))
				throw new gx.textures.PngRowDecoder.PngRowUnsupported("One PNG row exceeds the staging/upload budget.");
			if (spec.byteLength > maxResidentBytes - residentBytes - pendingBytes)
				throw new StateError("PNG upload reservation exceeds the shared GPU budget.");
			var ticket = new TextureUploadTicket(input, null, 0, spec, onComplete, onError, onLost);
			ticket.pngInfo = description; ticket.pngInput = input;
			// Worker output and owner upload strips are independent bounded buffers. A small
			// per-frame upload must not force one native job per row; consumption may be partial.
			var strip = Std.int(Math.min(spec.byteLength, workerStripBytes));
			strip -= strip % spec.rowBytes;
			if (TextureWorkExecutor.supported && pngExecutor != null && input.workerSafe && strip >= spec.rowBytes
				&& description.scratchBytes <= maxDecoderBytes - strip) ticket.workerStripBytes = strip;
			if (reopen != null) ticket.rowSource = new PngTextureRowSource(spec, description.scratchBytes, decoderBudget, reopen,
				function() return ticket.ready && !ticket.cancelled, metadataBytes, pngExecutor, workerStripBytes);
			entries.push(ticket); pendingBytes += spec.byteLength;
			return ticket;
		} catch (error:Dynamic) {
			if (input != null) input.close(); else if (source != null) source.close();
			throw error;
		}
	}

	/**
	 * Takes ownership of source on every path, including failure. Requires a truly streaming source
	 * and non-supercompressed RGBA8/BC7/ASTC KTX2. Metadata is bounded separately from staging. One
	 * selected mip is uploaded without allocating its full payload. No GL calls occur here.
	 * Optional reopen supplies independent streaming inputs for later bounded array promotion.
	 * The immutable recipe is automatically revoked when this ticket is cancelled or lost.
	 */
	public function enqueueKtx2(source:IAssetByteSource, level:Int, options:TextureOptions,
			onComplete:TextureUploadTicket->Void, onError:Dynamic->Void, ?onLost:Void->Void,
			logicalWidth:Float = 0, logicalHeight:Float = 0,
			?reopen:(IAssetByteSource->Void,Dynamic->Void)->Void):TextureUploadTicket
	{
		var reader:Ktx2Reader;
		try
		{
			if (disposed || entries.length >= maxEntries || source == null || !source.streaming)
				throw new StateError("Texture upload queue is closed/full or the source cannot stream.");
			reader = new Ktx2Reader(source, metadataBytes);
		}
		catch (error:Dynamic) { if (source != null) source.close(); throw error; }
		return enqueueParsedKtx2(source, reader, level, options, onComplete, onError, onLost, logicalWidth, logicalHeight,reopen);
	}

	@:allow(gx.textures.TextureStream)
	private function enqueueParsedKtx2(source:IAssetByteSource, reader:Ktx2Reader, level:Int, options:TextureOptions,
			onComplete:TextureUploadTicket->Void, onError:Dynamic->Void, onLost:Void->Void,
			logicalWidth:Float, logicalHeight:Float,?reopen:(IAssetByteSource->Void,Dynamic->Void)->Void):TextureUploadTicket
	{
		try
		{
			if (disposed || entries.length >= maxEntries) throw new StateError("Texture upload queue is closed or full.");
			if (source == null || !source.streaming) throw new StateError("Bounded uploads require a streaming source.");
			var info = reader.level(level);
			var resolved = options != null ? options.clone() : new TextureOptions();
			resolved.premultipliedAlpha = reader.premultipliedAlpha;
			if (logicalWidth <= 0) logicalWidth = reader.width / resolved.scale;
			if (logicalHeight <= 0) logicalHeight = reader.height / resolved.scale;
			if (!Math.isFinite(logicalWidth) || !Math.isFinite(logicalHeight) || logicalWidth <= 0 || logicalHeight <= 0)
				throw new ArgumentError("Upload logical dimensions must be finite and positive.");
			resolved.scale = info.width / logicalWidth;
			if (Math.abs(info.height / resolved.scale - logicalHeight) > 0.0001)
				throw new StateError("KTX2 mip cannot preserve logical aspect ratio at this resolution.");
			var spec = new TextureUploadSpec(info.width, info.height, resolved, reader.family, reader.internalFormat);
			if (spec.rowBytes > Math.min(stagingBytes, uploadBytesPerStep))
				throw new StateError("One texture pixel/block row exceeds the staging/upload budget.");
			if (spec.byteLength > maxResidentBytes - residentBytes - pendingBytes)
				throw new StateError("Texture upload reservation exceeds the shared GPU budget.");
			var ticket = new TextureUploadTicket(source, reader, level, spec, onComplete, onError, onLost);
			if(reopen!=null)ticket.rowSource=new Ktx2TextureRowSource(spec,level,reopen,
				function()return ticket.ready && !ticket.cancelled,metadataBytes);
			entries.push(ticket); pendingBytes += spec.byteLength; return ticket;
		}
		catch (error:Dynamic) { if (source != null) source.close(); throw error; }
	}

	/** Metadata-only selection check. Explicit enqueue reports unsupported contexts on advance. */
	public function supportsUpload(spec:TextureUploadSpec):Bool
	{
		var context = contextProvider();
		return !disposed && context != null && context.supportsTextureUpload(spec);
	}

	/**
	 * Advances at most eight runnable entries, sharing one byte budget. Waiting scans are bounded
	 * by maxEntries; decoder startups have their own limit. Allocation takes a separate step.
	 * Zero work inside rendering; reentrant calls are rejected. Returns submitted texel bytes.
	 */
	public function advance():Int
	{
		if (disposed || (renderActive != null && renderActive())) return 0;
		if (stepping) throw new StateError("Reentrant texture upload queue advance.");
		var context = contextProvider();
		if (context != null && context.isFrameActive()) return 0;
		stepping = true;
		try { advanceInternal(context); stepping = false; }
		catch (error:Dynamic) { stepping = false; throw error; }
		return lastUploadedBytes;
	}

	private function advanceInternal(context:ITextureUploadContext):Void
	{
		lastUploadedBytes = 0; lastDecoderStarts = 0;
		if (entries.length == 0) { buffer = null; return; }
		if (activate != null) activate();
		if (context != null) context.prepareTextureUploads();
		// Check every resident lease before the next draw, not just the work-limited pending set.
		var i = entries.length;
		while (--i >= 0)
		{
			var ticket = entries[i];
			if (ticket.cancelled) { retire(ticket); continue; }
			if (ticket.ready && (ticket.context != context || context == null || context.getTextureGeneration() != ticket.generation))
			{
				var lost = ticket.onLost;
				retire(ticket);
				if (lost != null) lost();
			}
		}
		if (pendingBytes == 0) { buffer = null; return; }
		var scanned = entries.length, work = 8;
		while (scanned-- > 0 && work > 0 && entries.length > 0)
		{
			if (cursor >= entries.length) cursor = 0;
			var ticket = entries[cursor++];
			if (ticket.ready || ticket.cancelled) continue;
			// Waiting entries do not consume the work quota or starve an already active decoder.
			if (context != null && ticket.pngInfo != null && ticket.png == null && ticket.backgroundPng == null
				&& (lastDecoderStarts >= maxDecoderStartsPerStep
				|| ticket.pngInfo.scratchBytes + ticket.workerStripBytes > decoderBudget.availableBytes)) continue;
			work--;
			var completed = false, lost = false;
			try
			{
				if (context == null) throw new StateError("Strip upload capability is unavailable.");
				if (ticket.pngInfo != null && ticket.png == null && ticket.backgroundPng == null) {
					ticket.decoderReservation = decoderBudget.tryReserve(ticket.pngInfo.scratchBytes + ticket.workerStripBytes);
					if (ticket.decoderReservation == null) continue;
					lastDecoderStarts++;
					if (ticket.workerStripBytes > 0) {
						// Transfer exclusive input and reservation before scheduling any CPU work.
						var source = ticket.source, lease = ticket.decoderReservation;
						ticket.source = null; ticket.decoderReservation = null;
						ticket.backgroundPng = new BackgroundPngRowReader(source, ticket.spec, ticket.pngInfo.scratchBytes,
							metadataBytes, lease, pngExecutor, ticket.workerStripBytes);
					} else {
						// The job owns the full frozen reservation before any provider/codec work.
						var opened = new PngRowDecoder(ticket.source, ticket.spec.options(), ticket.pngInfo.scratchBytes, metadataBytes);
						if (ticket.cancelled) { opened.close(); continue; }
						ticket.png = opened; ticket.source = null;
						if (opened.spec.width != ticket.spec.width || opened.spec.height != ticket.spec.height
							|| opened.scratchBytes != ticket.pngInfo.scratchBytes)
							throw new StateError("PNG layout changed while awaiting decoder admission.");
						ticket.sourcePrepared = true;
					}
				}
				if (ticket.backgroundPng != null && !ticket.sourcePrepared) {
					var ready = ticket.backgroundPng.ready, error = ticket.backgroundPng.error;
					// A prefetched-strip error may precede the owner's first readiness poll. Only
					// metadata-stage capability misses may fall back, never post-IDAT decode errors.
					// Read the frozen stage AFTER observing failure: init may finish between polls.
					ticket.sourcePrepared = ticket.backgroundPng.prepared;
					if (error != null) throw error;
					if (!ready) continue;
				}
				if (ticket.session == null)
				{
					ticket.context = context;
					ticket.session = context.beginTextureUpload(ticket.spec);
					ticket.generation = context.getTextureGeneration();
					continue;
				}
				if (ticket.context != context || !ticket.session.valid || context.getTextureGeneration() != ticket.generation)
				{
					lost = true;
					throw new StateError("Texture upload context changed before completion.");
				}
				var stride = ticket.spec.rowBytes;
				var rows = Std.int(Math.min(ticket.spec.rowCount - ticket.session.uploadedRows,
					Math.floor(Math.min(stagingBytes, uploadBytesPerStep - lastUploadedBytes) / stride)));
				if (rows <= 0) continue;
				if (buffer == null) { buffer = Bytes.alloc(stagingBytes); peakStagingBytes = stagingBytes; }
				if (ticket.backgroundPng != null) {
					rows = ticket.backgroundPng.tryReadRows(ticket.session.uploadedRows, rows, buffer);
					if (rows == 0) continue;
				}
				else if (ticket.png != null) ticket.png.readRows(ticket.session.uploadedRows, rows, buffer);
				else ticket.reader.readRows(ticket.level, ticket.session.uploadedRows, rows, buffer);
				ticket.session.uploadRows(buffer, 0, rows);
				lastUploadedBytes += rows * stride; uploadedBytes += rows * stride;
				if (ticket.session.uploadedRows == ticket.spec.rowCount)
				{
					ticket.texture = ticket.session.finish(); ticket.session = null;
					ticket.texture.data.rowSource=ticket.rowSource;
					ticket.closeSource(); ticket.ready = true;
					pendingBytes -= ticket.spec.byteLength; residentBytes += ticket.spec.byteLength;
					completed = true;
				}
			}
			catch (error:Dynamic)
			{
				var cancelled = ticket.cancelled;
				var onLost = ticket.onLost, onError = ticket.onError;
				retire(ticket);
				if (cancelled) continue;
				if (lost && onLost != null) onLost(); else if (onError != null) onError(error);
				continue;
			}
			if (completed && ticket.onComplete != null) ticket.onComplete(ticket);
		}
		if (pendingBytes == 0) buffer = null;
	}

	private function retire(ticket:TextureUploadTicket):Void
	{
		if (ticket.context != null && ticket.context.isFrameActive()) throw new StateError("Retire upload storage outside its owning render scope.");
		if (!entries.remove(ticket)) return;
		ticket.closeSource();
		if (ticket.session != null) { ticket.session.cancel(); ticket.session = null; }
		if (ticket.texture != null) { ticket.texture.dispose(); ticket.texture = null; }
		if (ticket.ready) residentBytes -= ticket.spec.byteLength; else pendingBytes -= ticket.spec.byteLength;
		ticket.cancelled = true;
		ticket.onComplete = null; ticket.onError = null; ticket.onLost = null;
	}

	/** Must be called outside rendering; releases pending and completed allocations owned here. */
	public function dispose():Void
	{
		if (disposed) return;
		if (stepping || (renderActive != null && renderActive())) throw new StateError("Dispose upload queue outside rendering.");
		var context = contextProvider();
		if (context != null && context.isFrameActive()) throw new StateError("Dispose upload queue outside rendering.");
		if (activate != null && entries.length > 0) activate();
		while (entries.length > 0) retire(entries[entries.length - 1]);
		buffer = null; disposed = true;
	}
}

/** Queue-owned GPU lease. cancel revokes publication immediately and defers GPU retirement to a
 * safe step. Active worker input/reservations close after that worker's current read completes. */
@:allow(gx.textures.TextureUploadQueue)
class TextureUploadTicket
{
	public var texture(default, null):Texture;
	public var ready(default, null):Bool = false;
	public var cancelled(default, null):Bool = false;
	public var spec(default, null):TextureUploadSpec;
	/** Initial codec/metadata preparation succeeded; false while PNG startup is pending or failed. */
	public var sourcePrepared(default, null):Bool = false;
	private var source:IAssetByteSource;
	private var reader:Ktx2Reader;
	private var png:PngRowDecoder;
	private var backgroundPng:BackgroundPngRowReader;
	private var workerStripBytes:Int = 0;
	/** Selected CPU execution path. False also covers custom non-transferable sources or a budget
	 * that cannot hold a decoder plus one worker strip. GPU work always remains on the owner. */
	public var backgroundDecode(get, never):Bool;
	private function get_backgroundDecode():Bool return workerStripBytes > 0;
	private var pngInfo:PngHeader;
	private var pngInput:PngUploadInput;
	private var decoderReservation:TextureDecoderBudget.TextureDecoderReservation;
	/** Actual encoded reads for PNG, including metadata/checksums; zero for non-PNG tickets. */
	public var encodedBytesRead(get, never):Float;
	private function get_encodedBytesRead():Float return pngInput != null ? pngInput.readBytes : 0;
	private var level:Int;
	private var session:ITextureUploadSession;
	private var context:ITextureUploadContext;
	private var generation:Int;
	private var rowSource:ITextureRowSource;
	private var onComplete:TextureUploadTicket->Void;
	private var onError:Dynamic->Void;
	private var onLost:Void->Void;
	private function new(source:IAssetByteSource, reader:Ktx2Reader, level:Int, spec:TextureUploadSpec,
			onComplete:TextureUploadTicket->Void, onError:Dynamic->Void, onLost:Void->Void)
	{
		this.source = source; this.reader = reader; this.level = level; this.spec = spec;
		sourcePrepared = reader != null;
		this.onComplete = onComplete; this.onError = onError; this.onLost = onLost;
	}
	private function closeSource():Void {
		if (backgroundPng != null) { backgroundPng.close(); backgroundPng = null; }
		if (png != null) { png.close(); png = null; }
		if (decoderReservation != null) { decoderReservation.release(); decoderReservation = null; }
		pngInfo = null;
		if (source != null) { var previous = source; source = null; reader = null; previous.close(); }
	}
	public function cancel():Void { if (!cancelled) { cancelled = true; closeSource();if(texture!=null)texture.data.__sourceRevoked(); } }
}

/** Counts successful exact reads, including the small admission probe and failed codec startup.
 * Closed wrappers retain only counters, never the underlying file or complete encoded image.
 */
private class PngUploadInput implements IAssetByteSource {
	public var readBytes(get, never):Float;
	public var workerSafe(default, null):Bool;
	var metered:Float = 0;
	#if (target.threaded && !macro)
	var mutex = new sys.thread.Mutex();
	#end
	function get_readBytes():Float {
		#if (target.threaded && !macro)
		mutex.acquire(); var value = metered; mutex.release(); return value;
		#else
		return metered;
		#end
	}
	public var length(get, never):Int;
	public var streaming(get, never):Bool;
	var source:IAssetByteSource;
	var size:Int;
	var streamed:Bool;
	function get_length():Int return size;
	function get_streaming():Bool return streamed;
	public function new(source:IAssetByteSource) {
		this.source = source; size = source.length; streamed = source.streaming;
		workerSafe = Std.isOfType(source, gx.assets.IWorkerAssetByteSource);
	}
	public function readAt(offset:Int, destination:Bytes, at:Int, count:Int):Void {
		if (source == null) throw new StateError("PNG input is closed.");
		source.readAt(offset, destination, at, count);
		#if (target.threaded && !macro)
		mutex.acquire(); metered += count; mutex.release();
		#else
		metered += count;
		#end
	}
	public function close():Void { if (source != null) { var old = source; source = null; old.close(); } }
}
