package cases.system;

import gx.system.Clipboard;
import utest.Assert;
import utest.Test;

class ClipboardTest extends Test
{
	private var originalText:String;

	// Lime reaches the system clipboard through the application window; the runtime test page has no application.
	private static inline function hasApplication():Bool
	{
		return lime.app.Application.current != null && lime.app.Application.current.window != null;
	}

	public function setup():Void
	{
		if (hasApplication()) originalText = Clipboard.text;
	}

	public function teardown():Void
	{
		if (hasApplication()) Clipboard.text = originalText;
	}

	public function testClipboardRoundTripsTextAndClearRestoresEmptyState():Void
	{
		if (!hasApplication())
		{
			// Reported as ignored (a warning would fail the run).
			Assert.results.add(utest.Assertation.Ignore("The clipboard needs a Lime application window."));
			return;
		}

		Clipboard.text = "graphaxe clipboard test";

		Assert.equals("graphaxe clipboard test", Clipboard.text);
		Assert.isTrue(Clipboard.hasText());
		Assert.notNull(Clipboard.onUpdate);

		Clipboard.clear();

		Assert.equals("", Clipboard.text);
		Assert.isFalse(Clipboard.hasText());
	}
}
