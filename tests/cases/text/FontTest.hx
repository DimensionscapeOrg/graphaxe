package cases.text;

import gx.text.Font;
import gx.text.RichTextFormat;
import gx.text._internal.SystemFontFace;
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
		var originalSystem = Font._systemFacesByName;
		var fallback = new Font();
		fallback.setupSynthetic(Font.FONT_TYPE_DEVICE, "test", "Graphaxe Test Fallback", Font.FONT_STYLE_REGULAR, false, "test|fallback", null);
		try
		{
			Font._resolvedFontRequests = [];
			Font._registeredFontsByName = ["graphaxe test fallback" => fallback];
			Font._systemFacesByName = [];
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
			Font._systemFacesByName = originalSystem;
			throw error;
		}
		Font._resolvedFontRequests = originalRequests;
		Font._registeredFontsByName = originalRegistered;
		Font._systemFacesByName = originalSystem;
	}

	public function testSystemFontsAreLoadedOnlyWhenAskedFor():Void
	{
		var originalFaces = Font._systemFacesByName, originalRequests = Font._resolvedFontRequests, originalLoad = Font._loadSystemFontFile;
		var originalRegistered = Font._registeredFontsByName;
		var loads:Array<String> = [];
		function restore():Void
		{
			Font._registeredFontsByName = originalRegistered;
			Font._systemFacesByName = originalFaces;
			Font._resolvedFontRequests = originalRequests;
			Font._loadSystemFontFile = originalLoad;
		}
		try
		{
			Font._resolvedFontRequests = [];
			Font._systemFacesByName = [];
			var faces = [
				new SystemFontFace("bold.ttf", "Graphaxe Test Sans Bold", Font.FONT_STYLE_BOLD),
				new SystemFontFace("regular.ttf", "Graphaxe Test Sans", Font.FONT_STYLE_REGULAR),
				new SystemFontFace("serif.ttf", "Graphaxe Test Serif", Font.FONT_STYLE_REGULAR),
				new SystemFontFace("broken.ttf", "Graphaxe Test Broken", Font.FONT_STYLE_REGULAR)
			];
			for (face in faces) Font._registerNamed(Font._systemFacesByName, face, face.fontName, face.fontStyle, registered -> registered.fontStyle);
			Font._loadSystemFontFile = path ->
			{
				loads.push(path);
				if (path == "broken.ttf") return null;
				var face = faces.filter(face -> face.path == path)[0];
				var font = new Font();
				font.setupSynthetic(Font.FONT_TYPE_DEVICE, "systemFile", face.fontName, face.fontStyle, false, "test|" + path, path);
				return font;
			};
			Assert.equals("regular.ttf", Font._systemFacesByName.get("graphaxe test sans").path, "the family's name goes to its regular face");

			var bold = Font.resolveSystemFont("Graphaxe Test Sans", true, false);
			Assert.equals("bold.ttf", bold._sourceReference);
			Assert.equals("bold.ttf", loads.join(" "), "only the face asked for is loaded");
			Assert.equals(bold, Font.resolveSystemFont("Graphaxe Test Sans Bold", false, false), "and only once");
			Assert.equals("bold.ttf", loads.join(" "));

			Assert.equals("Graphaxe Test Serif", Font.resolve("Graphaxe Test Serif").fontName);
			Assert.equals("bold.ttf serif.ttf", loads.join(" "));

			// One that won't load is tried once
			Assert.isNull(Font.resolveSystemFont("Graphaxe Test Broken", false, false));
			Assert.isNull(Font.resolveSystemFont("Graphaxe Test Broken", false, false));
			Assert.equals("bold.ttf serif.ttf broken.ttf", loads.join(" "));
			Assert.isNull(Font.resolveSystemFont("Graphaxe Test Mono", false, false));
			Assert.equals(3, loads.length);

			// Any font at all loads one, not every one to choose from
			Font._registeredFontsByName = [];
			Assert.notNull(Font.resolveAnyAvailableFont());
			Assert.isTrue(loads.length <= 4, loads.join(" "));
		}
		catch (error:Dynamic)
		{
			restore();
			throw error;
		}
		restore();
	}

	public function testDefaultFormatKeepsHistoricDefaultFamily():Void
	{
		Assert.equals("Times New Roman", Font.DEFAULT_FONT_NAME);
		Assert.equals(Font.DEFAULT_FONT_NAME, RichTextFormat.defaultTextFormat.font);
	}

	public function testResolveAnyAvailableFontPrefersRegularRegisteredFont():Void
	{
		var originalRegisteredFontsByName = Font._registeredFontsByName;
		var originalSystemFontsByName = Font._systemFacesByName;
		var originalResolvedFontRequests = Font._resolvedFontRequests;

		var boldFont = new Font();
		boldFont.setupSynthetic(Font.FONT_TYPE_DEVICE, "test", "Graphaxe Test Bold", Font.FONT_STYLE_BOLD, false, "test|bold", null);
		var regularFont = new Font();
		regularFont.setupSynthetic(Font.FONT_TYPE_DEVICE, "test", "Graphaxe Test Regular", Font.FONT_STYLE_REGULAR, false, "test|regular", null);

		try {
			Font._registeredFontsByName = [];
			Font._systemFacesByName = [];
			Font._resolvedFontRequests = [];
			Font._registerNamedFont(Font._registeredFontsByName, boldFont);
			Font._registerNamedFont(Font._registeredFontsByName, regularFont);

			var resolved = Font.resolveAnyAvailableFont();
			Assert.notNull(resolved);
			Assert.equals("Graphaxe Test Regular", resolved.fontName);
		} catch (error:Dynamic) {
			Font._registeredFontsByName = originalRegisteredFontsByName;
			Font._systemFacesByName = originalSystemFontsByName;
			Font._resolvedFontRequests = originalResolvedFontRequests;
			throw error;
		}

		Font._registeredFontsByName = originalRegisteredFontsByName;
		Font._systemFacesByName = originalSystemFontsByName;
		Font._resolvedFontRequests = originalResolvedFontRequests;
	}
}
