package gx.text.engine;

import gx.text.RichTextFormat;

class TextFormattedSlice {
	public var text:String;
	public var format:RichTextFormat;
	public var attachment:Null<TextInlineAttachment>;
	public var resolvedFormat:Bool;

	public function new(text:String, format:RichTextFormat, ?attachment:TextInlineAttachment, resolvedFormat:Bool = false) {
		this.text = text;
		this.format = format;
		this.attachment = attachment;
		this.resolvedFormat = resolvedFormat;
	}
}
