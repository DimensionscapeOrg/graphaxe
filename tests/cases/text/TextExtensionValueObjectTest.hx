package cases.text;

import gx.text.extensions.TextDecorationGlyphOffset;
import gx.text.extensions.TextDecorationLayer;
import gx.text.extensions.TextDecorationRect;
import gx.text.extensions.format.BoolTextFormatExtensionKey;
import gx.text.extensions.format.IntTextFormatExtensionKey;
import gx.text.extensions.format.TextFormatExtensionKey;
import utest.Assert;
import utest.Test;

class TextExtensionValueObjectTest extends Test
{
	private static var keyIdCounter:Int = 0;

	public function testTextFormatExtensionKeyRegistersSlotsAndRejectsBadIds():Void
	{
		var before = TextFormatExtensionKey.getRegisteredKeys();
		var initialCount = before == null ? 0 : before.length;
		var key = new TextFormatExtensionKey(uniqueKeyId("layout"), true, false, false);
		var fallbackValue = { name: "fallback" };
		var directValue = { name: "direct" };

		Assert.equals(initialCount, key.slot);
		Assert.equals(key, TextFormatExtensionKey.getKeyBySlot(initialCount));
		Assert.isNull(TextFormatExtensionKey.getKeyBySlot(-1));
		Assert.isNull(TextFormatExtensionKey.getKeyBySlot(initialCount + 100));
		Assert.equals(true, key.affectsLayout);
		Assert.equals(false, key.affectsShape);
		Assert.equals(false, key.affectsVisual);

		Assert.isTrue(key.cloneValue(directValue) == directValue);
		Assert.isTrue(key.mergeValue(directValue, fallbackValue) == directValue);
		Assert.isTrue(key.mergeValue(null, fallbackValue) == fallbackValue);
		Assert.isTrue(key.valuesEqual("same", "same"));
		Assert.isFalse(key.valuesEqual("left", "right"));
		Assert.equals("", key.valueToCacheKey(null));
		Assert.equals("12", key.valueToCacheKey(12));

		assertThrownString(function():Void
		{
			new TextFormatExtensionKey("");
		}, "TextFormatExtensionKey id must not be empty.");

		var duplicateId = uniqueKeyId("duplicate");
		new TextFormatExtensionKey(duplicateId);
		assertThrownString(function():Void
		{
			new TextFormatExtensionKey(duplicateId);
		}, 'Duplicate TextFormatExtensionKey id "${duplicateId}".');
	}

	public function testBoolAndIntExtensionKeysSpecializeCacheAndEqualityRules():Void
	{
		var boolKey = new BoolTextFormatExtensionKey(uniqueKeyId("bool"), false, true, true);
		var intKey = new IntTextFormatExtensionKey(uniqueKeyId("int"));

		Assert.equals(false, boolKey.affectsLayout);
		Assert.equals(true, boolKey.affectsShape);
		Assert.equals(true, boolKey.affectsVisual);
		Assert.equals("", boolKey.valueToCacheKey(null));
		Assert.equals("1", boolKey.valueToCacheKey(true));
		Assert.equals("0", boolKey.valueToCacheKey(false));

		Assert.isTrue(intKey.valuesEqual(7, 7));
		Assert.isFalse(intKey.valuesEqual(7, 8));
		Assert.equals("", intKey.valueToCacheKey(null));
		Assert.equals("42", intKey.valueToCacheKey(42));
	}

	public function testTextDecorationRecordsKeepFieldValuesIntact():Void
	{
		var offset = new TextDecorationGlyphOffset(1.5, -2.0);
		var rect = new TextDecorationRect(10.0, 20.0, 30.0, 4.0, 0x336699, 0.75, TextDecorationLayer.OVER_TEXT);

		Assert.equals(0, TextDecorationLayer.UNDER_TEXT);
		Assert.equals(1, TextDecorationLayer.OVER_TEXT);

		Assert.floatEquals(1.5, offset.x);
		Assert.floatEquals(-2.0, offset.y);

		Assert.floatEquals(10.0, rect.x);
		Assert.floatEquals(20.0, rect.y);
		Assert.floatEquals(30.0, rect.width);
		Assert.floatEquals(4.0, rect.height);
		Assert.equals(0x336699, rect.color);
		Assert.floatEquals(0.75, rect.alpha);
		Assert.equals(TextDecorationLayer.OVER_TEXT, rect.layer);
	}

	private static function uniqueKeyId(prefix:String):String
	{
		keyIdCounter++;
		return "tests." + prefix + "." + keyIdCounter;
	}

	private static function assertThrownString(callback:Void->Void, expectedMessage:String):Void
	{
		var thrown:Dynamic = null;

		try
		{
			callback();
		}
		catch (error:Dynamic)
		{
			thrown = error;
		}

		Assert.notNull(thrown);
		Assert.equals(expectedMessage, Std.string(thrown));
	}
}
