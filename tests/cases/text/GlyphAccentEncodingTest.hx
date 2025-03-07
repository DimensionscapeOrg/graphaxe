package cases.text;

import haxe.io.Bytes;
import utest.Assert;
import utest.Test;

/**
 * Regression guard for the `COMMON_LATIN_ACCENT_CHARACTERS` constant in
 * `gx.text.GlyphCacheManager`, which had been double/triple UTF-8 encoded
 * (mojibake) so the glyph prewarm warmed garbage code points.
 *
 * `GlyphCacheManager` is html5-centric and is not the cheapest type to pull
 * into a headless test, so this guards the literal at the source-byte level:
 * the accent declaration must be clean UTF-8 with none of the double-encoding
 * signatures and must contain known-good characters. This directly prevents an
 * editor/tool from silently re-corrupting the literal on save.
 */
class GlyphAccentEncodingTest extends Test
{
	static inline var MARKER = "COMMON_LATIN_ACCENT_CHARACTERS";

	public function testAccentConstantSourceIsCleanUtf8():Void
	{
		var path = locateSource();
		Assert.notNull(path, "Could not locate GlyphCacheManager.hx from the test working directory");
		if (path == null) return;

		var bytes = sys.io.File.getBytes(path);
		var start = indexOf(bytes, 0, Bytes.ofString(MARKER));
		Assert.isTrue(start >= 0, "accent constant declaration not found in source");
		if (start < 0) return;

		// Scope to the declaration: from the marker to its terminating ';'.
		var end = start;
		while (end < bytes.length && bytes.get(end) != 0x3B /* ';' */)
		{
			end++;
		}
		Assert.isTrue(end < bytes.length, "accent constant declaration was not terminated");

		// Double-encoding signature: a 0xC3 0x83 ("Ã") byte pair followed by a
		// continuation byte that only appears when a real character was encoded
		// twice. The clean declaration only has 0xC3 0x83 as the genuine 'Ã'
		// immediately followed by 'Ä' (0xC3 0x84).
		var mojibake = 0;
		var i = start;
		while (i < end - 1)
		{
			if (bytes.get(i) == 0xC3 && bytes.get(i + 1) == 0x83)
			{
				var next = (i + 2 < end) ? bytes.get(i + 2) : 0;
				if (next == 0xC2 || next == 0xE2 || next == 0xC6 || next == 0xC5 || next == 0xCB)
				{
					mojibake++;
				}
			}
			i++;
		}
		Assert.equals(0, mojibake);

		// Positive sanity: the clean literal contains 'Á' (C3 81) and '€' (E2 82 AC).
		Assert.isTrue(containsSeq(bytes, start, end, [0xC3, 0x81]), "missing clean 'Á' (U+00C1)");
		Assert.isTrue(containsSeq(bytes, start, end, [0xE2, 0x82, 0xAC]), "missing clean '€' (U+20AC)");
	}

	static function locateSource():String
	{
		for (candidate in [
			"src/gx/text/GlyphCacheManager.hx",
			"../src/gx/text/GlyphCacheManager.hx",
			"../../src/gx/text/GlyphCacheManager.hx",
		])
		{
			if (sys.FileSystem.exists(candidate)) return candidate;
		}
		return null;
	}

	static function indexOf(haystack:Bytes, from:Int, needle:Bytes):Int
	{
		var limit = haystack.length - needle.length;
		var i = from;
		while (i <= limit)
		{
			var match = true;
			var j = 0;
			while (j < needle.length)
			{
				if (haystack.get(i + j) != needle.get(j))
				{
					match = false;
					break;
				}
				j++;
			}
			if (match) return i;
			i++;
		}
		return -1;
	}

	static function containsSeq(bytes:Bytes, start:Int, end:Int, seq:Array<Int>):Bool
	{
		var i = start;
		while (i <= end - seq.length)
		{
			var match = true;
			for (k in 0...seq.length)
			{
				if (bytes.get(i + k) != seq[k])
				{
					match = false;
					break;
				}
			}
			if (match) return true;
			i++;
		}
		return false;
	}
}
