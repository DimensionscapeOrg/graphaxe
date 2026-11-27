package gx.text._internal;

import haxe.io.Bytes;

/**
	What a font file says its first face is called, read from a few of its tables without loading it: the name Lime gives
	the face (`lime.text.Font.name`) and FreeType's bold and italic flags (`lime.text.Font.isBold`, `isItalic`). Graphaxe
	knows the system's fonts by these and loads a font only when it is asked for, where it loaded them all, with each
	file whole in memory, to learn their names.

	It follows FreeType 2.14 and Lime's `Font::GetFamilyName` rule for rule, so as to name every face as loading it would:
	a face named otherwise would answer to other names. A file FreeType would refuse for a reason found here gives null;
	one refused for a reason only loading finds is still named, and fails when it is loaded.
**/
@:dox(hide)
class FontFileNames
{
	/** The face's name as Lime gives it: its first full name that is Macintosh or Windows Unicode, else FreeType's family name. Null when it has neither; it may be empty. */
	public final name:Null<String>;

	/** FreeType's `FT_STYLE_FLAG_BOLD`. */
	public final bold:Bool;

	/** FreeType's `FT_STYLE_FLAG_ITALIC`. */
	public final italic:Bool;

	function new(name:Null<String>, bold:Bool, italic:Bool)
	{
		this.name = name;
		this.bold = bold;
		this.italic = italic;
	}

	#if sys
	/** Those of the file at `path`, read in parts of a few kilobytes; null if it can't be read or isn't a font FreeType would open. */
	public static function readFile(path:String):Null<FontFileNames>
	{
		var input:sys.io.FileInput = null;
		try
		{
			var size = sys.FileSystem.stat(path).size;
			input = sys.io.File.read(path, true);
			var file = input;
			var names = read((position, length) ->
			{
				file.seek(position, SeekBegin);
				return file.read(length);
			}, size);
			input.close();
			return names;
		}
		catch (_:Dynamic)
		{
			if (input != null) try input.close() catch (_:Dynamic) {}
			return null;
		}
	}
	#end

	/**
		Those of face 0 of a font file `size` bytes long, which `readAt(position, length)` reads from, only ever inside
		the file; null if it isn't a font FreeType would open.
	**/
	public static function read(readAt:(position:Int, length:Int) -> Bytes, size:Int):Null<FontFileNames>
	{
		function at(position:Int, length:Int):Null<Bytes>
			return position < 0 || length < 0 || position > size - length ? null : readAt(position, length);

		// The font's header, or a collection's and then its first font's
		var header = at(0, 12);
		if (header == null) return null;
		var start = 0;
		var formatTag = u32(header, 0);
		if (formatTag == TAG_TTCF)
		{
			// Only the collection's own tag is checked, not its fonts'
			var count = u32(header, 8);
			if (count <= 0 || count > Std.int(size / 32)) return null;
			var offsets = at(12, count * 4);
			if (offsets == null) return null;
			start = u32(offsets, 0);
			header = at(start, 12);
			if (header == null) return null;
			formatTag = u32(header, 0);
		}
		else if (formatTag != 0x00010000 && formatTag != TAG_OTTO && formatTag != TAG_TRUE && formatTag != TAG_TYP1 && formatTag != 0x00020000) return null;

		// The table directory, as `check_table_dir` and `tt_face_lookup_table` see it: an entry outside the file is
		// left out, a table is found by its first entry that isn't empty
		var tables = new Map<Int, Table>();
		var validEntries = 0, hasHead = false, hasSing = false, hasMeta = false;
		for (n in 0...u16(header, 4))
		{
			var entry = at(start + 12 + n * 16, 16);
			if (entry == null) break;
			var tag = u32(entry, 0), offset = u32(entry, 8), length = u32(entry, 12);
			if (offset < 0 || offset > size) continue;
			if (length < 0 || length > size - offset)
			{
				// Clipped rather than refused, as their structure allows
				if (tag != TAG_HMTX && tag != TAG_VMTX) continue;
				length = (size - offset) & ~3;
			}
			validEntries++;
			if (tag == TAG_HEAD || tag == TAG_BHED)
			{
				hasHead = true;
				if (length < 0x36) return null;
			}
			else if (tag == TAG_SING) hasSing = true;
			else if (tag == TAG_META) hasMeta = true;
			if (length != 0 && !tables.exists(tag)) tables.set(tag, {offset: offset, length: length});
		}
		if (validEntries == 0 || !(hasHead || (hasSing && hasMeta))) return null;

		// `sfnt_load_face`'s choices and refusals, as far as they bear on the name and style
		var hasOutline = tables.exists(TAG_GLYF) || tables.exists(TAG_CFF) || tables.exists(TAG_CFF2);
		var isAppleSbit = !hasOutline && tables.exists(TAG_BHED);
		var head = tables.get(!isAppleSbit || tables.exists(TAG_SBIX) ? TAG_HEAD : TAG_BHED);
		var headBytes = head == null ? null : at(head.offset, 0x36);
		if (headBytes == null) return null;
		var unitsPerEm = u16(headBytes, 18), macStyle = u16(headBytes, 44);
		if (tables.exists(TAG_CBLC) || tables.exists(TAG_CBDT)) hasOutline = false;
		if (unitsPerEm < 16 || unitsPerEm > 16384) return null;
		if (!isAppleSbit)
		{
			if (!tables.exists(TAG_HHEA))
			{
				// No `hhea' table is needed in a Mac font
				if (formatTag != TAG_TRUE) return null;
				hasOutline = false;
			}
			else if (!tables.exists(TAG_HMTX)) return null;
		}

		// An `OS/2' table counts if its version's fields can be read; one that can't is taken as missing
		var fsSelection = -1;
		var os2 = tables.get(TAG_OS2);
		var os2Bytes = os2 == null ? null : at(os2.offset, 78);
		if (os2Bytes != null)
		{
			var version = u16(os2Bytes, 0);
			var length = 78 + (version >= 1 ? 8 : 0) + (version >= 2 ? 10 : 0) + (version >= 5 ? 4 : 0);
			if (os2.offset <= size - length) fsSelection = u16(os2Bytes, 62);
		}

		var bold:Bool, italic:Bool;
		if (hasOutline && fsSelection >= 0)
		{
			// Bit 9 is oblique, bit 0 italic, bit 5 bold
			italic = fsSelection & (512 | 1) != 0;
			bold = fsSelection & 32 != 0;
		}
		else
		{
			// An old Mac font: the header's
			bold = macStyle & 1 != 0;
			italic = macStyle & 2 != 0;
		}

		var records = nameRecords(tables.get(TAG_NAME), at);
		return new FontFileNames(limeName(records, fsSelection >= 0 && fsSelection & 256 != 0), bold, italic);
	}

