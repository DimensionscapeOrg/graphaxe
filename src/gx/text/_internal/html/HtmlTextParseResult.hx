package gx.text._internal.html;

import gx.text.engine.TextFormattedSlice;

class HtmlTextParseResult {
	public var text(default, null):String;
	public var slices(default, null):Array<TextFormattedSlice>;

	public function new(text:String, slices:Array<TextFormattedSlice>) {
		this.text = text == null ? "" : text;
		this.slices = slices == null ? [] : slices;
	}
}
