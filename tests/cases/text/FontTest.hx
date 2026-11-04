package cases.text;

import gx.text.Font;
import gx.text.RichTextFormat;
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
		var originalRegistered = Font._registeredFontsByName;
		var originalSystem = Font._systemFontsByName;
		var fallback = new Font();
		fallback.setupSynthetic(Font.FONT_TYPE_DEVICE, "test", "Graphaxe Test Fallback", Font.FONT_STYLE_REGULAR, false, "test|fallback", null);
		try
		{
			Font._resolvedFontRequests = [];
			Font._registeredFontsByName = ["graphaxe test fallback" => fallback];
			Font._systemFontsByName = [];
			var source = "assets/fonts/graphaxe-missing-test.ttf";
			Assert.isNull(Font.resolve(source));
			Assert.equals(0, Lambda.count(Font._resolvedFontRequests));
			// The format still builds, on the fallback face, and neither the font request nor the format state is
			// cached, so the source resolves once its library is registered
			var format = new RichTextFormat(source, 14);
			Assert.notNull(format);
			Assert.equals(0, Lambda.count(Font._resolvedFontRequests));
			Assert.isFalse(@:privateAccess RichTextFormat._resolvedStateByKey.exists(source + "|14|b0|i0"));
		}
		catch (error:Dynamic)
		{
			Font._resolvedFontRequests = originalRequests;
			Font._registeredFontsByName = originalRegistered;
			Font._systemFontsByName = originalSystem;
			throw error;
		}
		Font._resolvedFontRequests = originalRequests;
		Font._registeredFontsByName = originalRegistered;
		Font._systemFontsByName = originalSystem;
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
