package gx.events;

/**
 * Legacy file-drop event preserved for compatibility with older file-only host APIs.
 */
class FileDropEvent extends DragDropEvent
{
	/** File-drop event type. */
	public static inline var DROP_FILE:EventType<FileDropEvent> = "dropFile";

	/** Primary dropped file path. */
	public var path(default, null):String;

	/**
	 * Creates a file-drop event.
	 *
	 * @param path Primary dropped file path.
	 * @param files Full normalized dropped file list.
	 * @param nativeData Original native host payload when available.
	 */
	public function new(path:String, ?files:Array<DragDropFile>, nativeData:Dynamic = null)
	{
		super(DROP_FILE, files, null, null, null, nativeData);
		this.path = path;
	}
}
