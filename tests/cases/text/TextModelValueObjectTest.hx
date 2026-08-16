package cases.text;

import gx.errors.ArgumentError;
import gx.events.Event;
import gx.text.AntiAliasType;
import gx.text.EmbeddedFontRenderMode;
import gx.text.TextAlign;
import gx.text.TextFieldAutoSize;
import gx.text.TextFieldType;
import gx.text.TextFormat;
import gx.text.TextLineMetrics;
import gx.utils.Align;
import utest.Assert;
import utest.Test;

class TextModelValueObjectTest extends Test
{
	public function testTextEnumsAndMetricsExposePublicValues():Void
	{
		Assert.equals("normal", AntiAliasType.NORMAL);
		Assert.equals("subpixel", AntiAliasType.SUBPIXEL);
		Assert.isTrue(AntiAliasType.isValid(AntiAliasType.NORMAL));
		Assert.isFalse(AntiAliasType.isValid(cast "pixelated"));

		Assert.equals("auto", EmbeddedFontRenderMode.AUTO);
		Assert.equals("runtimeAlpha", EmbeddedFontRenderMode.RUNTIME_ALPHA);
		Assert.equals("atlasMsdf", EmbeddedFontRenderMode.ATLAS_MSDF);

		Assert.equals("LEFT", Type.enumConstructor(TextAlign.LEFT));
		Assert.equals("CENTER", Type.enumConstructor(TextAlign.CENTER));
		Assert.equals("RIGHT", Type.enumConstructor(TextAlign.RIGHT));
		Assert.equals("JUSTIFY", Type.enumConstructor(TextAlign.JUSTIFY));

		Assert.equals("none", TextFieldAutoSize.NONE);
		Assert.equals("left", TextFieldAutoSize.LEFT);
		Assert.equals("center", TextFieldAutoSize.CENTER);
		Assert.equals("right", TextFieldAutoSize.RIGHT);
		Assert.isTrue(TextFieldAutoSize.isValid(TextFieldAutoSize.RIGHT));
		Assert.isFalse(TextFieldAutoSize.isValid(cast "stretch"));

		Assert.equals("INPUT", Type.enumConstructor(TextFieldType.INPUT));
		Assert.equals("DYNAMIC", Type.enumConstructor(TextFieldType.DYNAMIC));
		Assert.equals("STATIC", Type.enumConstructor(TextFieldType.STATIC));

		var metrics = new TextLineMetrics(1.5, 120.0, 18.0, 12.0, 4.0, 2.0);
		Assert.floatEquals(1.5, metrics.x);
		Assert.floatEquals(120.0, metrics.width);
		Assert.floatEquals(18.0, metrics.height);
		Assert.floatEquals(12.0, metrics.ascent);
		Assert.floatEquals(4.0, metrics.descent);
		Assert.floatEquals(2.0, metrics.leading);
	}

	public function testTextFormatNormalizesConstructorAndAliasValues():Void
	{
		var format = new TextFormat("Heading", 18.9, 0x112233, "right", "bottom");
		var defaults = new TextFormat();

		Assert.equals("Heading", format.font);
		// Sizes round to the nearest point (see TextFormat.normalizeSize).
		Assert.equals(19, format.size);
		Assert.equals(0x112233, format.color);
		Assert.equals(TextAlign.RIGHT, format.align);
		Assert.equals(Align.RIGHT, format.horizontalAlign);
		Assert.equals(Align.BOTTOM, format.verticalAlign);

		Assert.equals(TextAlign.CENTER, defaults.align);
		Assert.equals(Align.CENTER, defaults.horizontalAlign);
		Assert.equals(Align.CENTER, defaults.verticalAlign);
		Assert.equals(12, defaults.size);
		Assert.equals(0x0, defaults.color);
		Assert.equals(false, defaults.bold);
		Assert.equals(false, defaults.italic);
		Assert.equals(false, defaults.underline);
		Assert.equals(true, defaults.kerning);
		Assert.equals(0, defaults.leading);
		Assert.floatEquals(0.0, defaults.letterSpacing);
	}

