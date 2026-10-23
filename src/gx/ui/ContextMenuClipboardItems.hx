package gx.ui;

/** Which built-in text actions are included. Availability still depends on the selection and editability. */
class ContextMenuClipboardItems {
	public var copy = true;
	public var cut = true;
	public var paste = true;
	public var delete = true;
	public var selectAll = true;
	public function new() {}
	public function clone():ContextMenuClipboardItems {
		var result = new ContextMenuClipboardItems();
		result.copy = copy; result.cut = cut; result.paste = paste;
		result.delete = delete; result.selectAll = selectAll;
		return result;
	}
}
