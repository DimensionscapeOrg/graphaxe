package gx.text._internal.ui;

import gx.display.Image;
import gx.display.Sprite;
import gx.display.Stage;
import gx.events.MouseEvent;
import gx.events.Event;
import gx.events.PointerEvent;
import gx.events.PointerPhase;
import gx.text.TextField;
import gx.text.TextFieldAutoSize;
import gx.text.TextFormat;
import gx.textures.Texture;
import gx.utils.Align;

class TextContextMenuAction {
	public var id:String;
	public var label:String;
	public var enabled:Bool;
	public var separatorBefore:Bool;

	public function new(id:String, label:String, enabled:Bool = true, separatorBefore:Bool = false) {
		this.id = id;
		this.label = label;
		this.enabled = enabled;
		this.separatorBefore = separatorBefore;
	}
}

private class TextContextMenuItemRenderer extends Sprite {
	public var action(default, null):TextContextMenuAction;

	private var _hitArea:Image;
	private var _background:Image;
	private var _labelField:TextField;
	private var _pressed:Bool = false;
	private var _hovered:Bool = false;

	public function new(width:Float, height:Float, action:TextContextMenuAction) {
		super();
		this.action = action;
		interactive = action.enabled;
		interactiveChildren = false;

		_hitArea = new Image(Texture.sharedWhitePixel());
		_hitArea.color = 0xFFFFFF;
		_hitArea.width = width;
		_hitArea.height = height;
		_hitArea.alpha = 0.0;
		addChild(_hitArea);

		_background = new Image(Texture.sharedWhitePixel());
		_background.color = 0xDCEBFF;
		_background.width = width;
		_background.height = height;
		_background.alpha = 0.0;
		_background.interactive = false;
		addChild(_background);

		_labelField = TextContextMenuOverlay.createLabel(action.label, action.enabled);
		_labelField.x = TextContextMenuOverlay.PADDING_X;
		_labelField.y = Math.floor((height - _labelField.height) * 0.5) - 1.0;
		addChild(_labelField);

		if (action.enabled) {
			addEventListener(PointerEvent.POINTER, this_onPointer);
		}
	}

	public override function dispose():Void {
		removeEventListener(PointerEvent.POINTER, this_onPointer);
		super.dispose();
	}

	private function this_onPointer(event:Event):Void {
		var pointerEvent:PointerEvent = cast event;
		var hoverPointer = pointerEvent.getPointer(this, PointerPhase.HOVER);
		var beganPointer = pointerEvent.getPointer(this, PointerPhase.BEGAN);
		var endedPointer = pointerEvent.getPointer(this, PointerPhase.ENDED);

		if (beganPointer != null) {
			_pressed = true;
		}

		if (endedPointer != null) {
			var inside = endedPointer.targets(this);
			var shouldTrigger = _pressed && inside;
			_pressed = false;
			_hovered = inside;
			_refreshVisualState();
			if (shouldTrigger) {
				dispatchBubble(Event.TRIGGERED, action.id);
			}
			return;
		}

		if (pointerEvent.getPointer(this, PointerPhase.MOVED) == null
			&& pointerEvent.getPointer(this, PointerPhase.STATIONARY) == null
			&& hoverPointer == null
			&& beganPointer == null) {
			if (!_pressed) {
				_hovered = false;
			}
		} else {
			_hovered = hoverPointer != null || beganPointer != null || _pressed;
		}

		_refreshVisualState();
	}

	private function _refreshVisualState():Void {
		_background.alpha = (_pressed || _hovered) ? 1.0 : 0.0;
	}
}

class TextContextMenuOverlay extends Sprite {
	public static inline var ACTION:String = "textContextMenuAction";
	public static inline var PADDING_X:Float = 14.0;
	public static inline var PADDING_Y:Float = 7.0;

	/** A press of any button outside the menu closes it. */
	private static final PRESSES:Array<String> = [MouseEvent.MOUSE_DOWN, MouseEvent.MIDDLE_MOUSE_DOWN, MouseEvent.RIGHT_MOUSE_DOWN];
	private static inline var ITEM_HEIGHT:Float = 27.0;
	private static inline var SEPARATOR_GAP:Float = 8.0;
	private static inline var SEPARATOR_INSET:Float = 8.0;
	private static inline var MENU_MIN_WIDTH:Float = 150.0;
	private static inline var MENU_MARGIN:Float = 8.0;

	private var _shadow:Image;
	private var _background:Image;
	private var _menuHitArea:Image;
	private var _content:Sprite;
	private var _rows:Array<TextContextMenuItemRenderer>;
	private var _separators:Array<Image>;
	private var _menuX:Float = 0.0;
	private var _menuY:Float = 0.0;
	private var _menuWidth:Float = MENU_MIN_WIDTH;
	private var _menuHeight:Float = 0.0;

	public function new() {
		super();
		interactive = true;
		interactiveChildren = true;

		_shadow = new Image(Texture.sharedWhitePixel());
		_shadow.color = 0x000000;
		_shadow.alpha = 0.10;
		_shadow.interactive = false;

		_background = new Image(Texture.sharedWhitePixel());
		_background.color = 0xFFFFFF;
		_background.interactive = false;

		_menuHitArea = new Image(Texture.sharedWhitePixel());
		_menuHitArea.color = 0xFFFFFF;
		_menuHitArea.alpha = 0.0;

		_content = new Sprite();
		_content.interactive = true;
		_content.interactiveChildren = true;
		_content.addEventListener(Event.TRIGGERED, content_onTriggered);

		_rows = [];
		_separators = [];

		addChild(_shadow);
		addChild(_background);
		addChild(_menuHitArea);
		addChild(_content);
	}

