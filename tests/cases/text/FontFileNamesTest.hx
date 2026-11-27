package cases.text;

import gx.text._internal.FontFileNames;
import haxe.io.Bytes;
import haxe.io.BytesBuffer;
import utest.Assert;
import utest.Test;

/**
	The system's fonts are known by what their files say they are called, as Lime and FreeType would name them, without
	loading them. The files here are made up of just the tables the names and styles come from.
**/
class FontFileNamesTest extends Test
{
	public function testAMacintoshFullNameComesBeforeAWindowsOne():Void
	{
		Assert.equals("Graphaxe Mac", nameOf([mac(4, "Graphaxe Mac"), windows(4, "Graphaxe Windows")]));
		Assert.equals("Graphaxe Windows", nameOf([windows(1, "Graphaxe"), windows(4, "Graphaxe Windows"), mac(4, "Graphaxe Mac")]));
	}

	public function testAWindowsFullNameKeepsEveryCharacter():Void
	{
		Assert.equals("Graphaxe Café 字", nameOf([windows(4, "Graphaxe Café 字")]));
		Assert.equals("Graphaxe é", nameOf([mac(4, "Graphaxe é")]));
	}

	public function testWithoutAFullNameLimeTakesFreeTypesFamilyName():Void
	{
		// Lime reads no full name in the symbol encoding; FreeType's family name is in ASCII
		Assert.equals("Graphaxe Symbols ?", nameOf([windows(4, "Graphaxe Symbols Full", 0), windows(1, "Graphaxe Symbols é", 0)]));
		// The WWS family first, unless the font says it is WWS-only
		var names = [windows(1, "Family"), windows(16, "Typographic"), windows(21, "WWS")];
		Assert.equals("WWS", nameOf(names));
		Assert.equals("Typographic", nameOf(names, 256));
		// An English Windows name before a Macintosh one, a Macintosh one before one in another language
		Assert.equals("English", nameOf([mac(1, "Mac"), windows(1, "English")]));
		Assert.equals("Mac", nameOf([mac(1, "Mac"), windows(1, "Français", 1, 0x40C)]));
		Assert.isNull(nameOf([windows(2, "Bold")]));
	}

	public function testRecordsOutsideTheTableAreLeftOut():Void
	{
		var outside = windows(4, "Outside");
		outside.offset = 60000;
		var empty = windows(4, "");
		Assert.equals("Inside", nameOf([outside, empty, windows(4, "Inside")]));
	}

	public function testStyleComesFromOS2WhenThereAreOutlinesAndFromTheHeaderOtherwise():Void
	{
		Assert.equals("regular", styleOf(0, 0));
		Assert.equals("italic", styleOf(1, 0));
		// Oblique
		Assert.equals("italic", styleOf(512, 0));
		Assert.equals("bold", styleOf(32, 0));
		Assert.equals("bold italic", styleOf(33, 0));
		// The header's bold and italic bits are not looked at
		Assert.equals("regular", styleOf(0, 3));
		// Without outlines, or with colour bitmaps, the header's are
		Assert.equals("regular", styleOf(32, 0, false));
		Assert.equals("bold italic", styleOf(0, 3, false));
		Assert.equals("bold", styleOf(0, 1, true, ["CBDT"]));
		// Without OS/2 the header's
		Assert.equals("italic", styleOf(-1, 2));
	}

	public function testACollectionIsNamedByItsFirstFont():Void
	{
		// The first in the collection's list, which here is the second in the file
		var first = font([windows(4, "First")]), second = font([windows(4, "Second")]);
		var file = new BytesBuffer();
		file.addString("ttcf");
		addU32(file, 0x00010000);
		addU32(file, 2);
		addU32(file, 20 + second.length);
		addU32(file, 20);
		file.add(relocate(second, 20));
		file.add(relocate(first, 20 + second.length));
		Assert.equals("First", namesOf(file.getBytes()).name);
	}

	public function testFilesFreeTypeWouldRefuseAreNotNamed():Void
	{
		Assert.isNull(namesOf(Bytes.ofString("not a font, though long enough to be read")));
		Assert.isNull(namesOf(font([windows(4, "Short head")], 0, 0, true, [], 40)));
		Assert.isNull(namesOf(font([windows(4, "Tiny em")], 0, 0, true, [], 0x36, 8)));
		Assert.isNull(namesOf(font([windows(4, "No hhea")], 0, 0, true, ["-hhea"])));
		Assert.notNull(namesOf(font([windows(4, "Fine")])));
	}

	static function nameOf(records:Array<Record>, fsSelection:Int = 0):Null<String>
		return namesOf(font(records, fsSelection)).name;

	static function styleOf(fsSelection:Int, macStyle:Int, outlines:Bool = true, ?extra:Array<String>):String
	{
		var names = namesOf(font([windows(4, "Style")], fsSelection, macStyle, outlines, extra == null ? [] : extra));
		return names.bold ? (names.italic ? "bold italic" : "bold") : (names.italic ? "italic" : "regular");
	}

	static function namesOf(bytes:Bytes):Null<FontFileNames>
		return FontFileNames.read((position, length) -> bytes.sub(position, length), bytes.length);

