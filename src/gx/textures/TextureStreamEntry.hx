package gx.textures;

/**
 * Stable logical texture entry tracked by a {@link TextureStream}.
 *
 * Entries keep one published `Texture` handle alive while the stream loads, upgrades, and evicts
 * backing texture levels over time.
 */
@:allow(gx.textures.TextureStream)
class TextureStreamEntry
{
	/** Whether this entry still belongs to a live stream. */
	public var available(default, null):Bool = true;
	/** Logical texture height the entry expects once a resident level is available. */
	public var logicalHeight(default, null):Float;
	/** Logical texture width the entry expects once a resident level is available. */
	public var logicalWidth(default, null):Float;
	/** Stable dictionary-style id used to address the entry inside the stream. */
	public var id(default, null):String;
	/** Dense zero-based index assigned by the stream, or `-1` after removal. */
	public var index(default, null):Int = -1;
	/** Whether the entry is currently loading a new source level. */
	public var loading(default, null):Bool = false;
	/** Level currently being loaded, or `-1` when idle. */
	public var loadingLevel(default, null):Int = -1;
	/** Last load error captured for this entry, when any. */
	public var lastError(default, null):Dynamic;
	/** Last selected load path; distinguishes bounded strips from whole-payload compatibility. */
	public var loadPath(default, null):String;
	/** Why an opted-in PNG row load used whole-image compatibility; null for a selected row path. */
	public var fallbackReason(default, null):String;
	/** Number of registered source levels available for this entry. */
	public var levelCount(get, never):Int;
	/** Prefetch target level, or `-1` when no prefetch is pending. */
	public var prefetchLevel(default, null):Int = -1;
	/** Stable published texture handle returned by the stream. */
	public var texture(default, null):Texture;
	/** Number of active requests currently keeping the entry hot. */
	public var requestCount(default, null):Int = 0;
	/** Finest requested level currently demanded by active callers, or `-1` when idle. */
	public var requestedLevel(default, null):Int = -1;
	/** Whether the entry currently has a resident level bound to its published texture. */
	public var resident(default, null):Bool = false;
	/** Estimated resident byte cost for the currently bound level. */
	public var residentBytes(default, null):Float = 0.0;
	/** Currently resident source level, or `-1` when no level is resident. */
	public var residentLevel(default, null):Int = -1;
	/** Monotonic revision incremented whenever the published texture resolves differently. */
	public var revision(default, null):Int = 0;
	/** Owning stream, or `null` after removal. */
	public var stream(default, null):TextureStream;

	private var lastTouchTick:Int = 0;
	private var loadingToken:Int = 0;
	private var residentOwner:Texture;
	private var residentUpload:gx.textures.TextureUploadQueue.TextureUploadTicket;
	private var residentLease:gx.assets._internal.AssetTextureLease;
	private var sourceLevels:Array<Int> = [];

	/**
	 * Creates a new texture-stream entry.
	 *
	 * Higher-level code normally receives entries from {@link TextureStream} rather than
	 * constructing them directly.
	 */
	private function new(stream:TextureStream, id:String, texture:Texture, logicalWidth:Float, logicalHeight:Float)
	{
		this.stream = stream;
		this.id = id;
		this.texture = texture;
		this.logicalWidth = logicalWidth;
		this.logicalHeight = logicalHeight;
	}

	/** Returns the registered source levels in ascending detail order (`0` is highest detail). */
	public function getLevels():Array<Int>
	{
		return sourceLevels.copy();
	}

	/** Requests the entry and returns the stable published texture handle immediately. */
	public function request(level:Int = -1):Texture
	{
		return stream != null ? stream.request(id, level) : texture;
	}

	/** Starts an opportunistic prefetch and returns the stable published texture handle. */
	public function prefetch(level:Int = -1):Texture
	{
		return stream != null ? stream.prefetch(id, level) : texture;
	}

	/** Releases one active request and returns the remaining request count. */
	public function release():Int
	{
		return stream != null ? stream.release(id) : 0;
	}

	/** Evicts the entry's current resident level when possible. */
	public function evict():Bool
	{
		return stream != null && stream.evict(id);
	}

	private function get_levelCount():Int
	{
		return sourceLevels.length;
	}

	private function __detach():Void
	{
		available = false;
		index = -1;
		stream = null;
		texture = null;
		sourceLevels = [];
		residentOwner = null;
		lastError = null;
		lastTouchTick = 0;
		loadingToken = 0;
	}
}
