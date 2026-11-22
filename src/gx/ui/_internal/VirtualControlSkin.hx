package gx.ui._internal;

import gx.display.Canvas;
import gx.ui.IControlSkin;
import gx.ui.VirtualDPadDirection;

/**
 * The default theme's look for virtual controls: a translucent disc with a ring, or a D-pad, a disc with a cross
 * whose arms in `direction` are lit. It keeps its drawing in the declared frame and redraws on `setSize`.
 */
@:dox(hide)
class VirtualControlSkin extends Canvas implements IControlSkin
{
	private var widthValue:Float;
	private var heightValue:Float;
	private var fillColor:Int;
	private var fillAlpha:Float;
	private var ringColor:Int;
	private var ringAlpha:Float;
	private var dpad:Bool;
	private var direction:VirtualDPadDirection;
	private var armColor:Int;
	private var litColor:Int;

	private function new(size:Float, fillColor:Int, fillAlpha:Float, ringColor:Int, ringAlpha:Float, dpad:Bool,
			direction:VirtualDPadDirection, armColor:Int, litColor:Int)
	{
		super();
		interactive = false;
		widthValue = size;
		heightValue = size;
		this.fillColor = fillColor;
		this.fillAlpha = fillAlpha;
		this.ringColor = ringColor;
		this.ringAlpha = ringAlpha;
		this.dpad = dpad;
		this.direction = direction;
		this.armColor = armColor;
		this.litColor = litColor;
		redraw();
	}

	/** A disc with a ring. */
	public static function disc(size:Float, fillColor:Int, fillAlpha:Float, ringColor:Int, ringAlpha:Float):VirtualControlSkin
	{
		return new VirtualControlSkin(size, fillColor, fillAlpha, ringColor, ringAlpha, false, VirtualDPadDirection.NONE, 0, 0);
	}

	/** A D-pad: a disc with a cross whose arms in `direction` are drawn in `litColor`. */
	public static function dpadSkin(size:Float, direction:VirtualDPadDirection, fillColor:Int, fillAlpha:Float, ringColor:Int, ringAlpha:Float,
			armColor:Int, litColor:Int):VirtualControlSkin
	{
		return new VirtualControlSkin(size, fillColor, fillAlpha, ringColor, ringAlpha, true, direction, armColor, litColor);
	}

	public function setSize(width:Float, height:Float):Void
	{
		if (widthValue == width && heightValue == height) return;
		widthValue = width;
		heightValue = height;
		redraw();
	}

	private function redraw():Void
	{
		var size = Math.min(widthValue, heightValue);
		graphics.clear();
		if (size <= 0.0)
		{
			sync();
			return;
		}
		var ring = Math.max(1.0, size / 36.0);
		var cx = widthValue * 0.5;
		var cy = heightValue * 0.5;
		var r = size * 0.5 - ring * 0.5;
		graphics.lineStyle(ring, ringColor, ringAlpha);
		graphics.beginFill(fillColor, fillAlpha);
		graphics.drawCircle(cx, cy, r);
		graphics.endFill();

		if (dpad)
		{
			graphics.clearStroke();
			var arm = size * 0.3;
			var reach = size * 0.42;
			drawArm(cx - arm * 0.5, cy - reach, arm, reach - arm * 0.5, direction.has(VirtualDPadDirection.UP));
			drawArm(cx - arm * 0.5, cy + arm * 0.5, arm, reach - arm * 0.5, direction.has(VirtualDPadDirection.DOWN));
			drawArm(cx - reach, cy - arm * 0.5, reach - arm * 0.5, arm, direction.has(VirtualDPadDirection.LEFT));
			drawArm(cx + arm * 0.5, cy - arm * 0.5, reach - arm * 0.5, arm, direction.has(VirtualDPadDirection.RIGHT));
			graphics.beginFill(armColor, 0.9);
			graphics.drawRect(cx - arm * 0.5, cy - arm * 0.5, arm, arm);
			graphics.endFill();
		}
		sync();
	}

	private function drawArm(x:Float, y:Float, width:Float, height:Float, lit:Bool):Void
	{
		graphics.beginFill(lit ? litColor : armColor, 0.9);
		graphics.drawRoundRect(x, y, width, height, Math.min(width, height) * 0.3);
		graphics.endFill();
	}
}