	static function windows(id:Int, text:String, encoding:Int = 1, language:Int = 0x409):Record
	{
		var units = new BytesBuffer();
		for (code in new haxe.iterators.StringIteratorUnicode(text))
		{
			if (code >= 0x10000)
			{
				addU16(units, 0xD800 + ((code - 0x10000) >> 10));
				addU16(units, 0xDC00 + ((code - 0x10000) & 0x3FF));
			}
			else addU16(units, code);
		}
		return {platform: 3, encoding: encoding, language: language, id: id, text: units.getBytes()};
	}

	static function mac(id:Int, text:String):Record
	{
		var bytes = new BytesBuffer();
		for (code in new haxe.iterators.StringIteratorUnicode(text)) bytes.addByte(code);
		return {platform: 1, encoding: 0, language: 0, id: id, text: bytes.getBytes()};
	}

	/**
		A font file of the tables the names and style come from. `fsSelection` below zero leaves out OS/2; `extra` adds
		empty-but-present tables by tag, or with `-` leaves one out.
	**/
	static function font(records:Array<Record>, fsSelection:Int = 0, macStyle:Int = 0, outlines:Bool = true, ?extra:Array<String>, headLength:Int = 0x36,
			unitsPerEm:Int = 1000):Bytes
	{
		var head = Bytes.alloc(headLength);
		head.fill(0, headLength, 0);
		setU32(head, 0, 0x00010000);
		setU32(head, 12, 0x5F0F3CF5);
		if (headLength >= 20) setU16(head, 18, unitsPerEm);
		if (headLength >= 46) setU16(head, 44, macStyle);
		var tables:Array<{tag:String, bytes:Bytes}> = [{tag: "head", bytes: head}, {tag: "hhea", bytes: zeros(36)}, {tag: "hmtx", bytes: zeros(4)}];
		if (outlines) tables.push({tag: "glyf", bytes: zeros(4)});
		if (fsSelection >= 0)
		{
			var os2 = zeros(96);
			setU16(os2, 0, 4);
			setU16(os2, 62, fsSelection);
			tables.push({tag: "OS/2", bytes: os2});
		}
		tables.push({tag: "name", bytes: nameTable(records)});
		if (extra != null)
			for (tag in extra)
			{
				if (StringTools.startsWith(tag, "-")) tables = tables.filter(table -> table.tag != tag.substr(1));
				else tables.push({tag: tag, bytes: zeros(4)});
			}
		return sfnt(tables);
	}

	static function nameTable(records:Array<Record>):Bytes
	{
		var storage = new BytesBuffer(), table = new BytesBuffer();
		addU16(table, 0);
		addU16(table, records.length);
		addU16(table, 6 + 12 * records.length);
		for (record in records)
		{
			addU16(table, record.platform);
			addU16(table, record.encoding);
			addU16(table, record.language);
			addU16(table, record.id);
			addU16(table, record.text.length);
			addU16(table, record.offset != null ? record.offset : storage.length);
			storage.add(record.text);
		}
		table.add(storage.getBytes());
		return table.getBytes();
	}

	static function sfnt(tables:Array<{tag:String, bytes:Bytes}>):Bytes
	{
		var file = new BytesBuffer(), data = new BytesBuffer();
		addU32(file, 0x00010000);
		addU16(file, tables.length);
		addU16(file, 0);
		addU16(file, 0);
		addU16(file, 0);
		var start = 12 + 16 * tables.length;
		for (table in tables)
		{
			file.addString(table.tag);
			addU32(file, 0);
			addU32(file, start + data.length);
			addU32(file, table.bytes.length);
			data.add(table.bytes);
			while (data.length % 4 != 0) data.addByte(0);
		}
		file.add(data.getBytes());
		return file.getBytes();
	}

	/** `bytes` with its first font's table offsets moved by `by`, for a font placed that far into a collection. */
	static function relocate(bytes:Bytes, by:Int):Bytes
	{
		if (by == 0) return bytes;
		var copy = Bytes.alloc(bytes.length);
		copy.blit(0, bytes, 0, bytes.length);
		var count = (copy.get(4) << 8) | copy.get(5);
		for (n in 0...count)
		{
			var at = 12 + n * 16 + 8;
			setU32(copy, at, ((copy.get(at) << 24) | (copy.get(at + 1) << 16) | (copy.get(at + 2) << 8) | copy.get(at + 3)) + by);
		}
		return copy;
	}

	static function zeros(length:Int):Bytes
	{
		var bytes = Bytes.alloc(length);
		bytes.fill(0, length, 0);
		return bytes;
	}

	static function addU16(buffer:BytesBuffer, value:Int):Void
	{
		buffer.addByte((value >> 8) & 0xFF);
		buffer.addByte(value & 0xFF);
	}

	static function addU32(buffer:BytesBuffer, value:Int):Void
	{
		addU16(buffer, (value >>> 16) & 0xFFFF);
		addU16(buffer, value & 0xFFFF);
	}

	static function setU16(bytes:Bytes, at:Int, value:Int):Void
	{
		bytes.set(at, (value >> 8) & 0xFF);
		bytes.set(at + 1, value & 0xFF);
	}

	static function setU32(bytes:Bytes, at:Int, value:Int):Void
	{
		setU16(bytes, at, (value >>> 16) & 0xFFFF);
		setU16(bytes, at + 2, value & 0xFFFF);
	}
}

private typedef Record = {platform:Int, encoding:Int, language:Int, id:Int, text:Bytes, ?offset:Int};
