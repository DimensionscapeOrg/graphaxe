import gx.text.Font;
import gx.text.RichTextFormat;
import gx.text.engine.TextDirectionMode;
import gx.text.engine.TextShaper;
import gx.text.engine.TextShapingSettings;
import lime.text.harfbuzz.HB;
import lime.text.harfbuzz.HBBuffer;

/** Real native shaping, with a codepoint/UTF-16-cluster reference independent of string storage. */
@:access(gx.text.engine.TextShaper)
@:access(gx.text.RichTextFormat)
@:access(gx.text.Font)
class Main {
	static var checks = 0;

	static function equal(expected:Dynamic, actual:Dynamic, label:String):Void {
		checks++;
		if (expected != actual) throw '$label: expected $expected, got $actual';
	}

	static function main():Void {
		try run() catch (error:Dynamic) {
			Sys.println(Std.string(error));
			Sys.println(haxe.CallStack.toString(haxe.CallStack.exceptionStack()));
			Sys.exit(1);
		}
	}

	static function run():Void {
		var args = Sys.args();
		if (args.length != 1) throw "Pass a TrueType font path to the native text-shaping test";
		var font = Font.fromBytes(sys.io.File.getBytes(args[0]));
		Font.registerFont(font);
		for (alignment in [gx.text.TextAlign.LEFT, gx.text.TextAlign.CENTER, gx.text.TextAlign.RIGHT, gx.text.TextAlign.JUSTIFY]) {
			var aligned = new gx.text.TextFormat(font.fontName, 24, 0, alignment);
			equal(alignment, aligned.align, "enum alignment");
		}
		var format = new RichTextFormat(font.fontName, 24);
		equal(true, format.__font == font, "uses supplied font");
		var cases = ["", "AVATAR ffi fi", "éàñö", "AéΩЖZ", "e\u0301o\u0308", "A😀B𐐀C", "a\x00b", "שלום", "مرحبا", "A😀é\u0301 שלום"];
		for (text in cases) for (direction in [TextDirectionMode.AUTO, TextDirectionMode.LTR, TextDirectionMode.RTL]) {
			var settings = new TextShapingSettings(gx.text.AntiAliasType.NORMAL, 0, 0, direction);
			var actual = TextShaper._shape(text, format, settings);
			var actualInfo = actual.getGlyphInfo();
			var actualPositions = actual.getGlyphPositions();
			if (actualInfo == null) actualInfo = [];
			if (actualPositions == null) actualPositions = [];
			var reference = new HBBuffer();
			reference.clusterLevel = CHARACTERS;
			reference.contentType = UNICODE;
			// Explicit codepoints avoid both the cpp and HL string-input paths.
			var index = 0;
			while (index < text.length) {
				var cluster = index;
				var codepoint:Int = text.charCodeAt(index++);
				if (codepoint >= 0xD800 && codepoint <= 0xDBFF && index < text.length) {
					var low:Int = text.charCodeAt(index);
					if (low >= 0xDC00 && low <= 0xDFFF) {
						codepoint = 0x10000 + ((codepoint - 0xD800) << 10) + low - 0xDC00;
						index++;
					}
				}
				reference.add(codepoint, cluster);
			}
			reference.guessSegmentProperties();
			var requested = settings.resolveRequestedHarfbuzzDirection();
			if (requested != null) reference.direction = requested;
			HB.shape(font.ensureHarfbuzzFontSize(24, settings), reference);
			var info = reference.getGlyphInfo(), positions = reference.getGlyphPositions();
			if (info == null) info = [];
			if (positions == null) positions = [];
			var label = haxe.Json.stringify(text) + "/" + direction;
			equal(reference.direction, actual.direction, label + " direction");
			equal(info.length, actualInfo.length, label + " glyph count");
			equal(positions.length, actualPositions.length, label + " position count");
			for (i in 0...info.length) {
				equal(info[i].codepoint, actualInfo[i].codepoint, label + " glyph " + i);
				equal(info[i].cluster, actualInfo[i].cluster, label + " UTF-16 cluster " + i);
				equal(positions[i].xAdvance, actualPositions[i].xAdvance, label + " advance " + i);
				equal(positions[i].yAdvance, actualPositions[i].yAdvance, label + " vertical advance " + i);
				equal(positions[i].xOffset, actualPositions[i].xOffset, label + " offset " + i);
				equal(positions[i].yOffset, actualPositions[i].yOffset, label + " vertical offset " + i);
			}
			var run = TextShaper.shape(text, format, settings);
			var cached = TextShaper.shape(text, format, settings);
			equal(text.length, run.length, label + " source length");
			equal(run.width, cached.width, label + " cached width");
			if (text.length > 0) equal(run.info, cached.info, label + " cached glyphs");
			for (i in 0...run.info.length) equal(actualInfo[i].cluster, run.info[i].cluster, label + " run cluster " + i);
		}
		var counter = "LEVEL SCORE: 1,234";
		var cachedCounter = TextShaper.shape(counter, format);
		var beforeCounters = TextShaper._shapeCacheSize;
		var transientSettings = new TextShapingSettings(null, 0, 0, AUTO, false);
		var transientCounter = TextShaper.shape(counter, format, transientSettings);
		equal(cachedCounter.width, transientCounter.width, "transient counter width");
		equal(cachedCounter.info.length, transientCounter.info.length, "transient counter glyph count");
		for (i in 0...cachedCounter.info.length) {
			equal(cachedCounter.info[i].codepoint, transientCounter.info[i].codepoint, "transient counter glyph");
			equal(cachedCounter.info[i].cluster, transientCounter.info[i].cluster, "transient counter cluster");
			equal(cachedCounter.metrics[i].xAdvance, transientCounter.metrics[i].xAdvance, "transient counter advance");
		}
		for (i in 0...1000) TextShaper.shape("LEVEL SCORE: " + i, format, transientSettings);
		equal(beforeCounters, TextShaper._shapeCacheSize, "one thousand transient counters do not populate shared shape cache");
		equal(cachedCounter.info, TextShaper.shape(counter, format).info, "normal cached shape remains reusable");
		Sys.println('Native text shaping passed: $checks checks / 30 cases and transient counters');
	}
}