	public override function dispose():Void {
		_content.removeEventListener(Event.TRIGGERED, content_onTriggered);
		_stopWatchingPresses();
		super.dispose();
	}

	public inline function isShowing():Bool {
		return parent != null;
	}

	public function hide():Void {
		_stopWatchingPresses();
		_menuX = 0.0;
		_menuY = 0.0;
		while (_content.numChildren > 0) {
			_content.removeChildAt(0, true);
		}
		_rows = [];
		_separators = [];
		if (parent != null) {
			parent.removeChild(this);
		}
	}

	public function show(stage:Stage, stageX:Float, stageY:Float, actions:Array<TextContextMenuAction>):Void {
		if (stage == null || actions == null || actions.length == 0) {
			hide();
			return;
		}

		if (parent != stage) {
			if (parent != null) {
				parent.removeChild(this);
			}
			stage.addChild(this);
		}

		_render(actions);

		var nextX:Float = stageX;
		var nextY:Float = stageY;
		if (nextX + _menuWidth > stage.stageWidth - MENU_MARGIN) {
			nextX = stage.stageWidth - MENU_MARGIN - _menuWidth;
		}
		if (nextY + _menuHeight > stage.stageHeight - MENU_MARGIN) {
			nextY = stage.stageHeight - MENU_MARGIN - _menuHeight;
		}
		if (nextX < MENU_MARGIN) {
			nextX = MENU_MARGIN;
		}
		if (nextY < MENU_MARGIN) {
			nextY = MENU_MARGIN;
		}

		x = 0.0;
		y = 0.0;
		_menuX = nextX;
		_menuY = nextY;
		_layoutForStage(stage.stageWidth, stage.stageHeight);
		_stopWatchingPresses();
		for (press in PRESSES) {
			stage.addEventListener(press, stage_onMouseDown);
		}
	}

	private function _stopWatchingPresses():Void {
		if (stage == null) {
			return;
		}
		for (press in PRESSES) {
			stage.removeEventListener(press, stage_onMouseDown);
		}
	}

	private function _render(actions:Array<TextContextMenuAction>):Void {
		while (_content.numChildren > 0) {
			_content.removeChildAt(0, true);
		}

		_rows = [];
		_separators = [];

		var textWidth:Float = MENU_MIN_WIDTH - (PADDING_X * 2.0);
		for (action in actions) {
			var labelField:TextField = createLabel(action.label, action.enabled);
			textWidth = Math.max(textWidth, labelField.width);
			labelField.dispose();
		}

		_menuWidth = Math.max(MENU_MIN_WIDTH, Math.ceil(textWidth + (PADDING_X * 2.0)));

		var currentY:Float = PADDING_Y;
		for (action in actions) {
			if (action.separatorBefore && currentY > PADDING_Y) {
				var separator = new Image(Texture.sharedWhitePixel());
				separator.color = 0xD5D5D5;
				separator.width = _menuWidth - (SEPARATOR_INSET * 2.0);
				separator.height = 1.0;
				separator.x = SEPARATOR_INSET;
				separator.y = currentY + (SEPARATOR_GAP * 0.5);
				separator.interactive = false;
				_content.addChild(separator);
				_separators.push(separator);
				currentY += SEPARATOR_GAP;
			}

			var row = new TextContextMenuItemRenderer(_menuWidth, ITEM_HEIGHT, action);
			row.y = currentY;
			_content.addChild(row);
			_rows.push(row);
			currentY += ITEM_HEIGHT;
		}

		_menuHeight = currentY + PADDING_Y;
	}

	private function _layoutForStage(stageWidth:Float, stageHeight:Float):Void {
		_shadow.width = _menuWidth;
		_shadow.height = _menuHeight;
		_shadow.x = _menuX + 2.0;
		_shadow.y = _menuY + 3.0;
		_background.width = _menuWidth;
		_background.height = _menuHeight;
		_background.x = _menuX;
		_background.y = _menuY;
		_menuHitArea.width = _menuWidth;
		_menuHitArea.height = _menuHeight;
		_menuHitArea.x = _menuX;
		_menuHitArea.y = _menuY;
		_content.x = _menuX;
		_content.y = _menuY;
	}

	private function stage_onMouseDown(event:Event):Void {
		if (!isShowing()) {
			return;
		}

		var target:Dynamic = event.target;
		if (Std.isOfType(target, gx.display.DisplayObject) && contains(cast target)) {
			return;
		}

		hide();
		dispatchEventWith(Event.CLOSE);
	}

	private function content_onTriggered(event:Event):Void {
		var actionId:String = Std.string(event.data);
		event.stopImmediatePropagation();
		dispatchEventWith(ACTION, false, actionId);
		hide();
		dispatchEventWith(Event.CLOSE);
	}

	public static function createLabel(value:String, enabled:Bool):TextField {
		var field = new TextField(1.0, 1.0, value, new TextFormat("_sans", 14.0, enabled ? 0x1F1F1F : 0x929292, Align.LEFT, Align.CENTER));
		field.autoSize = TextFieldAutoSize.LEFT;
		field.wordWrap = false;
		field.interactive = false;
		return field;
	}
}
