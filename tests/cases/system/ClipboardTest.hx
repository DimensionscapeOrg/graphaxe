package cases.system;

import gx.system.Clipboard;
import utest.Assert;
import utest.Test;

class ClipboardTest extends Test
{
	private var originalText:String;

	public function setup():Void
	{
		originalText = Clipboard.text;
	}

	public function teardown():Void
	{
		Clipboard.text = originalText;
	}

	public function testClipboardRoundTripsTextAndClearRestoresEmptyState():Void
	{
		Clipboard.text = "graphaxe clipboard test";

		Assert.equals("graphaxe clipboard test", Clipboard.text);
		Assert.isTrue(Clipboard.hasText());
		Assert.notNull(Clipboard.onUpdate);

		Clipboard.clear();

		Assert.equals("", Clipboard.text);
		Assert.isFalse(Clipboard.hasText());
	}
}
