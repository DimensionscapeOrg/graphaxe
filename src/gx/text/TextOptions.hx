package gx.text;

import gx.events.Event;
import gx.events.EventDispatcher;

@:dox(hide)
@:noCompletion
class TextOptions extends EventDispatcher
{
	public var autoScale(get, set):Bool;
	public var autoSize(get, set):TextFieldAutoSize;
	public var padding(get, set):Float;
	public var textureScale(get, set):Float;
	public var wordWrap(get, set):Bool;

	private var _autoScale:Bool;
	private var _autoSize:TextFieldAutoSize;
	private var _padding:Float = 0.0;
	private var _textureScale:Float = 1.0;
	private var _wordWrap:Bool;

	public function new(wordWrap:Bool = true, autoScale:Bool = false)
	{
		super();
		_wordWrap = wordWrap;
		_autoScale = autoScale;
		_autoSize = TextFieldAutoSize.NONE;
	}

	public function clone():TextOptions
	{
		var clone = new TextOptions();
		clone.copyFrom(this);
		return clone;
	}

	public function copyFrom(options:TextOptions):Void
	{
		if (_wordWrap == options._wordWrap && _autoScale == options._autoScale && _autoSize == options._autoSize
			&& _textureScale == options._textureScale && _padding == options._padding) return;
		_wordWrap = options._wordWrap;
		_autoScale = options._autoScale;
		_autoSize = options._autoSize;
		_textureScale = options._textureScale;
		_padding = options._padding;
		dispatchEventWith(Event.CHANGE);
	}

	private function get_wordWrap():Bool
	{
		return _wordWrap;
	}

	private function set_wordWrap(value:Bool):Bool
	{
		if (_wordWrap == value) return value;
		_wordWrap = value;
		dispatchEventWith(Event.CHANGE);
		return value;
	}

	private function get_autoScale():Bool
	{
		return _autoScale;
	}

	private function set_autoScale(value:Bool):Bool
	{
		if (_autoScale == value) return value;
		_autoScale = value;
		dispatchEventWith(Event.CHANGE);
		return value;
	}

	private function get_autoSize():TextFieldAutoSize
	{
		return _autoSize;
	}

	private function set_autoSize(value:TextFieldAutoSize):TextFieldAutoSize
	{
		if (!TextFieldAutoSize.isValid(value)) value = TextFieldAutoSize.NONE;
		if (_autoSize == value) return value;
		_autoSize = value;
		dispatchEventWith(Event.CHANGE);
		return value;
	}

	private function get_textureScale():Float
	{
		return _textureScale;
	}

	private function set_textureScale(value:Float):Float
	{
		if (value <= 0.0) value = 1.0;
		if (_textureScale == value) return value;
		_textureScale = value;
		dispatchEventWith(Event.CHANGE);
		return value;
	}

	private function get_padding():Float
	{
		return _padding;
	}

	private function set_padding(value:Float):Float
	{
		if (value < 0.0) value = 0.0;
		if (_padding == value) return value;
		_padding = value;
		dispatchEventWith(Event.CHANGE);
		return value;
	}
}
