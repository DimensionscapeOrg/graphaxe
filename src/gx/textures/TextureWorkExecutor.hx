package gx.textures;

import gx.errors.ArgumentError;
import gx.errors.StateError;

/** Bounded adapter over Haxe's standard fixed thread pool. Explicitly owned/shared by the caller;
 * queues and reload recipes borrow it. Not a pool per texture. Unsupported targets never run inline.
 */
class TextureWorkExecutor implements ITextureWorkExecutor {
	public static var supported(get, never):Bool;
	static function get_supported():Bool {
		#if ((cpp || neko) && !macro)
		return true;
		#else
		return false;
		#end
	}
	public var accepting(get, never):Bool;
	public var pending(get, never):Int;
	var closed:Bool = false;
	var count:Int = 0;
	var capacity:Int;
	#if ((cpp || neko) && !macro)
	var mutex = new sys.thread.Mutex();
	var pool:sys.thread.FixedThreadPool;
	#end
	public function new(threads:Int = 1, maxPending:Int = 8) {
		if (threads < 1 || maxPending < threads) throw new ArgumentError("Invalid texture worker limits.");
		capacity = maxPending;
		#if ((cpp || neko) && !macro)
		pool = new sys.thread.FixedThreadPool(threads);
		#else
		throw new StateError("Background texture work is unavailable on this target.");
		#end
	}
	function get_accepting():Bool {
		#if ((cpp || neko) && !macro)
		mutex.acquire(); var value = !closed; mutex.release(); return value;
		#else
		return false;
		#end
	}
	function get_pending():Int {
		#if ((cpp || neko) && !macro)
		mutex.acquire(); var value = count; mutex.release(); return value;
		#else
		return 0;
		#end
	}
	public function submit(work:Void->Void):Bool {
		if (work == null) throw new ArgumentError("Texture work must not be null.");
		#if ((cpp || neko) && !macro)
		mutex.acquire();
		if (closed || count >= capacity) { mutex.release(); return false; }
		count++;
		try pool.run(function() {
			var failure:Dynamic = null;
			try work() catch (error:Dynamic) failure = error;
			mutex.acquire(); count--; mutex.release();
			if (failure != null) throw failure;
		}) catch (error:Dynamic) { count--; mutex.release(); throw error; }
		mutex.release(); return true;
		#else
		return false;
		#end
	}
	/** Nonblocking drain; previously accepted work still executes and releases its resources. */
	public function shutdown():Void {
		#if ((cpp || neko) && !macro)
		mutex.acquire();
		if (!closed) { closed = true; pool.shutdown(); }
		mutex.release();
		#end
	}
}
