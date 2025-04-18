package gx.text.engine;

import haxe.Timer;
import gx.display.Image;
import gx.text._internal.renderer.TilemapTextRenderer;
import gx.textures.Texture;

final class Caret {
	private var _caretView:Image;
	private var _highlightView:Image;
	private var _timer:Timer;
	private var _onVisualChange:Void->Void;

	public function new(?onVisualChange:Void->Void) {
		_onVisualChange = onVisualChange;
		_caretView = new Image(Texture.sharedWhitePixel());
		_caretView.color = 0x111111;
		_caretView.interactive = false;
		_highlightView = new Image(Texture.sharedWhitePixel());
		_highlightView.color = 0xB5D5FF;
		_highlightView.alpha = 0.35;
		_highlightView.visible = false;
		_highlightView.interactive = false;
	}

	private inline function _invalidateVisual():Void {
		if (_onVisualChange != null) {
			_onVisualChange();
		}
	}

	public inline function move(x:Float, y:Float):Void {
		_caretView.x = x;
		_caretView.y = y;
		_invalidateVisual();
	}

	public inline function setSize(value:Float):Void {
		_caretView.height = value;
		_highlightView.height = value;
		_invalidateVisual();
	}

	public inline function setColor(value:Int):Void {
		_caretView.color = value;
		_invalidateVisual();
	}

	public inline function getCaretView():Image {
		return _caretView;
	}

	public inline function getHighlightView():Image {
		return _highlightView;
	}

	public inline function show(renderer:TilemapTextRenderer, x:Float, y:Float):Void {
		if (renderer != null && _caretView.parent != renderer) {
			renderer.addChild(_caretView);
		}
		move(x, y);
		_play();
		_invalidateVisual();
	}

	public inline function hide():Void {
		if (_caretView.parent != null) {
			_caretView.removeFromParent(false);
		}
		if (_highlightView.parent != null) {
			_highlightView.removeFromParent(false);
		}
		_stop();
		_invalidateVisual();
	}

	public inline function update():Void {
		if (_caretView.parent != null) {
			_caretView.removeFromParent(false);
			cast(_caretView.parent, TilemapTextRenderer).addChild(_caretView);
		}
		_invalidateVisual();
	}

	private inline function _play():Void {
		if (_timer != null) {
			_timer.stop();
		}

		_caretView.visible = true;
		_invalidateVisual();
		_timer = new Timer(500);
		_timer.run = _toggleCaretVisibility;
	}

	private inline function _stop():Void {
		_caretView.visible = false;
		if (_timer != null) {
			_timer.stop();
			_timer = null;
		}
		_invalidateVisual();
	}

	private inline function _toggleCaretVisibility():Void {
		_caretView.visible = !_caretView.visible;
		_invalidateVisual();
	}

	public function dispose():Void {
		hide();
		_onVisualChange = null;
		if (_caretView != null) {
			_caretView.dispose();
			_caretView = null;
		}
		if (_highlightView != null) {
			_highlightView.dispose();
			_highlightView = null;
		}
	}
}
