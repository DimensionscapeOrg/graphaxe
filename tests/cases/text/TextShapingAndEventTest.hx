package cases.text;

import gx.text.AntiAliasType;
import gx.text.engine.TextDirectionMode;
import gx.text.engine.TextShapingSettings;
import gx.text.events.TextEvent;
import gx.text.extensions.semantic.BidiSemanticExtension;
import gx.text.extensions.semantic.ShapeCacheSemanticExtension;
import lime.text.harfbuzz.HBDirection;
import utest.Assert;
import utest.Test;

class TextShapingAndEventTest extends Test
{
	public function testTextFormatAcceptsEnumAndStringAlignment():Void
	{
		for (alignment in [gx.text.TextAlign.LEFT, gx.text.TextAlign.CENTER, gx.text.TextAlign.RIGHT, gx.text.TextAlign.JUSTIFY]) {
			var format = new gx.text.TextFormat("Arial", 18, 0, alignment);
			Assert.equals(alignment, format.align);
		}
		for (alignment in ["left", "center", "right"]) {
			var format = new gx.text.TextFormat("Arial", 18, 0, alignment);
			Assert.equals(alignment, format.horizontalAlign);
		}
	}

	public function testTextShapingSettingsResolveEqualityAndDirectionHelpers():Void
	{
		var defaults = TextShapingSettings.resolve(null);
		var settings = new TextShapingSettings(AntiAliasType.SUBPIXEL, 200.4, -50.2, TextDirectionMode.RTL);
		var same = new TextShapingSettings(AntiAliasType.SUBPIXEL, 200.40005, -50.19995, TextDirectionMode.RTL);
		var different = new TextShapingSettings(AntiAliasType.NORMAL, 200.4, -50.2, TextDirectionMode.RTL);
		var differentDirection = new TextShapingSettings(AntiAliasType.SUBPIXEL, 200.4, -50.2, TextDirectionMode.LTR);

		Assert.isTrue(defaults == TextShapingSettings.DEFAULT);
		Assert.equals(AntiAliasType.NORMAL, defaults.antiAliasType);
		Assert.floatEquals(0.0, defaults.sharpness);
		Assert.floatEquals(0.0, defaults.thickness);
		Assert.equals(TextDirectionMode.AUTO, defaults.directionMode);

		Assert.isTrue(TextShapingSettings.equals(settings, same));
		Assert.isFalse(TextShapingSettings.equals(settings, different));
		Assert.isFalse(TextShapingSettings.equals(settings, differentDirection));
		Assert.equals(settings.cacheKey(), new TextShapingSettings(AntiAliasType.SUBPIXEL, 200.4, -50.2, TextDirectionMode.RTL).cacheKey());
		Assert.notEquals(settings.cacheKey(), different.cacheKey());
		Assert.notEquals(settings.cacheKey(), differentDirection.cacheKey());

		Assert.isTrue(settings.allowsHtml5PhaseBuckets());
		Assert.isFalse(defaults.allowsHtml5PhaseBuckets());
		Assert.equals(HBDirection.RTL, settings.resolveRequestedHarfbuzzDirection());
		Assert.isNull(defaults.resolveRequestedHarfbuzzDirection());
		Assert.equals(HBDirection.RTL, settings.resolveFallbackRunDirection());
		Assert.equals(HBDirection.LTR, defaults.resolveFallbackRunDirection());
		Assert.equals(settings.resolveHarfbuzzLoadFlags(), settings.resolveNativeGlyphLoadFlags());

		Assert.isFalse(defaults.usesNativeGlyphMaskAdjustment());
		Assert.isTrue(new TextShapingSettings(AntiAliasType.NORMAL, 0.01, 0.0).usesNativeGlyphMaskAdjustment());
		Assert.isTrue(new TextShapingSettings(AntiAliasType.NORMAL, 0.0, -0.01).usesNativeGlyphMaskAdjustment());
		Assert.floatEquals(0.02, new TextShapingSettings(AntiAliasType.NORMAL, 0.0, 25.0).resolveNativeGlyphThicknessBias());
		Assert.floatEquals(1.375, new TextShapingSettings(AntiAliasType.NORMAL, 200.0, 0.0).resolveNativeGlyphSharpnessContrast());
		Assert.floatEquals(1.0 / 1.375, new TextShapingSettings(AntiAliasType.NORMAL, -200.0, 0.0).resolveNativeGlyphSharpnessContrast());
	}

	public function testBidiSemanticExtensionReusesOrOverlaysShapingSettings():Void
	{
		var ltr = new BidiSemanticExtension(TextDirectionMode.LTR);
		var rtl = new BidiSemanticExtension(TextDirectionMode.RTL);
		var settings = new TextShapingSettings(AntiAliasType.SUBPIXEL, 8.0, -4.0, TextDirectionMode.LTR);
		var unchanged = ltr.applyShapingSettings(settings);
		var changed = rtl.applyShapingSettings(settings);
		var fromNull = rtl.applyShapingSettings(null);

		Assert.equals("bidi", rtl.getId());
		Assert.notEquals(ltr.getShapeSignature(), rtl.getShapeSignature());

		Assert.isTrue(unchanged == settings);
		Assert.isFalse(changed == settings);
		Assert.equals(AntiAliasType.SUBPIXEL, changed.antiAliasType);
		Assert.floatEquals(8.0, changed.sharpness);
		Assert.floatEquals(-4.0, changed.thickness);
		Assert.equals(TextDirectionMode.RTL, changed.directionMode);
		Assert.equals(TextDirectionMode.LTR, settings.directionMode);

		Assert.equals(AntiAliasType.NORMAL, fromNull.antiAliasType);
		Assert.floatEquals(0.0, fromNull.sharpness);
		Assert.floatEquals(0.0, fromNull.thickness);
		Assert.equals(TextDirectionMode.RTL, fromNull.directionMode);
	}

	public function testTextEventStoresPayloadAndBubblingDefaults():Void
	{
		var link = new TextEvent(TextEvent.LINK, "https://example.test");
		var custom = new TextEvent("copy", "payload", false);

		Assert.equals(TextEvent.LINK, link.type);
		Assert.equals("https://example.test", link.text);
		Assert.isTrue(link.bubbles);
		Assert.isNull(link.data);

		Assert.equals("copy", custom.type);
		Assert.equals("payload", custom.text);
		Assert.isFalse(custom.bubbles);
		Assert.isNull(custom.data);
	}

	public function testShapeCachePolicyPreservesMetricsAndBidiSettings():Void {
		var original = new TextShapingSettings(AntiAliasType.SUBPIXEL, 8, -4, TextDirectionMode.RTL);
		var disabled = new ShapeCacheSemanticExtension(false);
		var settings = disabled.applyShapingSettings(original);
		Assert.isTrue(original.cacheShapes);
		Assert.isFalse(settings.cacheShapes);
		Assert.isFalse(TextShapingSettings.equals(original, settings));
		// Admission policy must not fragment glyph raster caches or change shape identity.
		Assert.equals(original.cacheKey(), settings.cacheKey());
		Assert.isTrue(disabled.applyShapingSettings(settings) == settings);
		var ltr = new BidiSemanticExtension(TextDirectionMode.LTR).applyShapingSettings(settings);
		Assert.isFalse(ltr.cacheShapes);
		Assert.equals(TextDirectionMode.LTR, ltr.directionMode);
		Assert.equals(AntiAliasType.SUBPIXEL, ltr.antiAliasType);
		Assert.floatEquals(8, ltr.sharpness);
		Assert.floatEquals(-4, ltr.thickness);
	}
}
