package gx.events;

import gx.textures.TextureResourceChangeType;
import gx.textures.TextureStream;
import gx.textures.TextureStreamEntry;

/**
 * Change event dispatched by {@link TextureStream}.
 *
 * Streams broadcast these events through `TextureStreamEvent.CHANGE` whenever entries are added or removed,
 * demand changes, levels start loading, resident textures change, loads fail, or the whole stream
 * is cleared.
 */
@:allow(gx.textures.TextureStream)
class TextureStreamEvent extends Event
{
	/** Canonical change event type for texture-stream mutations. */
	public static inline var CHANGE:EventType<TextureStreamEvent> = cast Event.CHANGE;

	/** Entry associated with the change, when applicable. */
	public var entry(default, null):TextureStreamEntry;
	/** Stable id of the affected entry, when applicable. */
	public var entryId(default, null):String;
	/** Error payload associated with a failed load, when applicable. */
	public var error(default, null):Dynamic;
	/** Semantic change type. */
	public var changeType(default, null):TextureResourceChangeType;
	/** Level currently being loaded, or `-1` when not applicable. */
	public var loadingLevel(default, null):Int;
	/** Number of entries currently loading after the change. */
	public var loadingCount(default, null):Int;
	/** Previous resident level before the change, or `-1` when none existed. */
	public var previousResidentLevel(default, null):Int;
	/** Active request count after the change. */
	public var requestCount(default, null):Int;
	/** Requested target level after the change, or `-1` when idle. */
	public var requestedLevel(default, null):Int;
	/** Total resident bytes tracked by the stream after the change. */
	public var residentBytes(default, null):Float;
	/** Total resident entry count tracked by the stream after the change. */
	public var residentCount(default, null):Int;
	/** Resident level after the change, or `-1` when none is resident. */
	public var residentLevel(default, null):Int;
	/** Stream that emitted the change. */
	public var stream(default, null):TextureStream;

	/**
	 * Creates a new texture-stream change event.
	 *
	 * Higher-level code normally receives events from {@link TextureStream} rather than
	 * constructing them directly.
	 */
	public function new(stream:TextureStream, changeType:TextureResourceChangeType, ?entry:TextureStreamEntry, previousResidentLevel:Int = -1, ?error:Dynamic,
			type:String = CHANGE)
	{
		super(type);
		this.stream = stream;
		this.changeType = changeType;
		this.entry = entry;
		this.entryId = entry != null ? entry.id : null;
		this.previousResidentLevel = previousResidentLevel;
		this.error = error;
		this.loadingLevel = entry != null ? entry.loadingLevel : -1;
		this.loadingCount = stream != null ? stream.loadingCount : 0;
		this.requestCount = entry != null ? entry.requestCount : 0;
		this.requestedLevel = entry != null ? entry.requestedLevel : -1;
		this.residentCount = stream != null ? stream.residentCount : 0;
		this.residentBytes = stream != null ? stream.residentBytes : 0.0;
		this.residentLevel = entry != null ? entry.residentLevel : -1;
	}
}
