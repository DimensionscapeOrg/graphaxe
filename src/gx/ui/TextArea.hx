package gx.ui;

import gx.display.DisplayObject;
import gx.events.Event;
import gx.events.MouseEvent;
import gx.events.PointerEvent;
import gx.events.PointerPhase;
import gx.math.Rectangle;
import gx.text.TextFieldAutoSize;
import gx.utils.Align;
import gx.utils.Padding;

/**
 * Multiline editable text area with themeable chrome and an optional vertical scrollbar.
 *
 * The control owns the stable outer bounds, padding, background, and scrollbar.
 * The internal rich text field remains the focused editor for selection and input.
 *
 * @event Event.CHANGE Dispatched when the text value changes.
 */
class TextArea extends BaseTextEditorControl
{
	private static inline final TEXT_VERTICAL_CLIP_BUFFER:Float = 2.0;

	/** Minimum measured height. */
	public var minHeight:Float = 96.0;
	/** Minimum measured width. */
	public var minWidth:Float = 180.0;
	/** Gap between the text viewport and scrollbar. */
	public var scrollBarGap(get, set):Float;
	/** Whether a vertical scrollbar should be shown when text overflows. */
	public var showScrollBar(get, set):Bool;
	/** Vertical scrollbar used when content overflows. */
	public var verticalScrollBar(default, null):ScrollBar;

	private var scrollBarGapValue:Float = 8.0;
	private var showScrollBarValue:Bool = true;
	private var suppressScrollBarEvent:Bool = false;

	/**
	 * Creates a text area.
	 *
	 * @param text Initial plain text value.
	 * @param applyThemeNow Whether the current theme should be applied immediately.
	 */
	public function new(text:String = "", applyThemeNow:Bool = true)
	{
		// The theme styles the scroll bar, so it is applied below, once the scroll bar exists.
		super(text, false, new Padding(10.0, 10.0, 8.0, 8.0), true, true, TextFieldAutoSize.NONE, false);

		verticalScrollBar = new ScrollBar(Orientation.VERTICAL);
		verticalScrollBar.visible = false;
		verticalScrollBar.stepSize = 1.0;
		verticalScrollBar.addEventListener(Event.SCROLL, onScrollBarScroll);
		verticalScrollBar.addEventListener(MouseEvent.MOUSE_DOWN, onScrollBarMouseDown);
		verticalScrollBar.addEventListener(PointerEvent.POINTER, onScrollBarPointer);
		super.addChild(verticalScrollBar);

		addEventListener(MouseEvent.MOUSE_WHEEL, onMouseWheelTextArea);

		if (applyThemeNow)
		{
			__setAutomaticTheme(true);
			applyCurrentTheme();
		}
	}

	public override function dispose():Void
	{
		removeEventListener(MouseEvent.MOUSE_WHEEL, onMouseWheelTextArea);
		if (verticalScrollBar != null)
		{
			verticalScrollBar.removeEventListener(Event.SCROLL, onScrollBarScroll);
			verticalScrollBar.removeEventListener(MouseEvent.MOUSE_DOWN, onScrollBarMouseDown);
			verticalScrollBar.removeEventListener(PointerEvent.POINTER, onScrollBarPointer);
		}
		super.dispose();
	}

	@:noCompletion
	@:dox(hide)
	public override function draw():Void
	{
		prepareTextEditorDraw();

		setMeasuredSize(minWidth, minHeight);

		var actualWidth = getActualWidth();
		var actualHeight = getActualHeight();
		applySizeToSkin(getCurrentSkin(), actualWidth, actualHeight);

		var contentX = padding.left;
		var contentY = padding.top;
		var contentWidth = Math.max(1.0, actualWidth - padding.left - padding.right);
		var contentHeight = Math.max(1.0, actualHeight - padding.top - padding.bottom);

		layoutEditorViewport(contentX, contentY, contentWidth, contentHeight);
		var needsScrollBar = showScrollBarValue && textDisplay.maxScrollV > 1;
		if (needsScrollBar)
		{
			var reservedWidth = Math.max(1.0, verticalScrollBar.thickness + scrollBarGapValue);
			layoutEditorViewport(contentX, contentY, Math.max(1.0, contentWidth - reservedWidth), contentHeight);
		}

		verticalScrollBar.visible = needsScrollBar;
		verticalScrollBar.enabled = enabled;
		if (needsScrollBar)
		{
			verticalScrollBar.x = actualWidth - padding.right - verticalScrollBar.thickness;
			verticalScrollBar.y = contentY;
			verticalScrollBar.setSize(verticalScrollBar.thickness, contentHeight);
		}

		syncScrollBarMetrics();

		getTextClipHost().alpha = enabled ? 1.0 : alphaWhenDisabled;
		verticalScrollBar.alpha = enabled ? 1.0 : alphaWhenDisabled;
		getBackgroundHost().alpha = enabled ? 1.0 : alphaWhenDisabled;
	}

