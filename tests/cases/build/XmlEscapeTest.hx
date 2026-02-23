package cases.build;

import gx.tools.build.internal.LimeXmlExporter;
import utest.Assert;
import utest.Test;

/**
 * Regression coverage for LimeXmlExporter.escape().
 *
 * escape() previously encoded only `&`, `"`, and `<`, so a newline/CR/tab in an
 * attribute value was silently collapsed to a space by XML attribute-value
 * normalization on re-parse. The fix encodes them as numeric character refs.
 */
@:access(gx.tools.build.internal.LimeXmlExporter)
class XmlEscapeTest extends Test
{
	public function testEscapeEncodesControlCharsAndMarkup():Void
	{
		var out = LimeXmlExporter.escape("a\nb\tc\rd&e\"f<g");

		// control whitespace must be encoded as numeric character references...
		Assert.isTrue(out.indexOf("&#10;") >= 0); // newline
		Assert.isTrue(out.indexOf("&#9;") >= 0); // tab
		Assert.isTrue(out.indexOf("&#13;") >= 0); // carriage return
		// ...and must NOT survive as raw characters that normalization would eat.
		Assert.isTrue(out.indexOf("\n") < 0);
		Assert.isTrue(out.indexOf("\t") < 0);

		// the original markup escaping is intact.
		Assert.isTrue(out.indexOf("&amp;") >= 0);
		Assert.isTrue(out.indexOf("&lt;") >= 0);
	}
}
