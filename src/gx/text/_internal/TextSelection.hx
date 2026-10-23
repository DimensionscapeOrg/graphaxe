package gx.text._internal;

/** Shared word/logical-line boundaries for textfields and virtualized documents. */
class TextSelection {
	public static function isDelimiter(value:String, line:Bool):Bool {
		if (value == null || value.length == 0 || value == "\uFFFC") return true;
		if (line) return value == "\n" || value == "\r";
		return switch value {
			case " ", ".", ",", ";", ":", "!", "?", "(", ")", "[", "]", "{", "}", "<", ">", "/", "\\", "|", "-", "=", "+", "*", "&", "^", "%",
				"$", "#", "@", "~", "`", "'", "\"", "\n", "\r", "\t": true;
			default: false;
		};
	}
	public static inline function isNewline(value:String):Bool return value == "\n" || value == "\r";
	public static function range(value:String, index:Int, line:Bool):{start:Int, end:Int} {
		if (value == null || value.length == 0) return {start:0, end:0};
		index = Std.int(Math.max(0, Math.min(value.length - 1, index)));
		if (isNewline(value.charAt(index))) return {start:index, end:index + 1};
		var delimiter = isDelimiter(value.charAt(index), line), start = index, end = index + 1;
		while (start > 0 && !isNewline(value.charAt(start - 1)) && isDelimiter(value.charAt(start - 1), line) == delimiter) start--;
		while (end < value.length && !isNewline(value.charAt(end)) && isDelimiter(value.charAt(end), line) == delimiter) end++;
		return {start:start, end:end};
	}
}
