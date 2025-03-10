package cases.text;

import gx.text.StyleSheet;
import utest.Assert;
import utest.Test;

class StyleSheetTest extends Test
{
	public function testStyleSheetStoresRemovesAndSortsSelectorStyles():Void
	{
		var sheet = new StyleSheet();
		var heading = { fontWeight: "bold", color: 0x334455 };
		var body = { fontStyle: "italic" };

		Assert.same([], sheet.styleNames);
		Assert.isNull(sheet.getStyle(null));
		Assert.isNull(sheet.getStyle("h1"));

		sheet.setStyle(null, heading);
		sheet.setStyle("", heading);
		Assert.same([], sheet.styleNames);

		sheet.setStyle("p", body);
		sheet.setStyle("h1", heading);
		Assert.same(["h1", "p"], sheet.styleNames);
		Assert.equals(heading, sheet.getStyle("h1"));
		Assert.equals(body, sheet.getStyle("p"));

		var replacement = { fontWeight: "normal" };
		sheet.setStyle("h1", replacement);
		Assert.equals(replacement, sheet.getStyle("h1"));
		Assert.same(["h1", "p"], sheet.styleNames);

		sheet.setStyle("p", null);
		Assert.isNull(sheet.getStyle("p"));
		Assert.same(["h1"], sheet.styleNames);

		sheet.clear();
		Assert.same([], sheet.styleNames);
		Assert.isNull(sheet.getStyle("h1"));
	}
}
