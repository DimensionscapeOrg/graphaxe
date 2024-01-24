package gx.events;

/** Normalized file payload used by drag/drop events. */
class DragDropFile
{
	/** Last-modified timestamp in milliseconds, or a negative value when unavailable. */
	public var lastModified(default, null):Float;

	/** MIME type when available. */
	public var mimeType(default, null):String;

	/** Display file name. */
	public var name(default, null):String;

	/** Original native host file object when the platform exposes one. */
	public var nativeFile(default, null):Dynamic;

	/** Absolute or host-relative file path when available. */
	public var path(default, null):String;

	/** File size in bytes, or a negative value when unavailable. */
	public var size(default, null):Float;

	/**
	 * Creates a normalized drag/drop file payload.
	 *
	 * @param name Display file name.
	 * @param path Absolute or host-relative file path when available.
	 * @param mimeType MIME type when available.
	 * @param size File size in bytes, or a negative value when unavailable.
	 * @param lastModified Last-modified timestamp in milliseconds, or a negative value when unavailable.
	 * @param nativeFile Original native host file object when the platform exposes one.
	 */
	public function new(?name:String, ?path:String, ?mimeType:String, size:Float = -1.0, lastModified:Float = -1.0, nativeFile:Dynamic = null)
	{
		this.name = name;
		this.path = path;
		this.mimeType = mimeType;
		this.size = size;
		this.lastModified = lastModified;
		this.nativeFile = nativeFile;
	}
}
