package cases.text;

import gx.text.Font;
import gx.text.RichTextFormat;
import gx.errors.LookupError;
import utest.Assert;
import utest.Test;

@:access(gx.text.Font)
class FontTest extends Test
{
	public function testNativeStyleFlagsSurviveFamilyOnlyNames():Void {
		var native = new lime.text.Font();
		native.isBold = true;
		Assert.equals(Font.FONT_STYLE_BOLD, Font.getResolvedFontStyle(native, "Inter"));
		native.isItalic = true;
		Assert.equals(Font.FONT_STYLE_BOLD_ITALIC, Font.getResolvedFontStyle(native, "Inter"));
		native.isBold = false;
		Assert.equals(Font.FONT_STYLE_ITALIC, Font.getResolvedFontStyle(native, "Inter"));
		native.isItalic = false;
		Assert.equals(Font.FONT_STYLE_REGULAR, Font.getResolvedFontStyle(native, "Inter"));
	}

	public function testVariableStyleLeavesSyntheticFontUntouched():Void {
		var font = new Font();
		font.setupSynthetic(Font.FONT_TYPE_DEVICE, "test", "Synthetic", Font.FONT_STYLE_REGULAR, false, "test|variable", null);
		Assert.equals(font, Font.resolveVariableStyle(font, true, true));
		Assert.equals(Font.FONT_STYLE_REGULAR, font.fontStyle);
	}

	public function testMissingExplicitSourceIsNeverCachedAsFallback():Void
	{
		var originalRequests = Font._resolvedFontRequests;
		try
		{
			Font._resolvedFontRequests = [];
			var source = "assets/fonts/graphaxe-missing-test.ttf";
			Assert.isNull(Font.resolve(source));
			Assert.equals(0, Lambda.count(Font._resolvedFontRequests));
			var failedClearly = false;
			try
			{
				new RichTextFormat(source, 14);
			}
			catch (error:LookupError)
			{
				failedClearly = true;
			}
			Assert.isTrue(failedClearly);
			Assert.equals(0, Lambda.count(Font._resolvedFontRequests));
		}
		catch (error:Dynamic)
		{
			Font._resolvedFontRequests = originalRequests;
			throw error;
		}
		Font._resolvedFontRequests = originalRequests;
	}

	public function testDefaultFormatKeepsHistoricDefaultFamily():Void
	{
		Assert.equals("Times New Roman", Font.DEFAULT_FONT_NAME);
		Assert.equals(Font.DEFAULT_FONT_NAME, RichTextFormat.defaultTextFormat.font);
	}

	public function testResolveAnyAvailableFontPrefersRegularRegisteredFont():Void
	{
		var originalRegisteredFontsByName = Font._registeredFontsByName;
		var originalSystemFontsByName = Font._systemFontsByName;
		var originalResolvedFontRequests = Font._resolvedFontRequests;

		var boldFont = new Font();
		boldFont.setupSynthetic(Font.FONT_TYPE_DEVICE, "test", "Graphaxe Test Bold", Font.FONT_STYLE_BOLD, false, "test|bold", null);
		var regularFont = new Font();
		regularFont.setupSynthetic(Font.FONT_TYPE_DEVICE, "test", "Graphaxe Test Regular", Font.FONT_STYLE_REGULAR, false, "test|regular", null);

		try {
			Font._registeredFontsByName = [];
			Font._systemFontsByName = [];
			Font._resolvedFontRequests = [];
			Font._registerNamedFont(Font._registeredFontsByName, boldFont);
			Font._registerNamedFont(Font._registeredFontsByName, regularFont);

			var resolved = Font.resolveAnyAvailableFont();
			Assert.notNull(resolved);
			Assert.equals("Graphaxe Test Regular", resolved.fontName);
		} catch (error:Dynamic) {
			Font._registeredFontsByName = originalRegisteredFontsByName;
			Font._systemFontsByName = originalSystemFontsByName;
			Font._resolvedFontRequests = originalResolvedFontRequests;
			throw error;
		}

		Font._registeredFontsByName = originalRegisteredFontsByName;
		Font._systemFontsByName = originalSystemFontsByName;
		Font._resolvedFontRequests = originalResolvedFontRequests;
	}
}
