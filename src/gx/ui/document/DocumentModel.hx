package gx.ui.document;

import gx.text.RichTextFormat;
import gx.text.engine.TextFormattedSlice;
import gx.text._internal.html.HtmlTextParser;

/** Rich document data, independent of display objects. No text renderer sees an unbounded string. */
class DocumentModel {
	public static inline var MAX_FRAGMENT_LENGTH = 1024;
	public var blocks(default, null):Array<DocumentBlock> = [];
	public var heights(default, null) = new DocumentIndex();
	public var anchor:DocumentPosition = {block:0, offset:0};
	public var focus:DocumentPosition = {block:0, offset:0};
	public var changed:Void->Void = () -> {};
	var updateDepth = 0;
	var dirty = false;
	public function new() {}
	public function beginUpdate():Void updateDepth++;
	public function endUpdate():Void { if (updateDepth > 0) updateDepth--; notify(); }
	function notify():Void { if (updateDepth == 0 && dirty) { dirty = false; changed(); } }
	public function append(block:DocumentBlock):Int {
		if (block.objectFactory == null && block.text.length > MAX_FRAGMENT_LENGTH)
			throw new gx.errors.ArgumentError("Use appendText or appendHtml to split large text into bounded fragments.");
		var index = blocks.length;
		blocks.push(block);
		heights.append(Math.max(1, block.estimatedHeight + block.gap));
		dirty = true; notify();
		return index;
	}
	public function truncate(count:Int):Void {
		count = Std.int(Math.max(0, Math.min(count, blocks.length)));
		blocks.resize(count); heights.truncate(count);
		anchor = clamp(anchor); focus = clamp(focus);
		dirty = true; notify();
	}
	/**
		Replaces `count` blocks at `index` with `inserted`, e.g. to expand or collapse a section in place.
		The view re-measures the new blocks; positions after the range move with it. O(n) in the block count.
	**/
	public function splice(index:Int, count:Int, ?inserted:Array<DocumentBlock>):Void {
		index = Std.int(Math.max(0, Math.min(index, blocks.length)));
		count = Std.int(Math.max(0, Math.min(count, blocks.length - index)));
		if (inserted == null) inserted = [];
		for (block in inserted)
			if (block.objectFactory == null && block.text.length > MAX_FRAGMENT_LENGTH)
				throw new gx.errors.ArgumentError("Split large text into bounded fragments first, e.g. with appendText on a scratch model.");
		blocks = blocks.slice(0, index).concat(inserted).concat(blocks.slice(index + count));
		heights.splice(index, count, [for (block in inserted) Math.max(1, block.estimatedHeight + block.gap)]);
		var delta = inserted.length - count;
		function shift(p:DocumentPosition):DocumentPosition
			return p.block >= index + count ? {block:p.block + delta, offset:p.offset} : p.block >= index ? {block:index, offset:0} : p;
		anchor = clamp(shift(anchor)); focus = clamp(shift(focus));
		dirty = true; notify();
	}
	public function clear():Void { truncate(0); }
	public function clamp(p:DocumentPosition):DocumentPosition {
		if (blocks.length == 0) return {block:0, offset:0};
		var b = Std.int(Math.max(0, Math.min(blocks.length - 1, p.block)));
		return {block:b, offset:Std.int(Math.max(0, Math.min(blocks[b].text.length, p.offset)))};
	}
	public static function compare(a:DocumentPosition, b:DocumentPosition):Int
		return a.block == b.block ? a.offset - b.offset : a.block - b.block;
	public function select(a:DocumentPosition, b:DocumentPosition):Void { anchor = clamp(a); focus = clamp(b); }
	/** Word or logical-line range; continuation fragments do not introduce selection boundaries. */
	public function selectionRange(position:DocumentPosition, line:Bool):{start:DocumentPosition, end:DocumentPosition} {
		var p = clamp(position);
		if (blocks.length == 0) return {start:p, end:p};
		var text = blocks[p.block].text;
		var index = Std.int(Math.max(0, Math.min(text.length - 1, p.offset)));
		var range = gx.text._internal.TextSelection.range(text, index, line);
		var start:DocumentPosition = {block:p.block, offset:range.start};
		var end:DocumentPosition = {block:p.block, offset:range.end};
		if (gx.text._internal.TextSelection.isNewline(text.charAt(index))) return {start:start, end:end};
		var delimiter = gx.text._internal.TextSelection.isDelimiter(text.charAt(index), line);
		while (start.offset == 0 && start.block > 0 && blocks[start.block - 1].separator == "" && blocks[start.block - 1].objectFactory == null) {
			text = blocks[start.block - 1].text;
			if (text.length > 0 && (gx.text._internal.TextSelection.isNewline(text.charAt(text.length - 1))
				|| gx.text._internal.TextSelection.isDelimiter(text.charAt(text.length - 1), line) != delimiter)) break;
			range = gx.text._internal.TextSelection.range(text, text.length - 1, line);
			start = {block:start.block - 1, offset:range.start};
		}
		while (end.offset == blocks[end.block].text.length && end.block + 1 < blocks.length && blocks[end.block].separator == ""
			&& blocks[end.block + 1].objectFactory == null) {
			text = blocks[end.block + 1].text;
			if (text.length > 0 && (gx.text._internal.TextSelection.isNewline(text.charAt(0))
				|| gx.text._internal.TextSelection.isDelimiter(text.charAt(0), line) != delimiter)) break;
			range = gx.text._internal.TextSelection.range(text, 0, line);
			end = {block:end.block + 1, offset:range.end};
		}
		return {start:start, end:end};
	}
	public function selectAll():Void {
		anchor = {block:0, offset:0};
		focus = blocks.length == 0 ? anchor : {block:blocks.length - 1, offset:blocks[blocks.length - 1].text.length};
	}
	public function selectedText():String {
		if (blocks.length == 0) return "";
		var a = anchor, b = focus;
		if (compare(a, b) > 0) { a = focus; b = anchor; }
		var result = new StringBuf();
		for (i in a.block...b.block + 1) {
			var block = blocks[i];
			result.add(block.text.substring(i == a.block ? a.offset : 0, i == b.block ? b.offset : block.text.length));
			if (i < b.block) result.add(block.separator);
		}
		return result.toString();
	}
	/** Uses Graphaxe's existing HTML parser, retaining styles and hyperlinks across fragment boundaries. */
	public function appendHtml(html:String, format:RichTextFormat, ?style:DocumentBlock->Void):Int {
		var parsed = HtmlTextParser.parse(normalizeLineEndings(html), true, null, format);
		return appendFormatted(parsed.text, parsed.slices, format, style);
	}
	public function appendText(text:String, format:RichTextFormat, ?style:DocumentBlock->Void):Int
		return appendFormatted(normalizeLineEndings(text), [], format, style);
	/** Match RichTextField indexing on Windows line endings before splitting or formatting. */
	public static function normalizeLineEndings(text:String):String {
		if (text == null) return "";
		return text.indexOf("\r") < 0 ? text : StringTools.replace(StringTools.replace(text, "\r\n", "\n"), "\r", "\n");
	}
	function appendFormatted(text:String, slices:Array<TextFormattedSlice>, format:RichTextFormat, style:DocumentBlock->Void):Int {
		beginUpdate();
		var first = blocks.length;
		var start = 0, sliceIndex = 0, sliceStart = 0;
		do {
			var end = Std.int(Math.min(text.length, start + MAX_FRAGMENT_LENGTH));
			if (end < text.length) {
				// Prefer a paragraph/line boundary. Hard bounds also cover huge unbroken output.
				var window = text.substring(start, end);
				var boundary = start + window.lastIndexOf("\n");
				if (boundary >= start + Std.int(MAX_FRAGMENT_LENGTH / 2)) end = boundary + 1;
				else {
					boundary = start + window.lastIndexOf(" ");
					if (boundary >= start + Std.int(MAX_FRAGMENT_LENGTH / 2)) end = boundary + 1;
				}
				var code = text.charCodeAt(end - 1);
				if (code >= 0xD800 && code <= 0xDBFF) end--;
			}
			var partSlices:Array<TextFormattedSlice> = [];
			while (sliceIndex < slices.length && sliceStart < end) {
				var slice = slices[sliceIndex], sliceEnd = sliceStart + slice.text.length;
				if (sliceEnd > start) partSlices.push(new TextFormattedSlice(text.substring(Std.int(Math.max(start, sliceStart)), Std.int(Math.min(end, sliceEnd))), slice.format));
				if (sliceEnd > end) break;
				sliceStart = sliceEnd; sliceIndex++;
			}
			var block = new DocumentBlock(text.substring(start, end), format, partSlices);
			if (style != null) style(block);
			if (end < text.length) { block.separator = ""; block.gap = 0; }
			block.estimatedHeight = Math.max(24, Math.ceil(block.text.length / 80) * 20) + block.padding * 2;
			append(block);
			start = end;
		} while (start < text.length);
		endUpdate();
		return first;
	}
}
