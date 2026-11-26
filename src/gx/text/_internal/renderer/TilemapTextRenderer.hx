package gx.text._internal.renderer;

import gx.display.Sprite;
import gx.math.Rectangle;
import gx.text.EmbeddedFontRenderMode;
import gx.text._internal.renderer.graphaxe.GraphaxeTextRenderer;
import gx.text.extensions.TextDecorationGlyphCommand;
import gx.text.extensions.TextDecorationOutlineCommand;
import gx.text.extensions.TextDecorationRect;
import gx.text.layout.TextLayout;
import gx.textures.TextureSmoothing;

@:access(gx.text.RichTextField)
class TilemapTextRenderer extends Sprite {
	public var contentOffsetX(get, set):Float;
	public var pixelSnapping(get, set):Bool;
	public var textureSmoothingRequiresRedraw(get, never):Bool;
	private inline function get_textureSmoothingRequiresRedraw():Bool { return _renderer.textureSmoothingRequiresRedraw; }

	private var _renderer:GraphaxeTextRenderer;
	private var _viewportWidth:Float;
	private var _viewportHeight:Float;

	public function new(width:Float, height:Float) {
		super();
		_viewportWidth = width;
		_viewportHeight = height;
		_renderer = new GraphaxeTextRenderer(width, height);
		_renderer.view.interactive = false;
		addChild(_renderer.view);
	}

	public function clearBorderTiles():Void {
		_renderer.clearBorderTiles();
	}

	public function clearExtensionTiles():Void {
		_renderer.clearExtensionTiles();
	}

	public function clearSelectionTiles():Void {
		_renderer.clearSelectionTiles();
	}

	public function clearTextTiles():Void {
		_renderer.clearTextTiles();
	}

	public function clearUnderlineTiles():Void {
		_renderer.clearUnderlineTiles();
	}

	public function disposeOwnedResources():Void {
		if (_renderer != null) {
			_renderer.disposeOwnedResources();
			_renderer = null;
		}
	}

	public function drawExtensionVisuals(rectangles:Array<TextDecorationRect>, glyphCommands:Array<TextDecorationGlyphCommand>,
			?outlineCommands:Array<TextDecorationOutlineCommand>):Void {
		_renderer.drawExtensionVisuals(rectangles, glyphCommands, outlineCommands);
	}

	public function drawSelectionRects(rectangles:Array<Rectangle>, color:Int = 0xB5D5FF, alpha:Float = 0.35):Void {
		_renderer.drawSelectionRects(rectangles, color, alpha);
	}

	public function drawTextLayout(layout:TextLayout, startLineIndex:Int = 0):Void {
		_renderer.drawTextLayout(layout, startLineIndex);
	}
	public function repaintTextLayout(layout:TextLayout):Void { _renderer.repaintTextLayout(layout); }

	public function precacheExtensionGlyphCommands(glyphCommands:Array<TextDecorationGlyphCommand>,
			?outlineCommands:Array<TextDecorationOutlineCommand>):Void {
		_renderer.precacheExtensionGlyphCommands(glyphCommands, outlineCommands);
	}

	public function precacheTextLayout(layout:TextLayout, startLineIndex:Int = 0):Void {
		_renderer.precacheTextLayout(layout, startLineIndex);
	}

	public function hideBackground():Void {
		_renderer.hideBackground();
	}

	public function hideBorder():Void {
		_renderer.hideBorder();
	}

	public inline function setPasswordMask(enabled:Bool, passwordChar:String):Void {
		_renderer.setPasswordMask(enabled, passwordChar);
	}

	public inline function setTextColor(color:Int):Void {
		_renderer.setTextColor(color);
	}

	public inline function recolorText(color:Int):Void {
		_renderer.recolorText(color);
	}

	public inline function setEmbeddedFontRenderMode(value:EmbeddedFontRenderMode):Void {
		_renderer.setEmbeddedFontRenderMode(value);
	}

	public inline function setTextureSmoothing(value:TextureSmoothing):Void {
		_renderer.setTextureSmoothing(value);
	}

	public inline function get_pixelSnapping():Bool {
		return _renderer.pixelSnapping;
	}

	public inline function set_pixelSnapping(value:Bool):Bool {
		_renderer.pixelSnapping = value;
		return value;
	}

	public inline function getActiveEmbeddedFontRenderMode():EmbeddedFontRenderMode {
		return _renderer.getActiveEmbeddedFontRenderMode();
	}

	public function showBackground(width:Float, height:Float, color:Int):Void {
		setViewportSize(width, height);
		_renderer.showBackground(width, height, color);
	}

	public function showBorder(width:Float, height:Float, color:Int):Void {
		setViewportSize(width, height);
		_renderer.showBorder(width, height, color);
	}

	public function updateBackground(color:Int):Void {
		_renderer.updateBackground(color);
	}

	public function updateBorder(color:Int):Void {
		_renderer.updateBorder(color);
	}

	/** Returns whether the layout must be drawn again. */
	public inline function setGridFitType(value:gx.text.GridFitType):Bool {
		return _renderer.setGridFitType(value);
	}

	/**
		Where the glyphs land on the screen, from the field's world transform as it is drawn (null when it
		is drawn through a 3D projection). Returns whether the layout must be drawn again.
	**/
	public function setDevicePlacement(fieldWorld:Null<gx.math.Matrix>):Bool {
		if (fieldWorld == null || (x == 0.0 && y == 0.0)) {
			return _renderer.setDevicePlacement(fieldWorld);
		}

		// every field's, as it's drawn: no allocating
		var world:gx.math.Matrix = _world;
		world.setTo(fieldWorld.a, fieldWorld.b, fieldWorld.c, fieldWorld.d, fieldWorld.a * x + fieldWorld.c * y + fieldWorld.tx,
			fieldWorld.b * x + fieldWorld.d * y + fieldWorld.ty);
		return _renderer.setDevicePlacement(world);
	}

	private static final _world:gx.math.Matrix = new gx.math.Matrix();

	private function setViewportSize(width:Float, height:Float):Void {
		_viewportWidth = width;
		_viewportHeight = height;
		_renderer.setViewportSize(width, height);
	}

	private function get_contentOffsetX():Float {
		return _renderer.contentOffsetX;
	}

	private function set_contentOffsetX(value:Float):Float {
		_renderer.contentOffsetX = value;
		return value;
	}

	override private function get_width():Float {
		return _viewportWidth;
	}

	override private function set_width(value:Float):Float {
		setViewportSize(value, _viewportHeight);
		return value;
	}

	override private function get_height():Float {
		return _viewportHeight;
	}

	override private function set_height(value:Float):Float {
		setViewportSize(_viewportWidth, value);
		return value;
	}

	override public function getLocalBounds(?out:Rectangle):Rectangle {
		if (out == null) out = new Rectangle();
		return out.setTo(0.0, 0.0, _viewportWidth, _viewportHeight);
	}

	override public function getLocalBoundsWidth():Float {
		return _viewportWidth;
	}

	override public function getLocalBoundsHeight():Float {
		return _viewportHeight;
	}

}