	/** The `name' table's records as `tt_face_load_name` keeps them, in order: not empty, inside the table, of a language it has. */
	static function nameRecords(table:Null<Table>, at:(position:Int, length:Int) -> Null<Bytes>):Array<NameRecord>
	{
		var records:Array<NameRecord> = [];
		var bytes = table == null ? null : at(table.offset, table.length);
		if (bytes == null || bytes.length < 6) return records;
		var format = u16(bytes, 0), count = u16(bytes, 2), storageOffset = u16(bytes, 4);
		var storageStart = 6 + 12 * count, storageLimit = bytes.length;
		if (storageStart > storageLimit) return records;

		var languageTagLengths:Array<Int> = [];
		if (format == 1)
		{
			if (storageStart + 2 > storageLimit) return records;
			var tagCount = u16(bytes, storageStart);
			var tags = storageStart + 2;
			storageStart += 2 + 4 * tagCount;
			if (storageStart > storageLimit) return records;
			for (n in 0...tagCount)
			{
				var length = u16(bytes, tags + n * 4), offset = storageOffset + u16(bytes, tags + n * 4 + 2);
				languageTagLengths.push(offset < storageStart || offset + length > storageLimit ? 0 : length);
			}
		}

		for (n in 0...count)
		{
			var record = 6 + n * 12;
			var length = u16(bytes, record + 8), offset = storageOffset + u16(bytes, record + 10);
			if (length == 0 || offset < storageStart || offset + length > storageLimit) continue;
			var language = u16(bytes, record + 4);
			if (format == 1 && language >= 0x8000 && (language - 0x8000 >= languageTagLengths.length || languageTagLengths[language - 0x8000] == 0)) continue;
			records.push({
				platform: u16(bytes, record),
				encoding: u16(bytes, record + 2),
				language: language,
				id: u16(bytes, record + 6),
				text: bytes.sub(offset, length)
			});
		}
		return records;
	}

