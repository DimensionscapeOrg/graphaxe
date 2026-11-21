package cases.ui;

import gx.display.Quad;
import gx.ui.List;
import gx.ui.ScrollBar;
import gx.ui.ScrollContainer;
import gx.ui.Orientation;
import gx.ui.Theme;
import utest.Assert;
import utest.Test;

class ScrollContainerTest extends Test
{
	public function testReplacedScrollBarsLeaveTheContainer():Void
	{
		var list = new List<String>();
		var bar = list.verticalScrollBar;
		Assert.equals(list, bar.parent);

		list.verticalScrollBar = null;
		Assert.isNull(bar.parent);

		var container = new ScrollContainer();
		var horizontal = new ScrollBar(Orientation.HORIZONTAL);
		container.horizontalScrollBar = horizontal;
		container.horizontalScrollBar = new ScrollBar(Orientation.HORIZONTAL);
		Assert.isNull(horizontal.parent);
	}

	public function testReplacedBackgroundSkinLeavesTheContainer():Void
	{
		var container = new ScrollContainer();
		var first = new Quad(1, 1, 0x000000);
		container.backgroundSkinFactory = () -> first;
		container.validate();
		Assert.equals(container, first.parent);

		container.backgroundSkinFactory = () -> new Quad(1, 1, 0xFFFFFF);
		Assert.isNull(first.parent);
	}

	public function testListWithoutThemeNowKeepsItsOwnSettings():Void
	{
		// Made unthemed, a list's own settings stand: no default theme's gap or row height under the theme given it.
		var list = new List<String>(null, false);
		list.itemHeight = 14.0;
		list.theme = new Theme();
		list.applyCurrentTheme();
		Assert.equals(0.0, list.gap);
		Assert.equals(14.0, list.itemHeight);
	}
}
