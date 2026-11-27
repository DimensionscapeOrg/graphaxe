package cases.text;

import gx.text._internal.MiniBitmapFont;
import utest.Assert;
import utest.Test;

/**
	The MINI font's letters, read from its own picture and table: letters that look alike differ by more than a pixel,
	which is lost when they are turned or smoothed, as along a curve; and every letter has a clear pixel round it in the
	picture, so smoothing takes in nothing of its neighbours.
*/
class MiniFontLettersTest extends Test
{
	private static var pixels:haxe.io.Bytes;
	private static var chars:Map<Int, Xml>;

	public function setupClass():Void
	{
		pixels = MiniBitmapFont.pixels();
		chars = [];
		for (font in MiniBitmapFont.xml.elementsNamed("font"))
			for (list in font.elementsNamed("chars"))
				for (c in list.elementsNamed("char"))
					chars.set(Std.parseInt(c.get("id")), c);
	}

	private static function at(c:Xml, name:String):Int
	{
		return Std.parseInt(c.get(name));
	}

	private static function inked(x:Int, y:Int):Bool
	{
		return x >= 0 && y >= 0 && x < MiniBitmapFont.BITMAP_WIDTH && y < MiniBitmapFont.BITMAP_HEIGHT
			&& pixels.get((y * MiniBitmapFont.BITMAP_WIDTH + x) * 4 + 3) > 127;
	}

	/** The pixels a letter draws, where they fall from where it is put. */
	private static function cells(letter:String):Map<String, Bool>
	{
		var c = chars.get(letter.charCodeAt(0)), drawn = new Map<String, Bool>();
		for (y in 0...at(c, "height"))
			for (x in 0...at(c, "width"))
				if (inked(at(c, "x") + x, at(c, "y") + y))
					drawn.set('${at(c, "xoffset") + x},${at(c, "yoffset") + y}', true);
		return drawn;
	}

	/** How many pixels one letter draws that the other doesn't. */
	private static function apart(a:String, b:String):Int
	{
		var one = cells(a), other = cells(b), count = 0;
		for (k in one.keys())
			if (!other.exists(k))
				count++;
		for (k in other.keys())
			if (!one.exists(k))
				count++;
		return count;
	}

	public function testLettersThatLookAlikeDifferByMoreThanAPixel():Void
	{
		for (pair in [["a", "o"], ["a", "d"], ["a", "e"], ["a", "g"], ["i", "l"], ["l", "r"], ["o", "d"]])
			Assert.isTrue(apart(pair[0], pair[1]) >= 3, '${pair[0]} and ${pair[1]} differ by ${apart(pair[0], pair[1])} pixels');
	}

	public function testTheLettersRedrawnStillReadAsThemselves():Void
	{
		// A two-storey a: its stem down the right, a bowl under the top's hook.
		var a = cells("a");
		Assert.isTrue(a.exists("3,4") && a.exists("3,5") && a.exists("3,6"), "the a's stem goes down its right side");
		Assert.isFalse(a.exists("0,3") || a.exists("0,4"), "and it is open at the top left, as an o is not");
		// An l as tall as the tallest lowercase letters, with a tail at its foot.
		var l = cells("l"), tall = cells("d");
		Assert.isTrue(l.exists("0,2") && tall.exists("3,2"), "the l rises as high as a d");
		Assert.isTrue(l.exists("1,6") && !l.exists("0,6"), "and turns right at its foot");
		Assert.equals(3, at(chars.get("l".code), "xadvance"), "a pixel after it, as after every letter");
	}

	public function testEveryLetterHasAClearPixelRoundIt():Void
	{
		var touching = [];
		for (id => c in chars)
		{
			var x = at(c, "x"), y = at(c, "y"), w = at(c, "width"), h = at(c, "height");
			if (w == 0 || h == 0)
				continue;
			var clear = true;
			for (i in x - 1...x + w + 1)
				if (inked(i, y - 1) || inked(i, y + h))
					clear = false;
			for (j in y...y + h)
				if (inked(x - 1, j) || inked(x + w, j))
					clear = false;
			if (!clear)
				touching.push(String.fromCharCode(id));
		}
		Assert.equals("", touching.join(""), "letters whose neighbours touch them in the picture");
	}
}