	/**
		`Font::GetFamilyName`: the first full name (ID 4) that is Macintosh, each byte a character, or Windows Unicode, in
		UTF-16; else FreeType's family name.
	**/
	static function limeName(records:Array<NameRecord>, wwsOnly:Bool):Null<String>
	{
		for (record in records)
		{
			if (record.id != FULL_NAME) continue;
			if (record.platform == MACINTOSH)
			{
				var name = new StringBuf();
				for (i in 0...record.text.length)
				{
					var byte = record.text.get(i);
					if (byte == 0) break;
					name.addChar(byte);
				}
				return name.toString();
			}
			if (record.platform == MICROSOFT && record.encoding == MS_UNICODE_BMP)
			{
				var name = new StringBuf();
				var units = record.text.length >> 1, i = 0;
				while (i < units)
				{
					var unit = u16(record.text, i * 2);
					if (unit == 0) break;
					i++;
					if (unit >= 0xD800 && unit < 0xDC00 && i < units)
					{
						var low = u16(record.text, i * 2);
						if (low >= 0xDC00 && low < 0xE000)
						{
							unit = 0x10000 + ((unit - 0xD800) << 10) + (low - 0xDC00);
							i++;
						}
					}
					name.addChar(unit);
				}
				return name.toString();
			}
		}

		// `sfnt_load_face`'s family name. Bit 8 of `fsSelection' says the font is WWS-only.
		var ids = wwsOnly ? [TYPOGRAPHIC_FAMILY, FONT_FAMILY] : [WWS_FAMILY, TYPOGRAPHIC_FAMILY, FONT_FAMILY];
		for (id in ids)
		{
			var name = freeTypeName(records, id);
			if (name != null) return name;
		}
		return null;
	}

	/** `tt_face_get_name`: the record of `id` FreeType prefers, in ASCII, `?` for any other character. */
	static function freeTypeName(records:Array<NameRecord>, id:Int):Null<String>
	{
		var unicode = -1, appleRoman = -1, appleEnglish = -1, windows = -1, isEnglish = false;
		for (n in 0...records.length)
		{
			var record = records[n];
			if (record.id != id) continue;
			switch (record.platform)
			{
				case APPLE_UNICODE | ISO:
					unicode = n;
				case MACINTOSH:
					if (record.language == 0) appleEnglish = n;
					else if (record.encoding == 0) appleRoman = n;
				case MICROSOFT:
					// A name in another language only when there's nothing else
					if ((windows == -1 || record.language & 0x3FF == 0x009) && (record.encoding == 0 || record.encoding == MS_UNICODE_BMP || record.encoding == 10))
					{
						isEnglish = record.language & 0x3FF == 0x009;
						windows = n;
					}
				default:
			}
		}
		var apple = appleEnglish >= 0 ? appleEnglish : appleRoman;
		if (windows >= 0 && !(apple >= 0 && !isEnglish)) return ascii(records[windows].text, true);
		if (apple >= 0) return ascii(records[apple].text, false);
		if (unicode >= 0) return ascii(records[unicode].text, true);
		return null;
	}

	static function ascii(text:Bytes, utf16:Bool):String
	{
		var name = new StringBuf();
		for (i in 0...(utf16 ? text.length >> 1 : text.length))
		{
			var code = utf16 ? u16(text, i * 2) : text.get(i);
			if (code == 0) break;
			name.addChar(code < 32 || code > 127 ? "?".code : code);
		}
		return name.toString();
	}

	static inline function u16(bytes:Bytes, at:Int):Int
		return (bytes.get(at) << 8) | bytes.get(at + 1);

	/** Below zero from 2^31 up. */
	static inline function u32(bytes:Bytes, at:Int):Int
		return (bytes.get(at) << 24) | (bytes.get(at + 1) << 16) | (bytes.get(at + 2) << 8) | bytes.get(at + 3);

	static inline var TAG_TTCF = 0x74746366;
	static inline var TAG_OTTO = 0x4F54544F;
	static inline var TAG_TRUE = 0x74727565;
	static inline var TAG_TYP1 = 0x74797031;
	static inline var TAG_HEAD = 0x68656164;
	static inline var TAG_BHED = 0x62686564;
	static inline var TAG_HHEA = 0x68686561;
	static inline var TAG_HMTX = 0x686D7478;
	static inline var TAG_VMTX = 0x766D7478;
	static inline var TAG_GLYF = 0x676C7966;
	static inline var TAG_CFF = 0x43464620;
	static inline var TAG_CFF2 = 0x43464632;
	static inline var TAG_CBLC = 0x43424C43;
	static inline var TAG_CBDT = 0x43424454;
	static inline var TAG_SBIX = 0x73626978;
	static inline var TAG_SING = 0x53494E47;
	static inline var TAG_META = 0x4D455441;
	static inline var TAG_OS2 = 0x4F532F32;
	static inline var TAG_NAME = 0x6E616D65;

	static inline var APPLE_UNICODE = 0;
	static inline var MACINTOSH = 1;
	static inline var ISO = 2;
	static inline var MICROSOFT = 3;
	static inline var MS_UNICODE_BMP = 1;

	static inline var FONT_FAMILY = 1;
	static inline var FULL_NAME = 4;
	static inline var TYPOGRAPHIC_FAMILY = 16;
	static inline var WWS_FAMILY = 21;
}

private typedef Table = {offset:Int, length:Int};
private typedef NameRecord = {platform:Int, encoding:Int, language:Int, id:Int, text:Bytes};
