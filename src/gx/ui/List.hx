package gx.ui;

import lime.ui.KeyCode;
import haxe.ds.IntMap;
import gx.events.Event;
import gx.ui.DataProviderChange.DataProviderChangeKind;
import gx.events.KeyboardEvent;

/**
 * Scrollable single-selection list control.
 *
 * The list virtualizes its item renderers, reusing renderer instances as rows enter and
 * leave the viewport.
 *
 * @event Event.CHANGE Dispatched when the selected row changes.
 * @event Event.TRIGGERED Dispatched when the current row is activated by pointer or keyboard input.
 */
class List<T> extends ScrollContainer
{
	/** The collection displayed by the list. */
	public var dataProvider(get, set):DataProvider<T>;
	/** Vertical spacing between adjacent rows. */
	public var gap(get, set):Float;
	/** Fixed height applied to each visible item renderer. */
	public var itemHeight(get, set):Float;
	/** Factory used to create item renderer instances on demand. */
	public var itemRendererFactory:Void->ListItemRenderer<T>;
	/** Optional label resolver used instead of `Std.string(item)`. */
	public var labelFunction:T->String;
	/** Maximum number of rows shown before vertical scrolling is required. */
	public var maxVisibleItems:Int = 6;
	/** The currently selected row index, or `-1` when nothing is selected. */
	public var selectedIndex(get, set):Int;
	/** The currently selected item, or `null` when nothing is selected. */
	public var selectedItem(get, never):T;

	private var activeRenderers:IntMap<ListItemRenderer<T>> = new IntMap();
	private var dataProviderValue:DataProvider<T>;
	private var gapValue:Float = 0.0;
	private var itemHeightValue:Float = 34.0;
	private var rendererPool:Array<ListItemRenderer<T>> = [];
	private var selectedIndexValue:Int = -1;

	/**
	 * Creates a new list.
	 *
	 * @param dataProvider Optional initial collection to display.
	 * @param applyThemeNow Set to `false` to set the list's theme and properties first, and apply it yourself
	 *                      (`applyCurrentTheme`): the runtime's theme is then not applied over them.
	 */
	public function new(?dataProvider:DataProvider<T>, applyThemeNow:Bool = true)
	{
		super(false);
		dragScrollEnabled = false;
		addEventListener(KeyboardEvent.KEY_DOWN, onKeyDownList);
		verticalScrollBar = new ScrollBar(Orientation.VERTICAL);
		this.dataProvider = dataProvider;
		itemRendererFactory = function()
		{
			return new ListItemRenderer<T>();
		};
		if (applyThemeNow)
		{
			__setAutomaticTheme(true);
			applyCurrentTheme();
		}
		invalidate();
	}

	/** @inheritDoc */
	public override function dispose():Void
	{
		removeEventListener(KeyboardEvent.KEY_DOWN, onKeyDownList);
		if (dataProviderValue != null) dataProviderValue.removeEventListener(Event.CHANGE, onDataProviderChange);
		for (renderer in activeRenderers)
		{
			renderer.removeEventListener(Event.TRIGGERED, onRendererTriggered);
		}
		for (renderer in rendererPool)
		{
			renderer.removeEventListener(Event.TRIGGERED, onRendererTriggered);
			renderer.dispose();
		}
		rendererPool.resize(0);
		super.dispose();
	}

	/**
	 * Resolves the label shown for a specific item.
	 *
	 * @param item The item being rendered.
	 * @return The label text for the renderer.
	 */
	public function itemToLabel(item:T):String
	{
		if (labelFunction != null) return labelFunction(item);
		return item != null ? Std.string(item) : "";
	}

	/** @inheritDoc */
	@:dox(hide)
	public override function measureWidth(contentWidth:Float):Float
	{
		return Math.max(minWidth, hasExplicitWidth() ? getExplicitWidth() : minWidth);
	}

	/** @inheritDoc */
	@:dox(hide)
	public override function measureHeight(contentHeight:Float):Float
	{
		var visibleCount = Std.int(Math.max(1, maxVisibleItems));
		var visibleHeight = getTotalHeightForCount(visibleCount);
		return hasExplicitHeight() ? getExplicitHeight() : Math.max(minHeight, Math.min(contentHeight, visibleHeight));
	}

