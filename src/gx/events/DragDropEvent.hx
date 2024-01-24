package gx.events;

/**
 * Normalized drag/drop payload event.
 */
class DragDropEvent extends Event
{
	/** Generic drop event type. */
	public static inline var DROP:EventType<DragDropEvent> = "drop";

	/** Dropped files. */
	public var files(default, null):Array<DragDropFile>;

	/** Dropped HTML payload when available. */
	public var html(default, null):String;

	/** Original native host payload when the platform exposes one. */
	public var nativeData(default, null):Dynamic;

	/** Dropped plain-text payload when available. */
	public var text(default, null):String;

	/** Dropped URI list payload when available. */
	public var uriList(default, null):Array<String>;

	/**
	 * Creates a drag/drop event.
	 *
	 * @param type Event type, usually {@link DROP}.
	 * @param files Dropped files.
	 * @param text Dropped plain text when available.
	 * @param html Dropped HTML when available.
	 * @param uriList Dropped URI list when available.
	 * @param nativeData Original native host payload when available.
	 */
	public function new(type:String = DROP, ?files:Array<DragDropFile>, ?text:String, ?html:String, ?uriList:Array<String>, nativeData:Dynamic = null)
	{
		super(type);
		this.files = files != null ? files.copy() : [];
		this.text = text;
		this.html = html;
		this.uriList = uriList != null ? uriList.copy() : [];
		this.nativeData = nativeData;
	}

	/** Whether the event contains at least one file. */
	public var hasFiles(get, never):Bool;

	/** Whether the event contains HTML text. */
	public var hasHtml(get, never):Bool;

	/** Whether the event contains plain text. */
	public var hasText(get, never):Bool;

	/** Whether the event contains a URI list. */
	public var hasUriList(get, never):Bool;

	/** File paths extracted from {@link files}. */
	public var paths(get, never):Array<String>;

	/** First dropped file, or `null` when no files were dropped. */
	public var primaryFile(get, never):DragDropFile;

	private function get_hasFiles():Bool
	{
		return files != null && files.length > 0;
	}

	private function get_hasHtml():Bool
	{
		return html != null && html.length > 0;
	}

	private function get_hasText():Bool
	{
		return text != null && text.length > 0;
	}

	private function get_hasUriList():Bool
	{
		return uriList != null && uriList.length > 0;
	}

	private function get_paths():Array<String>
	{
		var result:Array<String> = [];
		if (files == null) return result;

		for (file in files)
		{
			if (file == null || file.path == null || file.path.length == 0) continue;
			result.push(file.path);
		}
		return result;
	}

	private function get_primaryFile():DragDropFile
	{
		return files != null && files.length > 0 ? files[0] : null;
	}
}