	public function testTextFormatDispatchesChangesAndCopiesState():Void
	{
		var format = new TextFormat("Body", 12.0, 0x010203, Align.LEFT, Align.TOP);
		var changeCount = 0;

		format.addEventListener(Event.CHANGE, function(_:Event):Void
		{
			changeCount++;
		});

		format.font = "Body";
		format.size = 12;
		format.bold = false;
		Assert.equals(0, changeCount);

		format.font = "Body 2";
		format.bold = true;
		format.italic = true;
		format.underline = true;
		format.kerning = false;
		format.leading = 3;
		format.letterSpacing = 1.25;
		format.horizontalAlign = Align.RIGHT;
		format.verticalAlign = Align.BOTTOM;
		Assert.equals(9, changeCount);

		Assert.equals("Body 2", format.font);
		Assert.equals(true, format.bold);
		Assert.equals(true, format.italic);
		Assert.equals(true, format.underline);
		Assert.equals(false, format.kerning);
		Assert.equals(3, format.leading);
		Assert.floatEquals(1.25, format.letterSpacing);
		Assert.equals(TextAlign.RIGHT, format.align);
		Assert.equals(Align.RIGHT, format.horizontalAlign);
		Assert.equals(Align.BOTTOM, format.verticalAlign);

		var clone = format.clone();
		Assert.isTrue(clone != format);
		Assert.equals(format.font, clone.font);
		Assert.equals(format.size, clone.size);
		Assert.equals(format.color, clone.color);
		Assert.equals(format.bold, clone.bold);
		Assert.equals(format.italic, clone.italic);
		Assert.equals(format.underline, clone.underline);
		Assert.equals(format.kerning, clone.kerning);
		Assert.equals(format.leading, clone.leading);
		Assert.floatEquals(format.letterSpacing, clone.letterSpacing);
		Assert.equals(format.align, clone.align);
		Assert.equals(format.verticalAlign, clone.verticalAlign);

		clone.font = "Clone Only";
		Assert.equals("Body 2", format.font);
		Assert.equals("Clone Only", clone.font);

		var copied = new TextFormat();
		var copiedChangeCount = 0;
		copied.addEventListener(Event.CHANGE, function(_:Event):Void
		{
			copiedChangeCount++;
		});

		copied.copyFrom(format);
		Assert.equals(1, copiedChangeCount);
		Assert.equals(format.font, copied.font);
		Assert.equals(format.size, copied.size);
		Assert.equals(format.bold, copied.bold);
		Assert.equals(format.italic, copied.italic);
		Assert.equals(format.underline, copied.underline);
		Assert.equals(format.kerning, copied.kerning);
		Assert.equals(format.leading, copied.leading);
		Assert.floatEquals(format.letterSpacing, copied.letterSpacing);
		Assert.equals(format.align, copied.align);
		Assert.equals(format.verticalAlign, copied.verticalAlign);

		var reset = new TextFormat();
		var resetChangeCount = 0;
		reset.addEventListener(Event.CHANGE, function(_:Event):Void
		{
			resetChangeCount++;
		});

		reset.setTo("Mono", 9.9, 0x13579B, "left", "top");
		Assert.equals(1, resetChangeCount);
		Assert.equals("Mono", reset.font);
		Assert.equals(10, reset.size);
		Assert.equals(0x13579B, reset.color);
		Assert.equals(TextAlign.LEFT, reset.align);
		Assert.equals(Align.TOP, reset.verticalAlign);
	}

	public function testTextFormatRejectsInvalidAlignments():Void
	{
		assertArgumentError(function():Void
		{
			new TextFormat("Oops", 12.0, 0x0, Align.LEFT, "left");
		}, "Invalid vertical text alignment: left");

		var format = new TextFormat();

		assertArgumentError(function():Void
		{
			format.horizontalAlign = Align.TOP;
		}, "Invalid horizontal text alignment: top");

		assertArgumentError(function():Void
		{
			format.verticalAlign = Align.LEFT;
		}, "Invalid vertical text alignment: left");
	}

	private static function assertArgumentError(callback:Void->Void, expectedMessage:String):Void
	{
		var error:ArgumentError = null;

		try
		{
			callback();
		}
		catch (caught:ArgumentError)
		{
			error = caught;
		}

		Assert.notNull(error);
		Assert.equals(expectedMessage, error.message);
	}
}
