package gx.text.engine;

import gx.text.RichTextFormat;

final class TextParagraph {
	public var startIndex:Int;
	public var length:Int;
	public var visibleLength:Int;
	public var text:String;
	public var runs:Array<GlyphRun>;
	public var hasExplicitBreak:Bool;
	public var format:RichTextFormat;

	public inline function new(startIndex:Int, length:Int, visibleLength:Int, text:String, runs:Array<GlyphRun>, hasExplicitBreak:Bool, format:RichTextFormat) {
		this.startIndex = startIndex;
		this.length = length;
		this.visibleLength = visibleLength;
		this.text = text;
		this.runs = runs == null ? [] : runs;
		this.hasExplicitBreak = hasExplicitBreak;
		this.format = format;
	}
}
