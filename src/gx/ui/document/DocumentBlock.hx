package gx.ui.document;

import gx.display.DisplayObject;
import gx.text.RichTextFormat;
import gx.text.engine.TextFormattedSlice;

/** A bounded presentation fragment. Text and selection survive renderer recycling. */
class DocumentBlock {
	public var text:String;
	public var format:RichTextFormat;
	public var slices:Array<TextFormattedSlice>;
	/** Plain-text separator after this fragment; empty for continuation fragments. */
	public var separator:String = "\n";
	public var gap:Float = 8;
	public var padding:Float = 0;
	public var background:Null<Int>;
	public var backgroundRadius:Float = 0;
	public var widthFraction:Float = 1;
	public var alignRight:Bool = false;
	/** Optional object renderer, created only while visible and disposed when recycled. */
	public var objectFactory:Void->DisplayObject;
	/** Optional overlay, anchored to this fragment, which does not consume text layout space. */
	public var decorationFactory:Void->DisplayObject;
	public var decorationX:Float = 0;
	public var decorationY:Float = 0;
	public var decorationAlignRight:Bool = true;
	public var estimatedHeight:Float = 32;
	public function new(text:String, format:RichTextFormat, ?slices:Array<TextFormattedSlice>) {
		this.text = text;
		this.format = format;
		this.slices = slices == null ? [] : slices;
	}
}