	override function afterTextSynchronized():Void
	{
		syncScrollBarMetrics();
	}

	override function set_enabled(value:Bool):Bool
	{
		var result = super.set_enabled(value);
		if (verticalScrollBar != null) verticalScrollBar.enabled = result;
		return result;
	}

	private function layoutEditorViewport(x:Float, y:Float, width:Float, height:Float):Void
	{
		layoutTextViewport(x, y, width, height);
		getTextClipHost().clipRect = new Rectangle(0.0, -TEXT_VERTICAL_CLIP_BUFFER, width, height + TEXT_VERTICAL_CLIP_BUFFER * 2.0);
		textDisplay.x = 0.0;
		textDisplay.y = 0.0;
		textDisplay.width = width;
		textDisplay.height = height;
	}

	private function syncScrollBarMetrics():Void
	{
		if (verticalScrollBar == null || textDisplay == null) return;
		var maxScroll = Math.max(1, textDisplay.maxScrollV);
		var currentScroll = Math.max(1, Math.min(textDisplay.scrollV, maxScroll));
		var bottomScroll = Math.max(currentScroll, textDisplay.bottomScrollV);
		var page = Math.max(1.0, bottomScroll - currentScroll + 1.0);

		suppressScrollBarEvent = true;
		verticalScrollBar.minimum = 0.0;
		verticalScrollBar.maximum = Math.max(0.0, maxScroll - 1.0);
		verticalScrollBar.pageSize = page;
		verticalScrollBar.value = currentScroll - 1.0;
		suppressScrollBarEvent = false;
	}

	private function onScrollBarScroll(_):Void
	{
		if (suppressScrollBarEvent || textDisplay == null || verticalScrollBar == null) return;
		textDisplay.scrollV = Std.int(Math.round(verticalScrollBar.value)) + 1;
		syncScrollBarMetrics();
	}

	private function onScrollBarMouseDown(event:MouseEvent):Void
	{
		releaseTextPointerGesture();
		event.stopPropagation();
	}

	private function onScrollBarPointer(event:Event):Void
	{
		var pointerEvent:PointerEvent = cast event;
		var pointer = pointerEvent.getPointer(verticalScrollBar, PointerPhase.BEGAN);
		if (pointer == null) return;
		releaseTextPointerGesture();
		event.stopPropagation();
	}

	private function onMouseWheelTextArea(event:MouseEvent):Void
	{
		if (!enabled || textDisplay == null || !textDisplay.multiline) return;
		var maxScroll = Std.int(Math.max(1, textDisplay.maxScrollV));
		if (maxScroll <= 1) return;
		var delta = Std.int(event.deltaY);
		if (delta == 0) return;

		var previousScroll = textDisplay.scrollV;
		var nextScroll = previousScroll - delta;
		if (nextScroll < 1) nextScroll = 1;
		else if (nextScroll > maxScroll) nextScroll = maxScroll;
		if (nextScroll == previousScroll) return;

		textDisplay.scrollV = nextScroll;
		syncScrollBarMetrics();
		event.stopPropagation();
	}

	private function releaseTextPointerGesture():Void
	{
		if (textDisplay == null || !textDisplay.selectable) return;
		textDisplay.selectable = false;
		textDisplay.selectable = true;
	}

	private function get_scrollBarGap():Float
	{
		return scrollBarGapValue;
	}

	private function set_scrollBarGap(value:Float):Float
	{
		scrollBarGapValue = Math.max(0.0, value);
		invalidate();
		return scrollBarGapValue;
	}

	private function get_showScrollBar():Bool
	{
		return showScrollBarValue;
	}

	private function set_showScrollBar(value:Bool):Bool
	{
		if (showScrollBarValue == value) return value;
		showScrollBarValue = value;
		invalidate();
		return value;
	}
}
