package gx._internal.lime.audio;

#if (lime_cffi && lime_vorbis)
import haxe.io.Bytes;
import lime.media.vorbis.VorbisFile;

/**
	Reads PCM frames from a streamed Ogg Vorbis clip for `Sound.readFrames` (spectrum displays and the like), on the main
	thread. A streamed clip's own decoder belongs to its playback, so this one opens the file again.

	Requests usually follow playback: each starts a little after the last. The reader decodes forward from where it is
	and keeps the most recent `HISTORY` frames, so a request that overlaps the previous one (a high frame rate) is copied
	from memory; only a jump backwards past the history, or more than `MAX_SKIP` frames ahead, seeks. Nothing is allocated
	per request.
**/
@:dox(hide)
class LimeStreamReader
{
	static inline final HISTORY = 8192;
	static inline final MAX_SKIP = 44100;
	static inline final CHUNK_BYTES = 4096;

	final file:VorbisFile;
	final channels:Int;
	/** Decoded frames, interleaved, as a ring: frame `f` is at `(f % HISTORY) * channels`. **/
	final ring:haxe.ds.Vector<Float>;
	final chunk:Bytes = Bytes.alloc(CHUNK_BYTES);
	/** The ring holds frames `[start, end)`; `end` is where the decoder is. **/
	var start:Int = 0;
	var end:Int = 0;
	var exhausted:Bool = false;

	public static function open(path:String, channels:Int):LimeStreamReader
	{
		if (path == null || channels <= 0) return null;
		var file = try VorbisFile.fromFile(path) catch (_:Dynamic) null;
		if (file == null) return null;
		var info = file.info();
		if (info == null || info.channels != channels)
		{
			file.clear();
			return null;
		}
		return new LimeStreamReader(file, channels);
	}

	function new(file:VorbisFile, channels:Int)
	{
		this.file = file;
		this.channels = channels;
		ring = new haxe.ds.Vector(HISTORY * channels);
	}

	/** Reads up to `frameCount` frames from `startFrame` into `out` as floats in [-1, 1]; the frames read. **/
	public function read(startFrame:Int, frameCount:Int, out:haxe.ds.Vector<Float>):Int
	{
		var limit = Std.int(out.length / channels);
		if (frameCount > limit) frameCount = limit;
		if (frameCount > HISTORY) frameCount = HISTORY;
		if (frameCount <= 0) return 0;
		var stop = startFrame + frameCount;
		if (startFrame < start || startFrame > end + MAX_SKIP) seek(startFrame);
		while (end < stop && !exhausted) decode();
		// Frames before `start` were dropped while decoding past them: a skip longer than the history
		if (startFrame < start) startFrame = start;
		if (stop > end) stop = end;
		var frames = stop - startFrame;
		if (frames <= 0) return 0;
		var i = 0;
		for (f in startFrame...stop)
		{
			var at = (f % HISTORY) * channels;
			for (c in 0...channels) out[i++] = ring[at + c];
		}
		return frames;
	}

	function seek(frame:Int):Void
	{
		file.pcmSeek(haxe.Int64.ofInt(frame));
		start = end = frame;
		exhausted = false;
	}

	/** Decodes one chunk onto the ring, dropping the oldest frames past `HISTORY`. **/
	function decode():Void
	{
		var bytes = file.read(chunk, 0, CHUNK_BYTES, false, 2, true);
		if (bytes <= 0)
		{
			exhausted = true;
			return;
		}
		var frames = Std.int(bytes / (2 * channels));
		var o = 0;
		for (_ in 0...frames)
		{
			var at = (end % HISTORY) * channels;
			for (c in 0...channels)
			{
				var v = chunk.get(o) | (chunk.get(o + 1) << 8);
				ring[at + c] = (v >= 32768 ? v - 65536 : v) / 32768.0;
				o += 2;
			}
			end++;
		}
		if (end - start > HISTORY) start = end - HISTORY;
	}

	public function dispose():Void
	{
		file.clear();
	}
}
#end
