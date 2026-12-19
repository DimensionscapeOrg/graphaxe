package cases.ui;

import gx.display.Quad;
import gx.display.DisplayObject;
import gx.display.Stage;
import gx.events.Event;
import gx.ui.Control;
import gx.ui.List;
import gx.ui.ListItemRenderer;
import gx.ui.DataProvider;
import gx.ui.ScrollBar;
import gx.ui.ScrollContainer;
import gx.ui.Orientation;
import gx.ui.Theme;
import utest.Assert;
import utest.Test;

class ScrollContainerTest extends Test
{
	public function testAScrollIsHeardOnce():Void
	{
		var stage = new Stage(400, 400);
		var container = new ScrollContainer();
		container.verticalScrollBar = new ScrollBar(Orientation.VERTICAL);
		container.horizontalScrollBar = new ScrollBar(Orientation.HORIZONTAL);
		container.setContentSize(500.0, 500.0);
		container.setSize(100.0, 100.0);
		stage.addChild(container);
		var heard:Array<Float> = [];
		container.addEventListener(Event.SCROLL, function(_) heard.push(container.verticalScrollPosition + container.horizontalScrollPosition / 1000));

		container.verticalScrollPosition = 50.0;
		Assert.same([50.0], heard);
		Assert.equals(50.0, container.verticalScrollBar.value);
		container.verticalScrollBar.value = 80.0;
		Assert.same([50.0, 80.0], heard);
		Assert.equals(80.0, container.verticalScrollPosition);
		container.horizontalScrollPosition = 200.0;
		container.horizontalScrollBar.value = 100.0;
		Assert.same([50.0, 80.0, 80.2, 80.1], heard);

		// Less to scroll through takes the position with it, which is no scroll of anybody's
		container.setContentSize(500.0, 120.0);
		Assert.equals(container.verticalScrollBar.maximum, container.verticalScrollPosition);
		Assert.equals(container.verticalScrollPosition, container.verticalScrollBar.value);
		Assert.equals(4, heard.length);
		stage.dispose();
	}

	public function testAScrollBarIsDrawnWithoutSkins():Void
	{
		for (orientation in [Orientation.VERTICAL, Orientation.HORIZONTAL])
		{
			var bar = new ScrollBar(orientation, false);
			bar.validate();
			Assert.equals(bar.thickness, orientation == Orientation.VERTICAL ? bar.width : bar.height);
			// The track alone is a skin as well
			bar.trackSkinFactory = () -> new Quad(1, 1);
			bar.validate();
			Assert.equals(1, bar.numChildren);
		}
	}

	public function testANewThemeReachesTheScrollBars():Void
	{
		var stage = new Stage(400, 400);
		var container = new ScrollContainer();
		container.verticalScrollBar = new ScrollBar(Orientation.VERTICAL);
		container.horizontalScrollBar = new ScrollBar(Orientation.HORIZONTAL);
		var inside = new ScrollBar(Orientation.VERTICAL);
		container.addChild(inside);
		stage.addChild(container);

		var theme = new ListingTheme();
		container.theme = theme;
		Assert.equals(4, theme.styled.length);
		for (control in [container, container.verticalScrollBar, container.horizontalScrollBar, inside])
			Assert.isTrue(theme.styled.contains(control));
		stage.dispose();
	}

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

	public function testShortRowsTakeTheirOwnClicks():Void
	{
		// Rows shorter than a button's minimum hit area: a click in a row picks that row, not the one drawn after it.
		var list = new List<String>(new DataProvider<String>(["a", "b", "c"]), false);
		list.theme = new Theme();
		list.applyCurrentTheme();
		list.verticalScrollBar = null;
		list.itemHeight = 13.0;
		list.setSize(80.0, 39.0);
		list.validate();
		for (row in 0...3)
		{
			var hit:DisplayObject = list.hitTest(40.0, row * 13.0 + 6.5);
			while (hit != null && !Std.isOfType(hit, ListItemRenderer)) hit = hit.parent;
			var renderer:ListItemRenderer<String> = cast hit;
			Assert.notNull(renderer);
			if (renderer != null) Assert.equals(["a", "b", "c"][row], renderer.data);
		}
	}
}

private class ListingTheme extends Theme
{
	public var styled:Array<Control> = [];

	public override function styleControl(control:Control):Void
	{
		styled.push(control);
	}
}