	/** @inheritDoc */
	@:noCompletion
	@:dox(hide)
	public override function draw():Void
	{
		var length = dataProviderValue != null ? dataProviderValue.length : 0;
		var desiredWidth = hasExplicitWidth() ? getExplicitWidth() : Math.max(minWidth, 180.0);
		setContentSize(desiredWidth, getTotalHeightForCount(length));
		super.draw();
		updateVisibleRenderers();
	}

	private function updateVisibleRenderers():Void
	{
		var length = dataProviderValue != null ? dataProviderValue.length : 0;
		if (length == 0)
		{
			recycleAllRenderers();
			selectedIndexValue = -1;
			return;
		}

		var stride = getItemStride();
		var startIndex = Std.int(Math.floor(verticalScrollPosition / stride));
		var endIndex = Std.int(Math.floor((verticalScrollPosition + viewPortHeight - 0.0001) / stride));
		if (startIndex < 0) startIndex = 0;
		if (endIndex >= length) endIndex = length - 1;

		var visible:Array<Int> = [];
		for (index in startIndex...endIndex + 1) visible.push(index);

		var toRecycle:Array<Int> = [];
		for (index in activeRenderers.keys())
		{
			if (visible.indexOf(index) == -1) toRecycle.push(index);
		}
		for (index in toRecycle)
		{
			var renderer = activeRenderers.get(index);
			if (renderer != null)
			{
				renderer.removeFromParent();
				activeRenderers.remove(index);
				rendererPool.push(renderer);
			}
		}

		for (index in visible)
		{
			var renderer = activeRenderers.get(index);
			if (renderer == null)
			{
				renderer = rendererPool.length > 0 ? rendererPool.pop() : itemRendererFactory();
				renderer.focusable = false;
				renderer.toggle = true;
				renderer.addEventListener(Event.TRIGGERED, onRendererTriggered);
				__getContentViewUnsafe().addChild(renderer);
				activeRenderers.set(index, renderer);
			}

			renderer.owner = this;
			renderer.index = index;
			renderer.data = dataProviderValue.getItemAt(index);
			renderer.enabled = enabled;
			renderer.focusable = false;
			renderer.selected = index == selectedIndexValue;
			renderer.setSize(viewPortWidth, itemHeightValue);
			// Rows tile the list, so each takes the pointer over its own row only: a button's touch-sized minimum hit
			// area would reach over the rows next to it, and the row drawn after would take their clicks.
			renderer.minHitAreaSize = 0.0;
			renderer.x = 0.0;
			renderer.y = index * stride;
		}
	}

	private function recycleAllRenderers():Void
	{
		for (index in activeRenderers.keys())
		{
			var renderer = activeRenderers.get(index);
			if (renderer != null)
			{
				renderer.removeFromParent();
				rendererPool.push(renderer);
			}
		}
		activeRenderers = new IntMap();
	}

	private function onRendererTriggered(event:Event):Void
	{
		// The renderer's TRIGGERED bubbles up to the list; the list dispatches its own, so stop the renderer's here.
		event.stopPropagation();
		if (isDraggingContent) return;
		var renderer:ListItemRenderer<T> = cast event.currentTarget;
		selectedIndex = renderer.index;
		dispatchEventWith(Event.TRIGGERED);
	}

	private function onDataProviderChange(event:Event):Void
	{
		// Keep the selection on its item when rows move; clear it when the item goes away.
		var change:DataProviderChange = event != null ? Std.downcast(event.data, DataProviderChange) : null;
		var length = dataProviderValue != null ? dataProviderValue.length : 0;
		var nextIndex = DataProviderChange.followIndex(selectedIndexValue, change, length);
		var itemReplaced = change != null && change.kind == REPLACED && change.index == selectedIndexValue;
		if (nextIndex != selectedIndexValue || itemReplaced) applySelectionChange(nextIndex);
		invalidate();
	}

	private function onKeyDownList(event:Event):Void
	{
		if (!enabled || !isFocused) return;
		var length = dataProviderValue != null ? dataProviderValue.length : 0;
		if (length == 0) return;
		validate();
		var stride = getItemStride();
		var visibleCount = Std.int(Math.max(1, Math.floor(viewPortHeight / (stride > 0.0 ? stride : 1.0))));
		var nextIndex = selectedIndexValue;
		switch ((cast event : KeyboardEvent).keyCode)
		{
			case KeyCode.UP:
				nextIndex = selectedIndexValue <= 0 ? 0 : selectedIndexValue - 1;
			case KeyCode.DOWN:
				nextIndex = selectedIndexValue < 0 ? 0 : selectedIndexValue + 1;
			case KeyCode.PAGE_UP:
				nextIndex = selectedIndexValue < 0 ? 0 : Std.int(Math.max(0, selectedIndexValue - visibleCount));
			case KeyCode.PAGE_DOWN:
				nextIndex = selectedIndexValue < 0 ? 0 : selectedIndexValue + visibleCount;
			case KeyCode.HOME:
				nextIndex = 0;
			case KeyCode.END:
				nextIndex = length - 1;
			case KeyCode.SPACE, KeyCode.RETURN, KeyCode.NUMPAD_ENTER:
				if (selectedIndexValue < 0) selectedIndex = 0;
				dispatchEventWith(Event.TRIGGERED);
				return;
			default:
				return;
		}

		selectedIndex = nextIndex;
		ensureSelectionVisible();
	}

	private function ensureSelectionVisible():Void
	{
		if (selectedIndexValue < 0) return;
		validate();
		var stride = getItemStride();
		var itemTop = selectedIndexValue * stride;
		var itemBottom = itemTop + itemHeightValue;
		var nextScroll = verticalScrollPosition;
		if (itemTop < verticalScrollPosition)
		{
			nextScroll = itemTop;
		}
		else if (itemBottom > verticalScrollPosition + viewPortHeight)
		{
			nextScroll = itemBottom - viewPortHeight;
		}
		verticalScrollPosition = nextScroll;
	}

	private function get_dataProvider():DataProvider<T>
	{
		return dataProviderValue;
	}

	private function set_dataProvider(value:DataProvider<T>):DataProvider<T>
	{
		if (dataProviderValue == value) return value;
		if (dataProviderValue != null) dataProviderValue.removeEventListener(Event.CHANGE, onDataProviderChange);
		dataProviderValue = value;
		if (dataProviderValue != null) dataProviderValue.addEventListener(Event.CHANGE, onDataProviderChange);
		// The old selection indexed the old items.
		if (selectedIndexValue >= 0) applySelectionChange(-1);
		invalidate();
		return value;
	}

	private function get_itemHeight():Float
	{
		return itemHeightValue;
	}

	private function set_itemHeight(value:Float):Float
	{
		itemHeightValue = value > 0.0 ? value : 34.0;
		invalidate();
		return value;
	}

	private inline function getItemStride():Float
	{
		return itemHeightValue + gapValue;
	}

	private inline function getTotalHeightForCount(count:Int):Float
	{
		if (count <= 0) return 0.0;
		return count * itemHeightValue + (count - 1) * gapValue;
	}

	private function get_gap():Float
	{
		return gapValue;
	}

	private function set_gap(value:Float):Float
	{
		gapValue = value >= 0.0 ? value : 0.0;
		invalidate();
		return gapValue;
	}

	private function get_selectedIndex():Int
	{
		return selectedIndexValue;
	}

	private function set_selectedIndex(value:Int):Int
	{
		var length = dataProviderValue != null ? dataProviderValue.length : 0;
		if (length == 0) value = -1;
		else
		{
			if (value < -1) value = -1;
			if (value >= length) value = length - 1;
		}
		if (selectedIndexValue == value)
		{
			for (renderer in activeRenderers)
			{
				renderer.selected = renderer.index == value;
			}
			return value;
		}
		selectedIndexValue = value;
		for (renderer in activeRenderers)
		{
			renderer.selected = renderer.index == value;
		}
		dispatchEventWith(Event.CHANGE);
		ensureSelectionVisible();
		return value;
	}

	private function applySelectionChange(index:Int):Void
	{
		selectedIndexValue = index;
		for (renderer in activeRenderers)
		{
			renderer.selected = renderer.index == index;
		}
		dispatchEventWith(Event.CHANGE);
	}

	private function get_selectedItem():T
	{
		return dataProviderValue != null && selectedIndexValue >= 0 ? dataProviderValue.getItemAt(selectedIndexValue) : null;
	}

	private override function set_enabled(value:Bool):Bool
	{
		var result = super.set_enabled(value);
		for (renderer in activeRenderers)
		{
			renderer.enabled = result;
		}
		for (renderer in rendererPool)
		{
			renderer.enabled = result;
		}
		invalidate();
		return result;
	}
}
